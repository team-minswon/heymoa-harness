---
description: PRD나 spec을 쓰기 전에 근거를 조사하고 사용자와 결정을 구체화합니다
argument-hint: "prd <주제 | PRO-번호> | spec APP-번호"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/*), Bash(git:*), Bash(gh:*), mcp__plugin_linear_linear__*
---

## 지금 여기

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`
- docs 시점: !`${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha`

## 할 일

`$1`이 `prd`면 `$2`의 제품 범위, `spec`이면 `$2`의 설계 결정을
`moa:clarifying-decisions` 스킬로 확인한다. 결정 요약을 사용자가 확인한 뒤 다음 세션으로
인계한다. 새 PRD 주제라면 결정 세션은 `PRD-<영문-slug>`를 임시 범위로 쓰고, 결정 요약을
확인한 직후 다음 PRO 번호를 정해 인계한다. 종류나 대상이 비었으면 추측하지 말고 묻는다.
