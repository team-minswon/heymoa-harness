---
description: main에 병합된 프로젝트 이슈 초안을 승인 후 Linear에 발행합니다
argument-hint: "PRO-번호"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*), mcp__plugin_linear_linear__*
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`
- workflow 상태: !`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh status`

## 할 일

`moa:opening-a-project` 스킬로 아래 프로젝트의 검토된 초안을 Linear에 발행한다. 생성
미리보기를 보여주고 사용자 승인을 받은 뒤에만 쓴다.

프로젝트: $1

`$1` 이 비었으면 어느 PRO 인지 묻는다. **추측하지 않는다.**
