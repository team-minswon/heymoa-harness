#!/usr/bin/env bash
# workflow 계측의 적재와 전송만 맡습니다. transition.sh 가 source 합니다.
# 이 파일의 함수는 active_seconds_for 하나를 빼고 어떤 경우에도 0 이 아닌 값으로
# 끝나지 않습니다. active_seconds_for 만 "못 쟀다"는 신호로 1 을 냅니다. 그 함수를
# 부르는 쪽은 반드시 `|| var=""` 처럼 종료 상태를 흡수해야 합니다.

spool_file="$store/spool.jsonl"
sent_file="$store/sent.jsonl"

# 경로 헬퍼는 계측 저장 경로 전용이라 이 모듈에 둡니다. transition.sh 가 source 하므로
# 기존 호출부는 그대로 동작합니다. transition.sh 에 있던 두 정의는 지웁니다.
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

enrich_interval() {
  local runtime="$1" tx="$2" from="$3" to="$4"
  local model effort denials hook_errors
  tx="$(resolve_path "$tx")"
  if [ "$tx" = "-" ] || [ ! -r "$tx" ]; then
    printf -- '-\t-\t0\t0\tfailed\n'; return 0
  fi
  if [ "$runtime" = codex ]; then
    model="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
      'select(.type=="turn_context")
       | select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
       | .payload.model // empty' "$tx" 2>/dev/null | tail -1)"
    effort="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
      'select(.type=="turn_context")
       | select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
       | .payload.effort // empty' "$tx" 2>/dev/null | tail -1)"
    printf '%s\t%s\t0\t0\tnone\n' "${model:--}" "${effort:--}"
    return 0
  fi
  model="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | .message.model // empty' "$tx" 2>/dev/null | tail -1)"
  effort="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | .effort // empty' "$tx" 2>/dev/null | tail -1)"
  denials="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | select(.toolDenialKind) | 1' "$tx" 2>/dev/null | wc -l | tr -d ' ')"
  hook_errors="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | select((.hookErrors // 0) != 0) | 1' "$tx" 2>/dev/null | wc -l | tr -d ' ')"
  if [ -n "$model" ] && [ -n "$effort" ]; then
    printf '%s\t%s\t%s\t%s\tok\n' "$model" "$effort" "${denials:-0}" "${hook_errors:-0}"
  else
    printf '%s\t%s\t%s\t%s\tpartial\n' "${model:--}" "${effort:--}" "${denials:-0}" "${hook_errors:-0}"
  fi
  return 0
}

# 구간 안에서 turn 이 실제로 찍힌 첫 시각과 마지막 시각의 차이입니다. 벽시계 seconds 는
# 상태를 안 닫고 세션이 끝나면 며칠까지 늘어나므로 평가에 쓸 수 없습니다.
# date 파싱은 플랫폼마다 달라 jq 의 fromdateiso8601 을 씁니다.
# 이 파일에서 유일하게 0 이 아닌 값으로 끝나는 함수입니다 — 1 은 "못 쟀다"는 뜻이고
# 호출부가 종료 상태를 흡수해야 합니다.
# runtime($1)으로 나누지 않습니다. Claude 와 Codex transcript 모두 최상위 .timestamp 를
# 실어서 아래 필터가 그대로 동작합니다. runtime 으로 막으면 Codex 구간이 전부 NULL 이 됩니다.
active_seconds_for() {
  local tx="$2" from="$3" to="$4" v
  tx="$(resolve_path "$tx")"
  [ "$tx" != "-" ] && [ -r "$tx" ] || return 1
  v="$(jq -rs --arg f "${from:0:19}" --arg t "${to:0:19}" '
    [ .[] | (.timestamp // "")[0:19] | select(. != "" and . >= $f and . <= $t) ]
    | if length < 2 then empty
      else ((max + "Z" | fromdateiso8601) - (min + "Z" | fromdateiso8601))
      end' "$tx" 2>/dev/null)"
  [ -n "$v" ] || return 1
  printf '%s' "$v"
  return 0
}

skill_rows() {
  local runtime="$1" tx="$2" from="$3" to="$4" iid="$5"
  [ "$runtime" = claude ] || return 0
  tx="$(resolve_path "$tx")"
  [ "$tx" != "-" ] && [ -r "$tx" ] || return 0
  jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | select(.attributionSkill)
     | [.attributionSkill, (.attributionPlugin // "-")] | @tsv' "$tx" 2>/dev/null \
    | sort | uniq -c | while read -r turns skill plugin; do
        [ -n "$skill" ] || continue
        spool_append interval_skill "$(jq -nc \
          --arg interval_id "$iid" --arg skill "$skill" --arg plugin "$plugin" \
          --argjson turns "$turns" \
          '{interval_id:$interval_id,skill:$skill,plugin:$plugin,turns:$turns}')"
      done
  return 0
}

spool_append() {
  local table="$1" row="$2" tmp
  mkdir -p "$store" 2>/dev/null || return 0
  tmp="$(jq -nc --arg t "$table" --argjson r "$row" '{table:$t,row:$r}' 2>/dev/null)" || return 0
  printf '%s\n' "$tmp" >>"$spool_file" 2>/dev/null || return 0
  return 0
}

spool_rows() {
  local table="$1"
  [ -r "$spool_file" ] || { printf '[]'; return 0; }
  jq -sc --arg t "$table" '
    def primary_key:
      if $t == "session" then .session_id
      elif $t == "interval" then .interval_id
      elif $t == "interval_skill" then (.interval_id + "\u0000" + .skill)
      elif $t == "interval_subagent" then .agent_id
      else null
      end;
    reduce (.[] | select(.table == $t) | .row) as $row
      ({order:[], rows:{}};
        ($row | primary_key) as $key
        | if $key == null then .
          else
            if (.rows | has($key)) then . else .order += [$key] end
            | .rows[$key] = ((.rows[$key] // {}) * $row)
          end)
    | [.order[] as $key | .rows[$key]]
  ' "$spool_file" 2>/dev/null \
    || printf '[]'
  return 0
}

# 보낸 행은 지우지 않고 sent.jsonl 로 옮깁니다. 지우면 전송에 성공한 순간
# metrics 가 빈 결과를 냅니다.
spool_drop() {
  local table="$1" tmp
  [ -r "$spool_file" ] || return 0
  jq -c --arg t "$table" 'select(.table == $t)' "$spool_file" >>"$sent_file" 2>/dev/null
  tmp="$(mktemp "$store/.spool.XXXXXX")" || return 0
  jq -c --arg t "$table" 'select(.table != $t)' "$spool_file" >"$tmp" 2>/dev/null \
    || { rm -f "$tmp"; return 0; }
  mv "$tmp" "$spool_file" 2>/dev/null || rm -f "$tmp"
  return 0
}

load_credentials() {
  local cred="${MOA_SUPABASE_ENDPOINT:-$HOME/.heymoa/credentials}"
  [ -n "${MOA_SUPABASE_URL:-}" ] && [ -n "${MOA_SUPABASE_KEY:-}" ] && return 0
  [ -r "$cred" ] || return 0
  while IFS='=' read -r k v; do
    case "$k" in
      MOA_SUPABASE_URL) MOA_SUPABASE_URL="$v" ;;
      MOA_SUPABASE_KEY) MOA_SUPABASE_KEY="$v" ;;
      MOA_ACTOR) MOA_ACTOR="$v" ;;
    esac
  done <"$cred" 2>/dev/null
  return 0
}

push_log() {
  printf '%s\t%s\t%s\t%s\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" "$3" >>"$store/push.log" 2>/dev/null
  return 0
}

# 표준입력의 JSON 배열을 보내고 HTTP 상태 코드만 표준출력에 냅니다. 본문은 $2 에 씁니다.
# curl 은 HTTP 400 에도 exit 0 으로 끝나므로 코드를 직접 봐야 합니다.
post_rows() {
  local table="$1" body_file="$2" max_time="${3:-2}" code
  code="$(curl -sS -o "$body_file" -w '%{http_code}' \
    -X POST "$MOA_SUPABASE_URL/rest/v1/$table" \
    --connect-timeout 1 --max-time "$max_time" \
    -H "apikey: $MOA_SUPABASE_KEY" \
    -H "Authorization: Bearer $MOA_SUPABASE_KEY" \
    -H "Content-Type: application/json" \
    -H "Prefer: resolution=merge-duplicates" \
    --data-binary @- 2>/dev/null)"
  printf '%s' "${code:-000}"
  return 0
}

# 배치가 거절되면 한 행 때문에 배치 전체를 잃지 않도록 행 단위로 다시 보냅니다.
# hook 경로에서는 호출하지 않습니다 — hook timeout 이 5초입니다.
push_rows_individually() {
  local table="$1" rows="$2" n i row code body keep sent rej tmp
  n="$(printf '%s' "$rows" | jq 'length' 2>/dev/null)" || return 0
  [ -n "$n" ] && [ "$n" -gt 0 ] 2>/dev/null || return 0
  keep="$(mktemp "$store/.keep.XXXXXX")" || return 0
  sent="$(mktemp "$store/.newsent.XXXXXX")" || { rm -f "$keep"; return 0; }
  rej="$(mktemp "$store/.newrej.XXXXXX")" || { rm -f "$keep" "$sent"; return 0; }
  i=0
  while [ "$i" -lt "$n" ]; do
    row="$(printf '%s' "$rows" | jq -c ".[$i]" 2>/dev/null)"
    if [ -z "$row" ]; then i=$(( i + 1 )); continue; fi
    body="$(mktemp "$store/.body.XXXXXX")" || break
    code="$(printf '[%s]' "$row" | post_rows "$table" "$body" 5)"
    push_log "$table" 1 "$code"
    case "$code" in
      2??) jq -nc --arg t "$table" --argjson r "$row" \
             '{table:$t,row:$r}' >>"$sent" 2>/dev/null ;;
      4??) # 컬럼이 없어서 나는 4xx 는 잘못된 행이 아니라 배포 순서 문제입니다. 아직
           # db/migrations 를 적용하지 않은 것뿐이라 적용하면 그대로 복구됩니다.
           # 격리하면 spool 에서도 sent 에서도 빠져 손으로 되돌려야 하므로 남깁니다.
           if grep -qiE 'PGRST204|schema cache|Could not find the' "$body" 2>/dev/null; then
             jq -nc --arg t "$table" --argjson r "$row" \
               '{table:$t,row:$r}' >>"$keep" 2>/dev/null
           else
             jq -nc --arg t "$table" --argjson r "$row" --arg code "$code" \
               --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
               --arg body "$(head -c 500 "$body" 2>/dev/null)" \
               '{table:$t,row:$r,rejected_at:$at,http_code:$code,response:$body}' \
               >>"$rej" 2>/dev/null
           fi ;;
      *)   jq -nc --arg t "$table" --argjson r "$row" \
             '{table:$t,row:$r}' >>"$keep" 2>/dev/null ;;
    esac
    rm -f "$body"
    i=$(( i + 1 ))
  done
  [ -s "$sent" ] && cat "$sent" >>"$sent_file" 2>/dev/null
  [ -s "$rej" ] && cat "$rej" >>"$store/rejected.jsonl" 2>/dev/null
  tmp="$(mktemp "$store/.spool.XXXXXX")" || { rm -f "$keep" "$sent" "$rej"; return 0; }
  { jq -c --arg t "$table" 'select(.table != $t)' "$spool_file" 2>/dev/null
    cat "$keep" 2>/dev/null; } >"$tmp" 2>/dev/null
  mv "$tmp" "$spool_file" 2>/dev/null || rm -f "$tmp"
  rm -f "$keep" "$sent" "$rej"
  return 0
}

# retry_rows 가 "rows" 면 배치 실패 시 행 단위로 재시도합니다.
push_table() {
  local table="$1" retry_rows="${2:-}" rows count body code
  rows="$(spool_rows "$table")"
  [ "$rows" != "[]" ] || return 0
  count="$(printf '%s' "$rows" | jq 'length' 2>/dev/null)" || count=0
  body="$(mktemp "$store/.body.XXXXXX")" || return 0
  code="$(printf '%s' "$rows" | post_rows "$table" "$body")"
  rm -f "$body"
  push_log "$table" "$count" "$code"
  case "$code" in
    2??) spool_drop "$table"; return 0 ;;
  esac
  [ "$retry_rows" = rows ] || return 0
  push_rows_individually "$table" "$rows"
  return 0
}

push_spool() {
  local retry_rows="${1:-}" t
  load_credentials
  [ -n "${MOA_SUPABASE_URL:-}" ] && [ -n "${MOA_SUPABASE_KEY:-}" ] || return 0
  [ -s "$spool_file" ] || return 0
  for t in session interval interval_skill interval_subagent; do
    push_table "$t" "$retry_rows"
  done
  return 0
}
