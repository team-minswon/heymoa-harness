---
description: source worktree를 검증하고 현재 worktree에 규칙대로 병합합니다
argument-hint: "<source-worktree> [\"[APP-N] Linear 이슈 제목\"]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/merge-worktree.sh:*), Bash(git:*)
---

## 현재 위치

- target worktree: !`git rev-parse --show-toplevel`
- target branch: !`git branch --show-current`

## 할 일

`$1`이 비었으면 source worktree 경로를 묻는다. source 가 APP 브랜치면 `$2`에 Linear 이슈
제목(`[APP-N] …`)이 있어야 하고, 비었으면 Linear 에서 제목을 읽어 채운다 — 그 제목이 PRO 의
squash 커밋 제목이 된다. 준비되면 아래 명령을 실행하고 결과를 그대로 보고한다. 병합 원칙은
`${CLAUDE_PLUGIN_ROOT}/rules/merging.md`에 있다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/merge-worktree.sh "$1" --title "$2"
```

PRO → integration 은 `--title` 없이 `"$1"` 만 넘긴다.
