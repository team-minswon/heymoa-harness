---
description: 합의된 PRD 로 Linear 프로젝트와 구현 이슈들을 만듭니다
argument-hint: "PRO-번호"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*)
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`

## 할 일

`moa:opening-a-project` 스킬로 아래 프로젝트를 연다.

프로젝트: $1

`$1` 이 비었으면 어느 PRO 인지 묻는다. **추측하지 않는다.**

**첫 동작은 머지 확인이다.** `docs-read.sh --project $1` 이 `exit 5` 면 PRD 가 아직
`origin/main` 에 없다는 뜻이다. 열린 PR 을 짚어주고 멈춘다 — 합의 전에 일을 나누면
합의 안 된 것으로 나뉜다.
