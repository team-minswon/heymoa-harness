---
name: finalizing-an-issue
state: finalizing-an-issue
description: Use when a HeyMoa Linear issue (APP-nnn) is implemented and verified and needs to be landed. Syncs what implementation settled back into the docs repo (spec corrections, added artifacts, contract mirrors), merges the docs and implementation branches, closes the Linear issue, then removes the worktree and resyncs the local branch. Use after implementation, as the last step of an issue.
---

# 이슈를 마감하는 법

구현이 끝난 이슈 하나를 닫습니다. docs 반영, 병합, Linear 종료, 로컬 정리를 한 순서로
처리해 **어느 하나만 끝난 상태**를 남기지 않습니다.

여기서 docs의 방향이 바뀝니다. 착수 전에는 docs가 구현의 입력이지만, 마감에서는 구현이
확정한 내용이 docs로 갑니다. 단계별 방향은
`$HOME/.heymoa/moa/rules/issue-workflow.md`가 정합니다.

## 로딩 지침

1. 무엇을 보고 무엇을 막을지 확인할 때 `references/rules.md`를 읽습니다.
2. 실제 반영과 병합을 시작할 때 `references/flow.md`를 읽습니다.
3. 이슈 댓글을 쓰기 직전에
   `$HOME/.heymoa/moa/skills/picking-up-an-issue/references/tracking.md`를 읽습니다.
4. docs 문서를 고칠 때 `$HOME/.heymoa/moa/rules/writing-style.md`를 읽습니다.

## 저장·양식·동기화

- **저장**: 코드는 구현 레포의 base 브랜치, 설계 반영은 docs 레포, 완료 기록은 Linear입니다.
  세 곳 중 하나라도 빠지면 마감이 아닙니다.
- **양식**: spec 수정은 `writing-a-spec/references/spec.md`의 절 구조를 유지합니다. PR 본문은
  `$HOME/.heymoa/moa/rules/writing-a-pr.md`, 완료 댓글은 `tracking.md`의 ⑤입니다.
- **동기화**: docs가 구현보다 먼저 base에 들어갑니다. base는 코드와 같은 계층입니다 —
  이슈 마감은 commit 동기화(PRO 브랜치, PRO가 없는 레포는 `main`), 프로젝트 마감은
  PRO → `main` PR. 이유는 `references/rules.md`에 있습니다.
