---
name: writing-an-issue
state: writing-an-issue
description: Use internally whenever a HeyMoa Linear issue or sub-issue must be created or updated — applies the shared title, body, field, deduplication, and source-of-truth contract. Called by opening-a-project and decomposing-issues rather than used as a standalone workflow.
---

# Linear 이슈를 쓰는 법

이 skill은 프로젝트 생성과 이슈 분할에서 공통으로 쓰는 이슈 작성 절차를 소유합니다.

## 저장·양식·동기화

- **저장**: 이슈·필드·관계의 정본은 Linear입니다. 별도 Markdown 이슈 파일을 만들지
  않습니다.
- **양식**: `references/issue.md`
- **규칙**: 이슈를 만들거나 고치기 직전에만 `references/rules.md`를 읽습니다.
- **흐름**: 실제 저장 작업을 시작할 때만 `references/flow.md`를 읽습니다.
- **동기화**: 만들기 전에 제목·본문·댓글로 중복을 확인합니다. 같은 이슈가 있으면 새로
  만들지 않고 기존 이슈를 고칩니다. 저장 뒤 다시 읽어 team·project·label 둘·assignee·
  priority·state와 관계가 요청한 값인지 확인합니다.

## 로딩 지침

1. skill이 선택되면 이 `SKILL.md`만 읽습니다.
2. 이슈 생성·수정이 확정되면 `references/rules.md`와 `references/flow.md`를 읽습니다.
3. 본문을 작성할 때 `$HOME/.heymoa/moa/rules/writing-style.md`와 `references/issue.md`를
   읽습니다.

다른 skill은 이 파일들의 내용을 복사하지 않고 `writing-an-issue`를 호출합니다.
