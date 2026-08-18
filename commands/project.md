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
