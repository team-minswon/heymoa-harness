---
description: Linear 이슈를 불러와 지금 어디까지 왔는지 브리핑합니다
argument-hint: "[APP-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), mcp__plugin_linear_linear__*
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`
- workflow 상태: !`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh status`

## 할 일

`moa:picking-up-an-issue` 스킬로 아래 이슈를 불러온다.

이슈: $1

`$1` 이 비었으면 위 `MOA_ISSUE_HINT` 를 쓴다. 그것도 비었으면 스킬의
"이슈 번호가 없을 때" 절차를 따른다 — **지어내지 않는다.**
