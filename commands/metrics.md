---
description: 저장된 workflow 상태별 시간과 토큰을 봅니다
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh:*)
---

`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh metrics`를 한 번 실행하고 결과를 요약합니다.

- `seconds`: 상태가 시작된 뒤 다음 상태로 전환하거나 세션이 끝날 때까지의 시간입니다.
- `input`, `output`, `cached`, `cache_write`: 같은 구간의 토큰 사용량입니다.

이 지표는 어느 workflow 상태의 문맥과 절차를 줄일지 결정할 때만 사용합니다.
