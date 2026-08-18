---
description: 검토 전 프로젝트의 구현 이슈 초안과 의존 관계를 docs에 쓰고 PR을 엽니다
argument-hint: "PRO-번호"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*)
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`
- workflow 상태: !`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh status`

## 할 일

`moa:drafting-project-issues` 스킬로 `$1`의 구현 이슈 초안을 만들고 전체 프로젝트 문서를
한 docs PR로 연다. Linear에는 발행하지 않는다. `$1`이 비었으면 PRO 번호를 묻는다.
