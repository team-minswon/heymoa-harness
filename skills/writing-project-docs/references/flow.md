# 프로젝트 보조 문서 작성 흐름

## 저장·양식·동기화

- **저장**: `projects/PRO-N-<이름>/docs/README.md`와 선택한 문서입니다.
- **양식**: `references/catalog.md`로 고른 양식만 같은 폴더에서 읽습니다.
- **동기화**: PRD와 같은 docs worktree·브랜치를 이어 쓰고 `--checkpoint`로 commit과 push까지
  남깁니다. PR은 다음 `drafting-project-issues` 단계가 엽니다.

## 1. 세션을 시작합니다

`transitioning-workflow-state` 스킬로 `writing-project-docs`, `PRO-31`을 전환합니다.

인계에 기록된 docs 브랜치에서 PRD를 읽습니다.

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh \
  --ref docs/pro-31/<영문-slug> --prd PRO-31
```

인계가 없다면 `docs-read.sh --prd PRO-31`로 PRD가 이미 병합된 기존 프로젝트인지
확인합니다. checkpoint 브랜치 이름은 추측하지 않습니다.

## 2. 필요한 문서만 고릅니다

PRD의 변화와 열린 질문을 `catalog.md`에 대조합니다. 선택 결과를 먼저 보여줍니다.

```text
만듦: architecture.md — server와 web의 책임 경계가 바뀜
만들지 않음: erd.md — 엔터티와 관계가 바뀌지 않음
```

사용자가 선택과 제외 이유를 확인한 뒤에만 문서를 씁니다.

## 3. 같은 worktree를 엽니다

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --prepare \
  --branch docs/pro-31/<영문-slug>
```

이전 PRD checkpoint 뒤의 깨끗한 worktree만 재사용합니다.

## 4. 색인과 선택 문서를 씁니다

`docs/README.md`에는 실제로 만든 문서만 링크하고 관계를 Mermaid로 표시합니다.
각 문서는 바뀌는 부분만 다룹니다. 프로젝트 전체 구조를 다시 설명하지 않습니다.

## 5. checkpoint를 남기고 인계합니다

색인, 핵심 다이어그램, `미확인`, 열린 위험을 보여주고 사용자 확인을 받습니다. 수정 요청이
있으면 반영한 뒤 다시 보여줍니다. 확인 전에는 완료를 선언하지 않습니다.

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --checkpoint \
  --branch docs/pro-31/<영문-slug> \
  --title "[PRO-31] 프로젝트 보조 문서"
```

`/moa:draft-issues PRO-31`을 안내하고 다음 스킬을 현재 세션에서 실행하지 않습니다.
