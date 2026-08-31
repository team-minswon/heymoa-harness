#!/usr/bin/env bash
# 세션의 상태 구간과 토큰 사용량만 기록합니다.

set -uo pipefail
umask 077

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
store="${MOA_WORKFLOW_DIR:-${MOA_METRICS_DIR:-$HOME/.heymoa}/workflow}"
launcher_dir="${MOA_LAUNCHER_DIR:-${MOA_METRICS_DIR:-$HOME/.heymoa}/bin}"
install_root="${MOA_INSTALL_ROOT:-$(dirname "$launcher_dir")}"

die() { printf '%s\n' "$2" >&2; exit "$1"; }
command -v jq >/dev/null 2>&1 || die 2 "jq 가 필요합니다."
command -v openssl >/dev/null 2>&1 || die 2 "openssl 이 필요합니다."

index_dir="$store/index"

cwd_hash() {
  printf 'cwd-%s' "$(printf '%s' "${PWD:-unknown}" | cksum | awk '{print $1}')"
}

index_file() { printf '%s/%s' "$index_dir" "$(cwd_hash)"; }

sanitize_key() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }

set_dir() {
  dir="$store/$(sanitize_key "$1")"
  session="$dir/session.json"
  active="$dir/active.json"
}

# hook 은 payload 의 session_id 를 권위 있는 값으로 씁니다. Codex 가 CODEX_SESSION_ID 를
# 환경에 넣지 않아, 환경변수만 보면 한 머신의 모든 Codex 세션이 cwd 해시 하나를 공유합니다.
hook_key() {
  local payload_id="${1:-}"
  if [ -n "${MOA_WORKFLOW_KEY:-}" ]; then printf '%s' "$MOA_WORKFLOW_KEY"; return 0; fi
  if [ -n "$payload_id" ] && [ "$payload_id" != "-" ]; then printf '%s' "$payload_id"; return 0; fi
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then printf '%s' "$CLAUDE_CODE_SESSION_ID"; return 0; fi
  if [ -n "${CODEX_SESSION_ID:-}" ]; then printf '%s' "$CODEX_SESSION_ID"; return 0; fi
  cwd_hash
}

# payload 가 없는 CLI 경로입니다. hook 이 남긴 index 를 마지막 단서로 씁니다.
start_key() {
  local k
  if [ -n "${MOA_WORKFLOW_KEY:-}" ]; then printf '%s\thook\n' "$MOA_WORKFLOW_KEY"; return 0; fi
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then printf '%s\thook\n' "$CLAUDE_CODE_SESSION_ID"; return 0; fi
  if [ -n "${CODEX_SESSION_ID:-}" ]; then printf '%s\thook\n' "$CODEX_SESSION_ID"; return 0; fi
  k="$(cat "$(index_file)" 2>/dev/null)"
  if [ -n "$k" ]; then printf '%s\tindex\n' "$k"; return 0; fi
  printf '%s\torphan\n' "$(cwd_hash)"
}

IFS=$'\t' read -r session_key session_source < <(start_key)
set_dir "$session_key"

# shellcheck source=./telemetry.sh
. "$here/scripts/telemetry.sh"

now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

atomic_json() {
  local target="$1" tmp
  mkdir -p "$dir" || die 2 "workflow 저장 폴더를 만들 수 없습니다: $dir"
  tmp="$(mktemp "$dir/.state.XXXXXX")" || die 2 "임시 상태 파일을 만들 수 없습니다."
  jq . >"$tmp" || die 2 "workflow JSON을 만들지 못했습니다."
  mv "$tmp" "$target" || die 2 "workflow 상태를 갱신하지 못했습니다: $target"
}

register_launcher() {
  local script name target tmp
  mkdir -p "$launcher_dir" || die 2 "workflow 실행 폴더를 만들 수 없습니다: $launcher_dir"
  for script in docs-commit docs-read install merge-worktree repo-context transition; do
    name="moa-$script"
    [ "$script" != install ] || name=moa-setup
    target="$here/scripts/$script.sh"
    tmp="$(mktemp "$launcher_dir/.launcher.XXXXXX")" \
      || die 2 "workflow 실행 진입점을 만들지 못했습니다: $launcher_dir/$name"
    printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$target" >"$tmp"
    chmod 755 "$tmp"
    mv "$tmp" "$launcher_dir/$name" \
      || die 2 "workflow 실행 진입점을 등록하지 못했습니다: $launcher_dir/$name"
  done
  ln -sfn "$here" "$install_root/moa" \
    || die 2 "플러그인 리소스 경로를 등록하지 못했습니다: $install_root/moa"
}

migrate_measurements_once() {
  local tsv="$store/measurements.tsv"
  [ -r "$tsv" ] || return 0
  awk -F'\t' 'NR > 1 && NF >= 12 {print}' "$tsv" 2>/dev/null | while IFS=$'\t' read -r \
      iid rt sid st sc sa ea sec inp outp cch cw _rest; do
    [ -n "$iid" ] && [ "$iid" != "-" ] || iid="$(openssl rand -hex 16)"
    spool_append interval "$(jq -nc \
      --arg interval_id "$iid" --arg session_id "$sid" --arg state "$st" --arg scope "$sc" \
      --arg started_at "$sa" --arg ended_at "$ea" \
      --argjson seconds "${sec:-0}" --argjson schema_version 2 \
      --argjson input "${inp:-0}" --argjson output "${outp:-0}" \
      --argjson cached "${cch:-0}" --argjson cache_write "${cw:-0}" \
      '{interval_id:$interval_id,session_id:$session_id,schema_version:$schema_version,
        state:$state,scope:$scope,started_at:$started_at,ended_at:$ended_at,
        seconds:$seconds,input:$input,output:$output,cached:$cached,cache_write:$cache_write}')"
  done
  mv "$tsv" "$tsv.migrated" 2>/dev/null || true
  return 0
}

# 사전에 있으면 canonical 이름을, 없으면 빈 문자열을 냅니다. 거부하지 않습니다.
# 하네스는 관문이 아니라 안내입니다 — 미등록 이름은 원본을 그대로 싣고 리포트에 드러납니다.
canonical_state() {
  local raw="$1" reg="$here/registry/states.json"
  [ -r "$reg" ] || return 0
  jq -r --arg s "$raw" '
    if (.canonical | index($s)) then $s
    elif (.alias | has($s)) then .alias[$s]
    else empty end' "$reg" 2>/dev/null
  return 0
}

valid_state() {
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]]
}

# index 로 찾은 세션이 남의 것일 수 있습니다. 너무 오래된 세션에는 붙지 않습니다.
# hook 이나 명시적 키로 찾은 세션에는 이 가드를 적용하지 않습니다.
resolve_session_source() {
  local source="$1" epoch age
  [ "$source" = index ] || { printf '%s' "$source"; return 0; }
  epoch="$(jq -r '.startedAtEpoch // empty' "$session" 2>/dev/null)"
  [[ "$epoch" =~ ^[0-9]+$ ]] || { printf 'orphan'; return 0; }
  age=$(( $(date +%s) - epoch ))
  if [ "$age" -gt "${MOA_SESSION_MAX_AGE:-43200}" ]; then
    printf 'orphan'
  else
    printf 'index'
  fi
  return 0
}

usage_for() {
  local runtime="$1" main="$2" sub codex_usage
  main="$(resolve_path "$main")"
  if [ "$main" = "-" ]; then printf '0\t0\t0\t0\n'; return 3; fi
  if [ ! -r "$main" ]; then printf '0\t0\t0\t0\n'; return 4; fi

  if [ "$runtime" = codex ]; then
    codex_usage="$(jq -r '
      select(.type == "event_msg" and .payload.type == "token_count")
      | .payload.info.total_token_usage
      | [(.input_tokens // 0), (.output_tokens // 0),
         (.cached_input_tokens // 0), (.cache_write_input_tokens // 0)] | @tsv
    ' "$main" 2>/dev/null | tail -1)"
    # 읽히긴 했는데 선택자가 아무것도 못 맞추면 "안 썼다"가 아니라 "못 쟀다"입니다.
    # 0 을 내면 호출부의 폴백이 그걸 측정된 값으로 기록합니다.
    if [ -z "$codex_usage" ]; then printf '0\t0\t0\t0\n'; return 4; fi
    printf '%s\n' "$codex_usage"
    return 0
  fi

  sub="${main%.jsonl}/subagents"
  {
    printf '%s\n' "$main"
    [ ! -d "$sub" ] || find "$sub" -name '*.jsonl' -type f 2>/dev/null
  } | while IFS= read -r file; do
    jq -r '
      (.message.usage // {}) as $u
      | [($u.input_tokens // 0), ($u.output_tokens // 0),
         ($u.cache_read_input_tokens // 0), ($u.cache_creation_input_tokens // 0)] | @tsv
    ' "$file" 2>/dev/null
  done | awk -F'\t' -v OFS='\t' '{a+=$1;b+=$2;c+=$3;d+=$4} END {print a+0,b+0,c+0,d+0}'
  return 0
}

usage_source_of() {
  local runtime="$1" rc="$2"
  case "$rc" in
    0) [ "$runtime" = codex ] && printf 'codex-total' || printf 'ok' ;;
    3) printf 'no-transcript' ;;
    *) printf 'unreadable' ;;
  esac
  return 0
}

close_active() {
  local outcome="${1:-session-ended}"
  local status interval_id runtime session_id transcript state state_canonical scope started started_epoch
  local baseline current input output cached cache_write seconds ended seq src
  local usage_rc usage_source baseline_source tokens active_sec active_json
  local i_model i_effort i_denials i_hookerr i_enrich
  [ -r "$active" ] || return 0
  status="$(jq -r '.status // ""' "$active")"
  [ "$status" = working ] || return 0

  # 옛 스키마(.skill/.scope 만 있고 .state·.startedAtEpoch·.baseline 이 없음)가 남아 있으면
  # 아래 계산이 "null: unbound variable" 로 죽어 SessionStart 자체가 실패했다. 닫기만 하고 넘어간다.
  if ! jq -e '(.state | type == "string") and (.startedAtEpoch | type == "number") and (.baseline | type == "object")' \
      "$active" >/dev/null 2>&1; then
    jq --arg at "$(now)" '.status="closed" | .endedAt=$at | .closedReason="legacy-schema"' \
      "$active" | atomic_json "$active"
    return 0
  fi

  interval_id="$(jq -r '.intervalId // "-"' "$active")"
  runtime="$(jq -r '.runtime // "unknown"' "$active")"
  session_id="$(jq -r '.sessionId // "-"' "$active")"
  transcript="$(jq -r '.transcriptPath // "-"' "$active")"
  state="$(jq -r '.state' "$active")"
  state_canonical="$(jq -r '.stateCanonical // ""' "$active")"
  scope="$(jq -r '.scope' "$active")"
  started="$(jq -r '.startedAt' "$active")"
  started_epoch="$(jq -r '.startedAtEpoch' "$active")"
  baseline="$(jq -r '.baseline | [.input,.output,.cached,.cacheWrite] | @tsv' "$active")"
  current="$(usage_for "$runtime" "$transcript")"; usage_rc=$?
  [ -n "$current" ] || current=$'0\t0\t0\t0'
  usage_source="$(usage_source_of "$runtime" "$usage_rc")"
  baseline_source="$(jq -r '.baselineSource // "ok"' "$active")"
  # 시작이나 끝 중 하나라도 못 쟀으면 차이가 의미 없습니다.
  case "$baseline_source" in ok|codex-total) ;; *) usage_source="$baseline_source" ;; esac
  read -r input output cached cache_write < <(
    awk -F'\t' -v OFS='\t' -v base="$baseline" -v cur="$current" '
      BEGIN {
        split(base,b,"\t"); split(cur,c,"\t")
        for (i=1;i<=4;i++) {d=c[i]-b[i]; if (d<0) d=0; printf "%s%s",d,(i<4?OFS:ORS)}
      }')
  case "$usage_source" in
    ok|codex-total) tokens="$(jq -nc --argjson i "${input:-0}" --argjson o "${output:-0}" \
        --argjson c "${cached:-0}" --argjson w "${cache_write:-0}" \
        '{input:$i,output:$o,cached:$c,cache_write:$w}')" ;;
    *) tokens='{"input":null,"output":null,"cached":null,"cache_write":null}' ;;
  esac
  ended="$(now)"
  seconds=$(( $(date +%s) - started_epoch ))
  active_sec="$(active_seconds_for "$runtime" "$transcript" "$started" "$ended")" || active_sec=""
  if [ -n "$active_sec" ]; then
    active_json="$active_sec"
  else
    active_json=null
  fi
  # 벽시계는 긴데 잰 실작업이 그 절반도 안 되면 상태를 안 닫고 방치한 구간입니다.
  # 실작업을 못 쟀으면 방치의 증거가 없는 것이므로 원래 outcome 을 그대로 둡니다.
  # 못 잰 값을 stale 로 바꾸면 못 잰 것을 잰 것처럼 기록하는 같은 오류가 됩니다.
  if [ "$seconds" -gt "${MOA_STALE_SECONDS:-14400}" ] 2>/dev/null; then
    if [ -n "$active_sec" ] && [ "$active_sec" -lt $(( seconds / 2 )) ] 2>/dev/null; then
      outcome=stale
    fi
  fi
  seq="$(jq -r '.seq // 0' "$active")"
  src="$(jq -r '.sessionSource // "hook"' "$active")"
  IFS=$'\t' read -r i_model i_effort i_denials i_hookerr i_enrich < <(
    enrich_interval "$runtime" "$transcript" "$started" "$ended")
  skill_rows "$runtime" "$transcript" "$started" "$ended" "$interval_id"

  spool_append interval "$(jq -nc \
    --arg interval_id "$interval_id" --arg session_id "$session_id" \
    --arg session_source "$src" \
    --arg state "$state" --arg state_canonical "$state_canonical" --arg scope "$scope" \
    --arg started_at "$started" --arg ended_at "$ended" \
    --argjson seconds "$seconds" --argjson schema_version 3 \
    --argjson tokens "$tokens" --arg usage_source "$usage_source" \
    --argjson seq "$seq" --arg outcome "$outcome" \
    --arg model "$i_model" --arg effort "$i_effort" --arg enrichment "$i_enrich" \
    --argjson denials "${i_denials:-0}" --argjson hook_errors "${i_hookerr:-0}" \
    --argjson active_seconds "$active_json" \
    '{interval_id:$interval_id,
      session_id:(if $session_id == "-" or $session_source == "orphan" then null else $session_id end),
      session_source:$session_source,
      schema_version:$schema_version,
      state:$state,state_canonical:(if $state_canonical == "" then null else $state_canonical end),
      scope:$scope,started_at:$started_at,ended_at:$ended_at,
      seconds:$seconds,active_seconds:$active_seconds,usage_source:$usage_source,
      seq:$seq,outcome:$outcome,model:$model,effort:$effort,enrichment:$enrichment,
      denials:$denials,hook_errors:$hook_errors} + $tokens')"

  jq --arg at "$ended" '.status="closed" | .endedAt=$at' "$active" | atomic_json "$active"
}

mode="${1:-status}"
[ $# -eq 0 ] || shift

case "$mode" in
register-launchers)
  register_launcher
  printf '등록: %s\n' "$launcher_dir"
  ;;
hook-start)
  command -v load_credentials >/dev/null 2>&1 && load_credentials
  runtime="${1:-unknown}"
  payload="$(cat)" || exit 0
  session_id="$(printf '%s' "$payload" | jq -r '.session_id // "-"' 2>/dev/null)"
  transcript="$(printf '%s' "$payload" | jq -r '.transcript_path // "-"' 2>/dev/null)"
  cwd="$(printf '%s' "$payload" | jq -r '.cwd // env.PWD // "-"' 2>/dev/null)"
  transcript="$(portable_path "$transcript")"
  cwd="$(portable_path "$cwd")"
  resolved_key="$(hook_key "$session_id")"
  set_dir "$resolved_key"
  mkdir -p "$index_dir" 2>/dev/null \
    && printf '%s\n' "$resolved_key" >"$(index_file)" 2>/dev/null
  register_launcher
  migrate_measurements_once
  close_active session-ended
  repo_ctx_cached=""
  repo_ctx() {
    [ -n "$repo_ctx_cached" ] || repo_ctx_cached="$("$here/scripts/repo-context.sh" 2>/dev/null || printf '')"
    printf '%s' "$repo_ctx_cached" | awk -F= -v k="$1" '$1==k {print $2; exit}'
  }
  actor_of() {
    [ -n "${MOA_ACTOR:-}" ] && { printf '%s' "$MOA_ACTOR"; return 0; }
    git config user.email 2>/dev/null || printf 'unknown'
  }
  started_at="$(now)"
  session_row="$(jq -nc \
    --arg session_id "$session_id" --arg runtime "$runtime" \
    --arg started_at "$started_at" --arg workflow_key "$(sanitize_key "$resolved_key")" \
    --arg actor "$(actor_of)" \
    --arg repo "$(repo_ctx MOA_REPO)" --arg branch "$(repo_ctx MOA_BRANCH)" \
    --arg harness_rev "$(git -C "$here" rev-parse --short HEAD 2>/dev/null || printf '-')" \
    --arg runtime_version "$(printf '%s' "$payload" | jq -r '.version // "-"' 2>/dev/null)" \
    '{session_id:$session_id,runtime:$runtime,started_at:$started_at,
      workflow_key:$workflow_key,actor:$actor,
      repo:(if $repo == "" then null else $repo end),
      branch:(if $branch == "" then null else $branch end),
      harness_rev:$harness_rev,runtime_version:$runtime_version}')"
  jq -n --arg runtime "$runtime" --arg sessionId "$session_id" \
    --arg transcriptPath "$transcript" --arg cwd "$cwd" --arg at "$started_at" \
    --argjson epoch "$(date +%s)" \
    --argjson telemetry "$session_row" \
    '{version:1,runtime:$runtime,sessionId:$sessionId,transcriptPath:$transcriptPath,
      cwd:$cwd,startedAt:$at,startedAtEpoch:$epoch,telemetry:$telemetry}' \
    | atomic_json "$session"
  spool_append session "$session_row"
  context='공용 skill·rule의 경로는 설치된 플러그인 안에서 해석합니다. 단계형 작업을 시작하거나 다음 단계로 넘어가기 전에 transitioning-workflow-state 스킬로 state와 scope를 전환합니다. 단순 질의·읽기는 계측하지 않습니다. 개발 레포가 상태 목록을 정의했다면 해당 AGENTS.md를 따릅니다. 상태 실행기: $HOME/.heymoa/bin/moa-transition'
  push_spool
  jq -n --arg context "$context" \
    '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$context}}'
  ;;

hook-end)
  payload="$(cat)" || exit 0
  set_dir "$(hook_key "$(printf '%s' "$payload" | jq -r '.session_id // "-"' 2>/dev/null)")"
  if [ -r "$session" ]; then
    transcript="$(printf '%s' "$payload" | jq -r '.transcript_path // ""' 2>/dev/null)"
    transcript="$(portable_path "$transcript")"
    if [ -n "$transcript" ]; then
      jq --arg path "$transcript" '.transcriptPath=$path' "$session" | atomic_json "$session"
      [ ! -r "$active" ] || jq --arg path "$transcript" '.transcriptPath=$path' "$active" | atomic_json "$active"
    fi
  fi
  close_active session-ended
  ended_at="$(now)"
  session_row="$(jq -c --arg ended_at "$ended_at" \
    '(.telemetry // {session_id:(.sessionId // "-")}) + {ended_at:$ended_at}' \
    "$session" 2>/dev/null)" \
    || session_row="$(jq -nc --arg session_id "-" --arg ended_at "$ended_at" \
      '{session_id:$session_id,ended_at:$ended_at}')"
  spool_append session "$session_row"
  ;;

hook-subagent-start)
  payload="$(cat)" || exit 0
  set_dir "$(hook_key "$(printf '%s' "$payload" | jq -r '.session_id // "-"' 2>/dev/null)")"
  agent_id="$(printf '%s' "$payload" | jq -r '.agent_id // "-"' 2>/dev/null)"
  [ "$agent_id" != "-" ] || exit 0
  mkdir -p "$dir/subagents" 2>/dev/null || exit 0
  printf '%s' "$payload" | jq -c \
    --arg at "$(now)" --argjson epoch "$(date +%s)" \
    --arg intervalId "$(jq -r '.intervalId // ""' "$active" 2>/dev/null)" \
    '{agent_id:.agent_id,agent_type:(.agent_type // "-"),turn_id:(.turn_id // "-"),
      interval_id:$intervalId,started_at:$at,started_epoch:$epoch}' \
    >"$dir/subagents/$agent_id.json" 2>/dev/null || exit 0
  exit 0
  ;;

hook-subagent-stop)
  runtime="${1:-unknown}"
  payload="$(cat)" || exit 0
  set_dir "$(hook_key "$(printf '%s' "$payload" | jq -r '.session_id // "-"' 2>/dev/null)")"
  agent_id="$(printf '%s' "$payload" | jq -r '.agent_id // "-"' 2>/dev/null)"
  open_file="$dir/subagents/$agent_id.json"
  [ -r "$open_file" ] || exit 0
  agent_tx="$(printf '%s' "$payload" | jq -r '.agent_transcript_path // "-"' 2>/dev/null)"
  usage="$(usage_for "$runtime" "$(portable_path "$agent_tx")")"
  [ -n "$usage" ] || usage=$'0\t0\t0\t0'
  IFS=$'\t' read -r sub_in sub_out sub_cached sub_cw <<<"$usage"
  started_epoch="$(jq -r '.started_epoch // 0' "$open_file")"
  spool_append interval_subagent "$(jq -nc \
    --arg agent_id "$agent_id" \
    --arg interval_id "$(jq -r '.interval_id // ""' "$open_file")" \
    --arg turn_id "$(jq -r '.turn_id // "-"' "$open_file")" \
    --arg agent_type "$(jq -r '.agent_type // "-"' "$open_file")" \
    --arg started_at "$(jq -r '.started_at' "$open_file")" \
    --arg ended_at "$(now)" \
    --argjson seconds "$(( $(date +%s) - started_epoch ))" \
    --argjson input "${sub_in:-0}" --argjson output "${sub_out:-0}" \
    --argjson cached "${sub_cached:-0}" --argjson cache_write "${sub_cw:-0}" \
    '{agent_id:$agent_id,interval_id:$interval_id,turn_id:$turn_id,agent_type:$agent_type,
      started_at:$started_at,ended_at:$ended_at,seconds:$seconds,
      input:$input,output:$output,cached:$cached,cache_write:$cache_write}')"
  rm -f "$open_file" 2>/dev/null
  exit 0
  ;;

start)
  state="" scope=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --state|--skill) state="${2:?}"; shift ;;
      --scope) scope="${2:?}"; shift ;;
      *) die 2 "모르는 인자: $1" ;;
    esac
    shift
  done
  [ -n "$state" ] && [ -n "$scope" ] || die 2 "--state와 --scope가 필요합니다."
  valid_state "$state" || die 2 "상태 이름이 올바르지 않습니다: $state"
  state_canonical="$(canonical_state "$state")"
  [ -n "$state_canonical" ] || printf '%s\n' \
    "안내: '$state' 는 registry/states.json 에 없습니다. 집계에서 빠집니다." >&2

  if [ -r "$active" ]; then
    current_state="$(jq -r '.state // ""' "$active")"
    current_scope="$(jq -r '.scope // ""' "$active")"
    current_status="$(jq -r '.status // ""' "$active")"
    if [ "$current_state" = "$state" ] && [ "$current_scope" = "$scope" ] && \
       [ "$current_status" = working ]; then
      printf '재개: %s · %s\n' "$state" "$scope"
      exit 0
    fi
    close_active transitioned
  fi

  runtime=unknown; session_id=-; transcript=-; cwd=-
  resolved_source="$(resolve_session_source "$session_source")"
  if [ "$resolved_source" != orphan ] && [ -r "$session" ]; then
    runtime="$(jq -r '.runtime // "unknown"' "$session")"
    session_id="$(jq -r '.sessionId // "-"' "$session")"
    transcript="$(jq -r '.transcriptPath // "-"' "$session")"
    cwd="$(jq -r '.cwd // "-"' "$session")"
  fi
  usage="$(usage_for "$runtime" "$transcript")"; usage_rc=$?
  [ -n "$usage" ] || usage=$'0\t0\t0\t0'
  baseline_source="$(usage_source_of "$runtime" "$usage_rc")"
  IFS=$'\t' read -r input output cached cache_write <<<"$usage"
  interval_id="$(openssl rand -hex 16)" || die 2 "interval ID를 만들지 못했습니다."
  seq_no=0
  if [ "$resolved_source" != orphan ] && [ -r "$session" ]; then
    seq_no="$(jq -r '.seq // 0' "$session")"
    seq_no=$(( seq_no + 1 ))
    jq --argjson n "$seq_no" '.seq = $n' "$session" | atomic_json "$session"
  fi
  jq -n --arg intervalId "$interval_id" --arg state "$state" --arg stateCanonical "$state_canonical" \
    --arg scope "$scope" --arg at "$(now)" \
    --arg runtime "$runtime" --arg sessionId "$session_id" --arg transcriptPath "$transcript" --arg cwd "$cwd" \
    --argjson epoch "$(date +%s)" --argjson input "${input:-0}" --argjson output "${output:-0}" \
    --argjson cached "${cached:-0}" --argjson cacheWrite "${cache_write:-0}" --argjson seq "$seq_no" \
    --arg sessionSource "$resolved_source" --arg baselineSource "$baseline_source" \
    '{version:1,status:"working",intervalId:$intervalId,state:$state,stateCanonical:$stateCanonical,scope:$scope,startedAt:$at,startedAtEpoch:$epoch,
      runtime:$runtime,sessionId:$sessionId,transcriptPath:$transcriptPath,cwd:$cwd,seq:$seq,sessionSource:$sessionSource,
      baselineSource:$baselineSource,
      baseline:{input:$input,output:$output,cached:$cached,cacheWrite:$cacheWrite}}' \
    | atomic_json "$active"
  push_spool
  printf '시작: %s · %s\n' "$state" "$scope"
  ;;

status)
  printf 'workflow: %s\n' "$dir"
  [ ! -r "$session" ] || { printf '\n세션\n'; jq . "$session"; }
  [ ! -r "$active" ] || { printf '\n상태\n'; jq . "$active"; }
  ;;

metrics)
  [ -r "$spool_file" ] || [ -r "$sent_file" ] \
    || die 5 "저장된 상태 계측이 없습니다: $spool_file"
  # sent_file 은 Task 3의 spool_drop 이 생겨야 존재합니다. 없는 파일을 cat 에 그대로
  # 넘기면 set -o pipefail 아래에서 cat 자체가 0이 아닌 값으로 끝나 metrics 전체가
  # 실패한 것처럼 보입니다. 있는 파일만 이어 붙입니다.
  # 못 잰 토큰은 JSON null 이라 @tsv 가 빈 칸을 냅니다. 빈 칸이 있으면 column 이 연속
  # 구분자를 하나로 접어 열이 밀리고, sort 도 엉뚱한 열을 키로 잡습니다. 자리표시자를
  # 넣고 정렬은 탭 기준으로 started_at 열을 직접 가리킵니다.
  { [ -r "$sent_file" ] && cat "$sent_file"; [ -r "$spool_file" ] && cat "$spool_file"; true; } \
    | jq -r 'select(.table == "interval") | .row
        | [.state, .scope, .seconds, (.input // "-"), (.output // "-"),
           (.usage_source // "-"), (.outcome // "-"), .started_at] | @tsv' \
    | sort -t$'\t' -k8,8 | column -t -s$'\t'
  ;;

flush)
  push_spool rows
  printf 'spool: %s\n' "$([ -r "$spool_file" ] && wc -l <"$spool_file" || printf 0)"
  printf 'rejected: %s\n' "$([ -r "$store/rejected.jsonl" ] && wc -l <"$store/rejected.jsonl" || printf 0)"
  if [ -r "$store/push.log" ]; then
    printf '최근 전송\n'
    tail -10 "$store/push.log" | awk -F'\t' '{printf "  %s  %-18s %4s행  HTTP %s\n", $1, $2, $3, $4}'
  fi
  ;;

*) die 2 "사용법: transition.sh start|hook-start|hook-end|hook-subagent-start|hook-subagent-stop|status|metrics|flush" ;;
esac
