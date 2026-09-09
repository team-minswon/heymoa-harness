# PRD 작성 흐름

```mermaid
flowchart LR
    DECIDE["결정 확인"] --> PRD["PRD checkpoint"] --> DOCS["선택 문서"]
    DOCS --> DRAFTS["이슈 초안"] --> REVIEW["docs PR 검토"]
    REVIEW -->|"main 병합 + 발행 승인"| LINEAR["Linear 발행"]
```

## 저장·양식·동기화

- **저장**: docs 레포의 `projects/PRO-N-<한글-케밥>/prd.md`입니다.
- **양식**: 이 스킬의 `references/prd.md`를 사용합니다. 현재 docs 규약과 차이가 있는지
  `docs-read.sh --cat projects/prd-template.md`로 확인하되, 낡은 표현과 운영 설명은 복사하지
  않습니다.
- **동기화**: 전용 `docs/pro-N/<slug>` 브랜치에서 checkpoint만 남깁니다. 프로젝트 문서와
  이슈 초안이 붙은 뒤 다음 스킬이 하나의 검토 PR을 엽니다.

## 1. 근거와 결정 인계를 확인합니다

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --sha
$HOME/.heymoa/moa/scripts/docs-read.sh --cat projects/prd-template.md
```

근거를 읽기 전에 `transitioning-workflow-state` 스킬로 `writing-a-prd`, `PRO-31`을
전환합니다.

`docs/product/`는 `foundation.md` → `market/` → `definition/` → `roadmap/` 순서로 읽고,
`ledger/decisions.md`는 필요한 결정을 찾을 때 함께 봅니다.

이전 세션의 결정 요약, 제외 범위, 성공 기준, 영향받는 제품·레포, 열린 질문을 확인합니다.
인계가 없거나 사용자가 요약을 확인하지 않았다면 `clarifying-decisions`를 먼저 수행하고 현재
세션을 끝냅니다.

## 2. 번호와 이름을 정합니다

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --ls projects/ \
  | sed -n 's|^projects/PRO-\([0-9]*\)-.*|\1|p' | sort -n | tail -1
```

새 프로젝트는 마지막 번호 다음을 쓰며 재사용하지 않습니다. 기존 PRO 번호가 입력되면 새
폴더를 만들지 않고 정확한 경로를 `docs-read.sh --project`로 찾습니다.

## 3. PRD를 씁니다

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --prepare \
  --branch docs/pro-31/<영문-slug>
```

PRD에는 제품 문제, 사용자 결과, 현재와 목표, 범위, 제외 범위, 성공 기준, 영향과 열린 결정을
적습니다. 구조·계약·ERD·운영 상세는 본문에 넣지 않습니다.

**여기서 멈추는 선이 있습니다.** 예상 이슈, 기능 분해, 구현 순서를 적지 않습니다. 지금은
무엇을 쪼갤지 판단할 근거가 없고, `drafting-project-issues`가 프로젝트 문서까지 읽은 뒤에
다시 정합니다. 미리 적어 두면 그 단계가 근거 없는 목록을 물려받습니다.

Mermaid는 사용자 흐름이나 프로젝트 경계를 글보다 명확하게 보여줄 때 사용합니다. 실제 이름을
쓰고 정상 경로뿐 아니라 중요한 실패·복구 경로도 표시합니다.

한국어 문장을 마지막에 다시 읽습니다. 번역투, 불필요한 명사 나열, 모호한 역할 표현을 고치되
식별자·경로·계약 이름은 바꾸지 않습니다.

## 4. 사용자에게 확인받습니다

작성한 PRD를 보여주고 범위·제외 범위·성공 기준·영향을 확인받습니다. 수정 요청이 있으면
반영한 뒤 다시 보여줍니다. 확인 전에는 checkpoint를 남기지 않습니다.

문서 선택표를 PRD에 적지 않습니다. 어떤 프로젝트 문서가 필요한지는 다음 스킬이
`writing-project-docs/references/catalog.md`로 정합니다.

## 5. checkpoint를 남기고 인계합니다

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --checkpoint \
  --branch docs/pro-31/<영문-slug> \
  --title "[PRO-31] <프로젝트 이름> PRD"
```

`/moa:project-docs PRO-31`을 안내하고, 현재 세션에서 프로젝트 문서나 이슈 초안을 이어
쓰지 않습니다.

## 하지 않는 것

- `product/`·`architecture/`·`contracts/`·`adr/` 수정
- PR 생성·병합
- Linear 프로젝트·이슈 생성
- 확인하지 못한 수치나 APP 번호 작성
- 예상 이슈 목록·기능 분해·구현 순서 작성
