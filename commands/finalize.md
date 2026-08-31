---
description: 구현이 끝난 이슈를 검증하고 docs에 반영한 뒤 병합·종료·정리합니다
argument-hint: "[APP-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*), mcp__plugin_linear_linear__*
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`
- 현재 브랜치: !`git branch --show-current`
- 커밋하지 않은 변경: !`git status --porcelain`
- docs 시점: !`${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha`
- workflow 상태: !`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh status`

## 할 일

`moa:finalizing-an-issue` 스킬로 아래 이슈를 마감한다.

이슈: $1

`$1` 이 비었으면 위 `MOA_ISSUE_HINT` 를 쓰고, 그것도 비었으면 묻는다. **지어내지 않는다.**

위 `커밋하지 않은 변경`이 비어 있지 않으면 마감을 시작하지 않고 무엇이 남았는지 먼저
보고한다.

PR 병합, 브랜치 삭제, worktree 제거는 실행 직전에 무엇을 할지 보여주고 확인을 받는다.
