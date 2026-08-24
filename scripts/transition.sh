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

run_key() {
  local raw
  raw="${MOA_WORKFLOW_KEY:-}"
  [ -n "$raw" ] || raw="${CLAUDE_CODE_SESSION_ID:-}"
  [ -n "$raw" ] || raw="${CODEX_SESSION_ID:-}"
  [ -n "$raw" ] || raw="cwd-$(printf '%s' "${PWD:-unknown}" | cksum | awk '{print $1}')"
  printf '%s' "$raw" | tr -c 'A-Za-z0-9._-' '_'
}

dir="$store/$(run_key)"
session="$dir/session.json"
active="$dir/active.json"
measurements="$store/measurements.tsv"
legacy_measurements_header=$'runtime\tsession\tstate\tscope\tstarted_at\tended_at\tseconds\tinput\toutput\tcached\tcache_write'
cwd_measurements_header="$legacy_measurements_header"$'\tcwd'
measurements_header=$'interval_id\t'"$cwd_measurements_header"

now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

portable_path() {
  case "$1" in
    "$HOME") printf '%s' '$HOME' ;;
    "$HOME"/*) printf '%s/%s' '$HOME' "${1#"$HOME"/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

resolve_path() {
  case "$1" in
    '$HOME') printf '%s' "$HOME" ;;
    '$HOME/'*) printf '%s/%s' "$HOME" "${1#\$HOME/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

atomic_json() {
  local target="$1" tmp
  mkdir -p "$dir" || die 2 "workflow 저장 폴더를 만들 수 없습니다: $dir"
  tmp="$(mktemp "$dir/.state.XXXXXX")" || die 2 "임시 상태 파일을 만들 수 없습니다."
  jq . >"$tmp" || die 2 "workflow JSON을 만들지 못했습니다."
  mv "$tmp" "$target" || die 2 "workflow 상태를 갱신하지 못했습니다: $target"
}

register_launcher() {
  local script name
  mkdir -p "$launcher_dir" || die 2 "workflow 실행 폴더를 만들 수 없습니다: $launcher_dir"
  for script in docs-commit docs-read merge-worktree repo-context transition; do
    name="moa-$script"
    ln -sfn "$here/scripts/$script.sh" "$launcher_dir/$name" \
      || die 2 "workflow 실행 진입점을 등록하지 못했습니다: $launcher_dir/$name"
  done
  ln -sfn "$here" "$install_root/moa" \
    || die 2 "플러그인 리소스 경로를 등록하지 못했습니다: $install_root/moa"
}

normalize_measurement_paths() {
  local tmp
  grep -Fq "$HOME/" "$measurements" || return 0
  tmp="$(mktemp "$store/.measurements.XXXXXX")" || die 2 "임시 계측 파일을 만들 수 없습니다."
  awk -F'\t' -v OFS='\t' -v home="$HOME/" '
    NR == 1 {print; next}
    index($13, home) == 1 {$13 = "$HOME/" substr($13, length(home) + 1)}
    {print}
  ' "$measurements" >"$tmp" || die 2 "workflow 계측 경로를 변환하지 못했습니다."
  mv "$tmp" "$measurements" || die 2 "workflow 계측 경로를 갱신하지 못했습니다."
}

ensure_measurements() {
  local first tmp
  mkdir -p "$store" || die 2 "workflow 저장 폴더를 만들 수 없습니다: $store"
  if [ ! -e "$measurements" ]; then
    printf '%s\n' "$measurements_header" >"$measurements"
    return
  fi
  IFS= read -r first <"$measurements" || die 2 "workflow 계측 파일을 읽을 수 없습니다: $measurements"
  if [ "$first" = "$measurements_header" ]; then
    normalize_measurement_paths
    return
  fi
  if [ "$first" = "$legacy_measurements_header" ]; then
    tmp="$(mktemp "$store/.measurements.XXXXXX")" || die 2 "임시 계측 파일을 만들 수 없습니다."
    awk -F'\t' -v OFS='\t' 'NR==1 {print "interval_id",$0,"cwd"; next} {print "-",$0,"-"}' \
      "$measurements" >"$tmp" || die 2 "기존 workflow 계측을 변환하지 못했습니다."
    mv "$tmp" "$measurements" || die 2 "workflow 계측 형식을 갱신하지 못했습니다."
    normalize_measurement_paths
    return
  fi
  if [ "$first" = "$cwd_measurements_header" ]; then
    tmp="$(mktemp "$store/.measurements.XXXXXX")" || die 2 "임시 계측 파일을 만들 수 없습니다."
    awk -F'\t' -v OFS='\t' 'NR==1 {print "interval_id",$0; next} {print "-",$0}' \
      "$measurements" >"$tmp" || die 2 "기존 workflow 계측을 변환하지 못했습니다."
    mv "$tmp" "$measurements" || die 2 "workflow 계측 형식을 갱신하지 못했습니다."
    normalize_measurement_paths
    return
  fi
  die 2 "알 수 없는 workflow 계측 형식입니다: $measurements"
}

valid_state() {
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]]
}

usage_for() {
  local runtime="$1" main="$2" sub
  main="$(resolve_path "$main")"
  [ "$main" != "-" ] && [ -r "$main" ] || { printf '0\t0\t0\t0\n'; return; }

  if [ "$runtime" = codex ]; then
    jq -r '
      select(.type == "event_msg" and .payload.type == "token_count")
      | .payload.info.total_token_usage
      | [(.input_tokens // 0), (.output_tokens // 0),
         (.cached_input_tokens // 0), (.cache_write_input_tokens // 0)] | @tsv
    ' "$main" 2>/dev/null | tail -1
    return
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
}

close_active() {
  local status interval_id runtime session_id transcript cwd state scope started started_epoch
  local baseline current input output cached cache_write seconds ended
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
  cwd="$(jq -jr '.cwd // "-"' "$active" | tr '\t\r\n' '___')"
  state="$(jq -r '.state' "$active")"
  scope="$(jq -r '.scope' "$active")"
  started="$(jq -r '.startedAt' "$active")"
  started_epoch="$(jq -r '.startedAtEpoch' "$active")"
  baseline="$(jq -r '.baseline | [.input,.output,.cached,.cacheWrite] | @tsv' "$active")"
  current="$(usage_for "$runtime" "$transcript")"
  [ -n "$current" ] || current=$'0\t0\t0\t0'
  read -r input output cached cache_write < <(
    awk -F'\t' -v OFS='\t' -v base="$baseline" -v cur="$current" '
      BEGIN {
        split(base,b,"\t"); split(cur,c,"\t")
        for (i=1;i<=4;i++) {d=c[i]-b[i]; if (d<0) d=0; printf "%s%s",d,(i<4?OFS:ORS)}
      }')
  ended="$(now)"
  seconds=$(( $(date +%s) - started_epoch ))

  ensure_measurements
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$interval_id" "$runtime" "$session_id" "$state" "$scope" "$started" "$ended" "$seconds" \
    "$input" "$output" "$cached" "$cache_write" "$cwd" >>"$measurements"

  jq --arg at "$ended" '.status="closed" | .endedAt=$at' "$active" | atomic_json "$active"
}

mode="${1:-status}"
[ $# -eq 0 ] || shift

case "$mode" in
hook-start)
  runtime="${1:-unknown}"
  payload="$(cat)" || exit 0
  session_id="$(printf '%s' "$payload" | jq -r '.session_id // "-"' 2>/dev/null)"
  transcript="$(printf '%s' "$payload" | jq -r '.transcript_path // "-"' 2>/dev/null)"
  cwd="$(printf '%s' "$payload" | jq -r '.cwd // env.PWD // "-"' 2>/dev/null)"
  transcript="$(portable_path "$transcript")"
  cwd="$(portable_path "$cwd")"
  register_launcher
  close_active
  jq -n --arg runtime "$runtime" --arg sessionId "$session_id" \
    --arg transcriptPath "$transcript" --arg cwd "$cwd" --arg at "$(now)" \
    '{version:1,runtime:$runtime,sessionId:$sessionId,transcriptPath:$transcriptPath,cwd:$cwd,startedAt:$at}' \
    | atomic_json "$session"
  context='공용 skill·rule의 경로는 설치된 플러그인 안에서 해석합니다. 단계형 작업을 시작하거나 다음 단계로 넘어가기 전에 transitioning-workflow-state 스킬로 state와 scope를 전환합니다. 단순 질의·읽기는 계측하지 않습니다. 개발 레포가 상태 목록을 정의했다면 해당 AGENTS.md를 따릅니다. 상태 실행기: $HOME/.heymoa/bin/moa-transition'
  jq -n --arg context "$context" \
    '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$context}}'
  ;;

hook-end)
  payload="$(cat)" || exit 0
  if [ -r "$session" ]; then
    transcript="$(printf '%s' "$payload" | jq -r '.transcript_path // ""' 2>/dev/null)"
    transcript="$(portable_path "$transcript")"
    if [ -n "$transcript" ]; then
      jq --arg path "$transcript" '.transcriptPath=$path' "$session" | atomic_json "$session"
      [ ! -r "$active" ] || jq --arg path "$transcript" '.transcriptPath=$path' "$active" | atomic_json "$active"
    fi
  fi
  close_active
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

  if [ -r "$active" ]; then
    current_state="$(jq -r '.state // ""' "$active")"
    current_scope="$(jq -r '.scope // ""' "$active")"
    current_status="$(jq -r '.status // ""' "$active")"
    if [ "$current_state" = "$state" ] && [ "$current_scope" = "$scope" ] && \
       [ "$current_status" = working ]; then
      printf '재개: %s · %s\n' "$state" "$scope"
      exit 0
    fi
    close_active
  fi

  runtime=unknown; session_id=-; transcript=-; cwd=-
  if [ -r "$session" ]; then
    runtime="$(jq -r '.runtime // "unknown"' "$session")"
    session_id="$(jq -r '.sessionId // "-"' "$session")"
    transcript="$(jq -r '.transcriptPath // "-"' "$session")"
    cwd="$(jq -r '.cwd // "-"' "$session")"
  fi
  usage="$(usage_for "$runtime" "$transcript")"; [ -n "$usage" ] || usage=$'0\t0\t0\t0'
  IFS=$'\t' read -r input output cached cache_write <<<"$usage"
  interval_id="$(openssl rand -hex 16)" || die 2 "interval ID를 만들지 못했습니다."
  jq -n --arg intervalId "$interval_id" --arg state "$state" --arg scope "$scope" --arg at "$(now)" \
    --arg runtime "$runtime" --arg sessionId "$session_id" --arg transcriptPath "$transcript" --arg cwd "$cwd" \
    --argjson epoch "$(date +%s)" --argjson input "${input:-0}" --argjson output "${output:-0}" \
    --argjson cached "${cached:-0}" --argjson cacheWrite "${cache_write:-0}" \
    '{version:1,status:"working",intervalId:$intervalId,state:$state,scope:$scope,startedAt:$at,startedAtEpoch:$epoch,
      runtime:$runtime,sessionId:$sessionId,transcriptPath:$transcriptPath,cwd:$cwd,
      baseline:{input:$input,output:$output,cached:$cached,cacheWrite:$cacheWrite}}' \
    | atomic_json "$active"
  printf '시작: %s · %s\n' "$state" "$scope"
  ;;

status)
  printf 'workflow: %s\n' "$dir"
  [ ! -r "$session" ] || { printf '\n세션\n'; jq . "$session"; }
  [ ! -r "$active" ] || { printf '\n상태\n'; jq . "$active"; }
  ;;

metrics)
  [ -r "$measurements" ] || die 5 "저장된 상태 계측이 없습니다: $measurements"
  ensure_measurements
  column -t -s$'\t' "$measurements"
  ;;

*) die 2 "사용법: transition.sh start|hook-start|hook-end|status|metrics" ;;
esac
