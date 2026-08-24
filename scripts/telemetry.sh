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
  jq -sc --arg t "$table" '[.[] | select(.table == $t) | .row]' "$spool_file" 2>/dev/null \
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
