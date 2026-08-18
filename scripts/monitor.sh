#!/usr/bin/env bash
# 최상위 세션 Stop hook이 부릅니다. 최신 transcript 집계를 원자적으로 갱신하고
# 마지막 성공 여부만 남깁니다. 계측 실패가 세션 종료를 막아서는 안 됩니다.

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
store="${MOA_METRICS_DIR:-$HOME/.heymoa}"

if [ "${1:-}" = --status ]; then
  [ -r "$store/monitor.status" ] || {
    printf '아직 자동 집계 기록이 없습니다: %s\n' "$store/monitor.status" >&2
    exit 5
  }
  cat "$store/monitor.status"
  [ ! -s "$store/monitor.log" ] || { printf '\nlog\n'; tail -20 "$store/monitor.log"; }
  exit 0
fi

mkdir -p "$store" 2>/dev/null || exit 0
status_tmp="$(mktemp "$store/.monitor-status.XXXXXX")" || exit 0
log_tmp="$(mktemp "$store/.monitor-log.XXXXXX")" || exit 0

# ponytail: Stop마다 전체 재집계합니다. transcript 규모가 문제가 될 때 파일별 증분
# 인덱스로 바꿉니다.
if "$here/scripts/metrics.sh" --write >/dev/null 2>"$log_tmp"; then
  result=ok
else
  result=error
fi

printf 'checked_at\t%s\nstatus\t%s\nmetrics\t%s\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$result" "$store/metrics.tsv" >"$status_tmp"

mv "$status_tmp" "$store/monitor.status" 2>/dev/null || exit 0
mv "$log_tmp" "$store/monitor.log" 2>/dev/null || exit 0
exit 0
