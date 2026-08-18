---
description: spec을 검토하고 이 레포의 구현 계획을 씁니다
argument-hint: "[APP-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), mcp__plugin_linear_linear__*
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`

## docs 는 언제 것인가

- docs 시점: !`${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha`
- workflow 상태: !`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh status`

## 할 일

`moa:writing-a-plan` 스킬로 아래 이슈의 구현 계획을 쓴다.

이슈: $1

`$1` 이 비었으면 `MOA_ISSUE_HINT` 를 쓰고, 그것도 비었으면 묻는다.
