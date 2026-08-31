---
description: 저장된 workflow 상태별 시간과 토큰을 봅니다
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh:*)
---

`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh metrics`를 한 번 실행하고 결과를 요약합니다.

열은 `state`, `scope`, `seconds`, `input`, `output`, `usage_source`, `outcome`, `started_at` 순입니다.

- `seconds`: 상태가 시작된 뒤 다음 상태로 전환하거나 세션이 끝날 때까지의 시간입니다.
- `input`, `output`: 같은 구간의 토큰 사용량입니다. `-` 는 못 쟀다는 뜻이며 0 과 다릅니다.
- `usage_source`: `ok`·`codex-total` 은 잰 값, `unreadable`·`no-transcript` 는 못 잰 값입니다.
- `outcome`: `transitioned`·`session-ended`·`stale` 중 하나입니다. `stale` 은 방치된 구간입니다.

이 지표는 어느 workflow 상태의 문맥과 절차를 줄일지 결정할 때만 사용합니다.
