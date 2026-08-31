---
description: source worktree를 검증하고 현재 worktree에 규칙대로 병합합니다
argument-hint: "<source-worktree>"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/merge-worktree.sh:*), Bash(git:*)
---

## 현재 위치

- target worktree: !`git rev-parse --show-toplevel`
- target branch: !`git branch --show-current`

## 할 일

`$1`이 비었으면 source worktree 경로를 묻는다. 경로가 있으면 아래 명령을 실행하고 결과를
그대로 보고한다. 병합 원칙은 `${CLAUDE_PLUGIN_ROOT}/rules/merging.md`에 있다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/merge-worktree.sh "$1"
```
