---
description: 확인된 제품 결정을 PRD로 쓰고 전용 docs 브랜치에 checkpoint를 남깁니다
argument-hint: "[주제 | PRO-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*)
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`

## docs 는 언제 것인가

- docs 시점: !`${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha`
- workflow 상태: !`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh status`

## 번호는 어디까지 갔나

- 마지막 프로젝트들: !`${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --ls projects/ 2>/dev/null | sed -n 's|^projects/\(PRO-[0-9]*-[^/]*\)/.*|\1|p' | sort -u -t- -k2 -n | tail -8`

## 할 일

`moa:writing-a-prd` 스킬로 아래 프로젝트의 PRD를 쓴다. 결정 확인 인계가 없으면 PRD를
쓰지 말고 `moa:clarifying-decisions`로 결정부터 확인한다.

대상: $1

`$1` 이 `PRO-<번호>` 면 그 프로젝트를 **고치는 것**이고, 그 외에는 **새로 만드는 것**이다.
새로 만들 때 번호는 위 목록의 마지막 다음이다 — 재사용하지 않는다.

`$1` 이 비었으면 무엇을 프로젝트로 만들지 묻는다.
