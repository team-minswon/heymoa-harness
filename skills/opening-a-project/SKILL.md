---
name: opening-a-project
state: opening-a-project
description: Use when a reviewed HeyMoa project bundle containing a PRD, project documents, and PRO-N-Ixx issue drafts is merged to docs origin/main. Previews and, only after explicit user approval, publishes a Linear project and issues, verifies relationships, and opens a docs PR that maps draft IDs to APP numbers.
---

# 프로젝트를 여는 법

## 로딩 지침

1. 프로젝트 생성 조건을 확인할 때 `references/rules.md`를 읽습니다.
2. 생성이 확정되면 `references/flow.md`를 읽습니다.
3. Linear 프로젝트 필드는 작성 직전에 `$HOME/.heymoa/moa/rules/writing-style.md`와
   `references/project.md`를 읽습니다.
4. 이슈를 만들 때만 `writing-an-issue` skill의 규칙, 흐름, 양식을 읽습니다.

프로젝트 문서 PR이 머지되지 않았거나 사용자가 발행을 승인하지 않았으면 어떤 Linear 항목도
만들지 않습니다.
