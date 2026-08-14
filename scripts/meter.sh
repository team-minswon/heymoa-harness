#!/usr/bin/env bash
# hook 이 부릅니다. **어느 transcript 가 누구 것인지**만 적습니다.
#
# 토큰은 여기 안 적습니다 — hook payload 에 토큰이 오지 않습니다. 공식 문서가
# transcript 에만 있다고 하고, 실제 payload 에도 없습니다. 토큰은 metrics.sh 가
# transcript 를 훑어 셉니다. 이 스크립트가 남기는 것은 **귀속**뿐입니다:
# 러너가 띄운 직군은 자기 세션으로 돌아서 transcript 만 봐서는 누구 것인지
# 모릅니다.
#
# 규칙 하나 — **무슨 일이 있어도 exit 0.** 기록이 세션을 막으면 안 됩니다.

set -uo pipefail

payload="$(cat)" || exit 0
command -v jq >/dev/null 2>&1 || exit 0

store="${MOA_METRICS_DIR:-$HOME/.heymoa}"

IFS=$'\t' read -r ev sid atype aid tpath cwd < <(
  printf '%s' "$payload" | jq -r '
    def blank: if . == null or . == "" then "-" else . end;
    [ (.hook_event_name // "-"),
      (.session_id      | blank),
      (.agent_type      | blank),
      (.agent_id        | blank),
      (.transcript_path | blank),
      (.cwd             | blank)
    ] | @tsv' 2>/dev/null
) || exit 0

[ -n "${ev:-}" ] || exit 0

# 한 pane 이 한 실행입니다.
#
# tmux 안에서 WEZTERM_PANE 을 쓰면 안 됩니다 — tmux 서버가 뜰 때 값이 굳어서
# 모든 pane 이 같은 값을 보고 실행이 한 파일에 섞입니다. TMUX_PANE 은 pane 마다
# 다릅니다. 둘 다 없으면(cron·CI) 세션으로 가릅니다.
run="${TMUX_PANE:-${WEZTERM_PANE:-$sid}}"
run="${run#%}"
[ -n "$run" ] && [ "$run" != "-" ] || run="unknown"

dir="$store/runs/$run"
mkdir -p "$dir" 2>/dev/null || exit 0

# transcript 경로가 없는 이벤트는 귀속에 쓸모가 없습니다
[ "$tpath" != "-" ] || exit 0

printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$ev" "$sid" "$atype" "$tpath" "$cwd" \
  >>"$dir/agents.tsv" 2>/dev/null

exit 0
