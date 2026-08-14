---
description: spec 을 공격해서 이 레포의 구현 계획을 씁니다
argument-hint: "[APP-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*)
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`

## docs 는 언제 것인가

- docs 시점: !`${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha`

## 할 일

`moa:writing-a-plan` 스킬로 아래 이슈의 구현 계획을 쓴다.

이슈: $1

`$1` 이 비었으면 `MOA_ISSUE_HINT` 를 쓰고, 그것도 비었으면 묻는다.

**첫 동작은 spec 확인이다.** `docs-read.sh --spec <이슈>` 가 `exit 5` 면 계획을
쓰지 말고 `/moa:spec` 이 먼저라고 알리고 멈춘다. spec 없이 쓰면 이슈 본문을
옮겨 적게 된다.

읽은 SHA 를 plan 머리에 박는다. 그게 없으면 나중에 이 계획이 낡았는지 알 방법이 없다.
