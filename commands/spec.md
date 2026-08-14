---
description: 설계를 캐물어 정하고 docs 레포에 spec 을 내립니다
argument-hint: "[APP-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*)
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`

## docs 는 언제 것인가

- docs 시점: !`${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha`

## 할 일

`moa:writing-a-spec` 스킬로 아래 이슈의 설계를 정하고 쓴다.

이슈: $1

`$1` 이 비었으면 `MOA_ISSUE_HINT` 를 쓰고, 그것도 비었으면 묻는다.

**캐묻기가 먼저다.** 사람이 "이제 같은 그림을 보고 있다"고 하기 전에는 파일을
쓰지 않는다. docs 의 공유 체크아웃은 건드리지 않는다 — `docs-commit.sh` 가 판
워크트리에만 쓴다.
