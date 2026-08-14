---
description: 너무 큰 이슈를 서브이슈로 쪼개고 순서를 겁니다
argument-hint: "[APP-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*)
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`

## 할 일

`moa:decomposing-issues` 스킬로 아래 이슈를 본다.

이슈: $1

`$1` 이 비었으면 `MOA_ISSUE_HINT` 를 쓰고, 그것도 비었으면 묻는다.

**먼저 안 쪼개는 쪽을 본다.** 쪼갤 근거가 `티켓 1 = PR 1 = 리뷰 1 = 되돌림 1` 을
넘어서는지 확인하고, 안 넘으면 쪼개지 말자고 말한다. 다만 이슈가 두 레포 이상에
걸치면 그건 무조건 쪼갠다.
