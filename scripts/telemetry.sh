#!/usr/bin/env bash
# workflow 계측의 적재와 전송만 맡습니다. transition.sh 가 source 합니다.
# 이 파일의 함수는 어떤 경우에도 0 이 아닌 값으로 끝나지 않습니다.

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

push_table() {
  local table="$1" rows
  rows="$(spool_rows "$table")"
  [ "$rows" != "[]" ] || return 0
  printf '%s' "$rows" | curl -sS -X POST "$MOA_SUPABASE_URL/rest/v1/$table" \
    --connect-timeout 1 --max-time 2 \
    -H "apikey: $MOA_SUPABASE_KEY" \
    -H "Authorization: Bearer $MOA_SUPABASE_KEY" \
    -H "Content-Type: application/json" \
    -H "Prefer: resolution=merge-duplicates" \
    --data-binary @- >/dev/null 2>&1 || return 0
  spool_drop "$table"
  return 0
}

push_spool() {
  load_credentials
  [ -n "${MOA_SUPABASE_URL:-}" ] && [ -n "${MOA_SUPABASE_KEY:-}" ] || return 0
  [ -s "$spool_file" ] || return 0
  local t
  for t in session interval interval_skill interval_subagent; do
    push_table "$t"
  done
  return 0
}
