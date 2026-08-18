---
description: PRD에서 필요한 프로젝트 공통 문서만 골라 같은 docs 브랜치에 작성합니다
argument-hint: "PRO-번호"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*)
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`
- workflow 상태: !`${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh status`

## 할 일

`moa:writing-project-docs` 스킬로 `$1`의 PRD에서 필요한 프로젝트 공통 문서만 작성한다.
`$1`이 비었으면 추측하지 말고 PRO 번호를 묻는다.
