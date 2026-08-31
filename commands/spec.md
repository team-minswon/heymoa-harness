---
description: 설계 결정을 확인하고 docs 레포의 spec 브랜치에 올립니다
argument-hint: "[APP-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*), mcp__plugin_linear_linear__*
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`

## docs 는 언제 것인가

- docs 시점: !`${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha`
- workflow 상태: !`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh status`

## 할 일

`moa:writing-a-spec` 스킬로 아래 이슈의 설계를 정하고 쓴다.

이슈: $1

`$1` 이 비었으면 `MOA_ISSUE_HINT` 를 쓰고, 그것도 비었으면 묻는다.
