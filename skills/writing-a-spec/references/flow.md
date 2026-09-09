# spec 작성 흐름

spec 은 **구현 착수 때** 씁니다. 이슈를 만들 때가 아닙니다 — 그때는 아직 무엇을
정해야 할지도 모릅니다.

spec은 팀이 함께 검토하는 정본이므로 **docs 레포에 저장합니다.**

먼저 현재 workflow 상태를 확인합니다.

`transitioning-workflow-state` 스킬로 `writing-a-spec`, `APP-123`을 전환합니다.

## 저장·양식·동기화

- **저장**: docs 레포의
  `projects/PRO-<번호>-<이름>/spec/APP-<번호>/spec.md`입니다. 프로젝트 폴더는
  `docs-read.sh --project`로 찾고, `docs-commit.sh` worktree에서 브랜치로 올립니다.
  **PR은 열지 않습니다** (`$HOME/.heymoa/moa/rules/issue-workflow.md`).
- **양식**: `$HOME/.heymoa/moa/skills/writing-a-spec/references/spec.md`를 그대로
  씁니다. 같은 APP의 spec이 있으면 새 파일을 만들지 않고 그 파일을 고칩니다.
- **동기화**: Linear 이슈·댓글과 머지된 PRD를 입력으로 읽고, 읽은 docs ref와 SHA를
  spec 머리에 남깁니다. 브랜치를 push한 뒤 이슈에 결정 요약과 브랜치 이름·SHA를 댓글
  하나로 남깁니다. 다음 `writing-a-plan` 단계가 그 브랜치 ref에서 이 경로와 SHA를 다시
  읽으므로, spec 본문을 Linear나 plan에 복사하지 않습니다.

## 1. 문맥을 모읍니다

```bash
$HOME/.heymoa/moa/scripts/repo-context.sh
$HOME/.heymoa/moa/scripts/docs-read.sh --prd PRO-15
$HOME/.heymoa/moa/scripts/docs-read.sh --sha
```

읽는 것: 이슈 본문과 댓글 · 그 프로젝트의 PRD · 건드릴 계약
(`contracts/specs/*.yml`) · 관련 ADR · 지금 코드.

**계약을 읽기 전에 무엇이 원본인지 확인합니다.**

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --cat contracts/README.md
```

owner·source 표가 파일마다 원본이 어디인지 정합니다. 우리 레포가 원본이 아닌 계약은 이번에
바꾸는 대상이 아니라 **지켜야 하는 제약**이고, 그 형식을 spec에 다시 적지 않습니다. 제약이 되는
계약과 ADR 번호를 spec 머리의 `- 근거 계약·ADR:`에 적습니다. `exit 5`면 경로가 옮겨진 것이므로
추측하지 말고 사용자에게 알립니다.

**`--sha` 값을 확인합니다.** spec 머리의 `- 읽은 문서:`에 기록합니다.

이미 spec이 있으면 새로 만들지 말고 **기존 파일을 고칩니다.** spec은 하나만 유지합니다.

## 2. 확인된 의사결정을 검토합니다

이전 `clarifying-decisions` 세션의 요약에서 다음 내용을 확인합니다.

- 어느 대안을 왜 버리나 — 이게 안 나오면 첫 아이디어를 적게 됩니다
- 계약을 깨나. 깬다면 누가 먼저 배포돼야 하나
- 실패를 즉시 감지할 수 있는가
- 못 되돌리는 지점이 어디인가 (데이터가 이미 바뀐 뒤)
- 이번에 일부러 안 할 것은 무엇인가

**계약이 뭐라고 정했는지·코드가 어떻게 생겼는지는 묻지 않고 열어봅니다.**

**사용자가 설계 결정과 위험 요약을 확인하지 않았다면 쓰지 않습니다.**
`/moa:decide spec APP-123`을 안내하고 현재 세션을 끝냅니다.

## 3. worktree를 준비합니다

docs 의 공유 체크아웃을 절대 건드리지 않습니다 (`$HOME/.heymoa/moa/rules/reading-docs.md`).

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --prepare --branch docs/app-123/tool-approval \
  --base docs/pro-15/specs
# → MOA_DOCS_WT=… MOA_DOCS_BRANCH=… MOA_DOCS_BASE=…
```

브랜치는 `docs/app-<번호>/<영문-slug>` 입니다. slug 는 작업 브랜치와 같게 씁니다.

`--base`는 `MOA_PROJECT_BRANCHES=true`일 때 `--prepare`에만 붙입니다. 뒤 호출은 브랜치가
기억합니다. 이름은 레지스트리 `docs.projectBranch` 형식에 PRO 번호를 넣은 것이고, 원격에
없으면 스크립트가 `docs.defaultRef`에서 만듭니다. `false`면 `--base` 없이 팝니다. 같은
프로젝트의 앞선 spec은 이 base에 있으니 1에서 읽을 때 `docs-read.sh --ref <base> --spec`으로
봅니다.

## 4. 씁니다

**Write 도구로** `$MOA_DOCS_WT/<spec 경로>` 에 씁니다. 셸 heredoc 으로 넘기지
않습니다 — 한글·백틱·`$` 가 섞인 문서는 셸을 통과하면 깨집니다.

경로는 이렇게 얻습니다.

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --project PRO-15
# → projects/PRO-15-관측-스택-Grafana-이관
```

**폴더 이름을 추측하지 마세요.** 한글이고, Linear 프로젝트 제목에서 케밥으로 바꾸는
규칙이 확실하지 않습니다. 위 명령으로 정확한 경로를 확인합니다.

양식은 같은 폴더의 `spec.md`입니다. 절을 빼거나 더하지 않습니다.

설계를 글만으로 이해하기 어려울 때만 `<spec 폴더>/docs/`를 만들고 보조 산출물을 더합니다.

- 엔티티·관계가 새로 생기거나 의미가 바뀌면 `docs/domain-erd.md`에 변경 범위만 Mermaid
  `erDiagram`으로 그립니다.
- API·이벤트의 필드, 오류, 호환성 또는 발행·구독 경계를 검토해야 하면
  `docs/openapi.yaml` 또는 `docs/asyncapi.yaml`을 작성합니다. 정본 전체를 복사하지 말고
  이번 변경을 검토하는 데 필요한 계약만 담으며, 파일 머리에 검토용 제안임을 밝힙니다.
- 기존 계약 경로와 변경점만으로 결정이 분명하면 별도 파일을 만들지 않습니다.
- 레포에 기존 Mermaid·OpenAPI·AsyncAPI 검증 명령이 있으면 해당 산출물에 실행합니다.

특히 다음 두 절은 비워 둘 수 없습니다.

- `## 검토한 다른 안` — 비면 설계가 아니라 첫 아이디어입니다
- `## 실패와 되돌리기` — 비면 위험을 안 본 것입니다

문체는 **평어**입니다 (docs 의 설명 산문). 이슈 댓글과 PR 본문은 존댓말입니다.

## 5. 브랜치에 올립니다

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --checkpoint \
  --branch docs/app-123/tool-approval \
  --title "[APP-123] 도구 승인 UX 설계"
# → MOA_DOCS_WT=… MOA_DOCS_BRANCH=… MOA_DOCS_CHECKPOINT=<SHA>
```

`--checkpoint` 는 commit 과 push 까지만 합니다. **PR 을 열지 않습니다** — spec 은 구현의
입력이고 리뷰 관문은 integration PR 하나입니다. 문서 PR 을 따로 열면 구현이 머지를 기다리거나
머지 전에 시작해서 두 벌이 됩니다.

- 제목은 **명사형**으로 끝냅니다
- 출력된 `MOA_DOCS_BRANCH` 와 `MOA_DOCS_CHECKPOINT` 를 받아 둡니다. 다음 단계와 이슈 댓글이
  그 값으로 이 spec 을 찾습니다
- `exit 6` 이면 `projects/` 밖 파일이 섞인 것입니다. **정본을 고치려 한 것이므로**
  그 파일을 되돌리고, 정본 갱신은 사람이 별도 PR 로 한다고 알립니다
- `exit 7` 이면서 push 에 실패했으면 **끝난 것이 아닙니다.** 커밋은 워크트리에 남아 있으니
  원인을 알리고 멈춥니다. 로컬 커밋만으로 다음 단계에 넘기지 않습니다

무엇이 커밋될지 먼저 보여주고 사람의 확인을 받는 것을 권합니다.

## 6. 남깁니다

이슈에 **② 설계 확정** 댓글 하나를 답기 직전에
`$HOME/.heymoa/moa/skills/picking-up-an-issue/references/tracking.md`의 댓글 규칙만 읽습니다.
무엇을 정했고 무엇을 일부러 안 했나, 그리고 spec 브랜치 이름과 SHA. 존댓말입니다.

이어서 실행할 `/moa:plan APP-123`을 안내하고 멈춥니다. plan 은 이 spec 브랜치를 `--ref` 로
읽습니다. 다음 스킬은 새 세션에서 시작합니다.

spec 브랜치를 base 에 합치는 것은 이 단계가 아닙니다. 구현이 끝난 뒤
`finalizing-an-issue` 가 spec 수정분과 함께 처리합니다.

## 하지 않는 것

- 공유 docs 체크아웃에서 `checkout`·`stash`
- `projects/` 밖 파일 고치기
- 계약 정본 전체를 spec 에 베끼기 (변경 검토에 필요한 제안만 `docs/`에 둡니다)
- 남의 계약의 식별자 형식·정규식·필드 목록을 spec 에 다시 적기 — 경로와 ADR 번호로 가리킵니다
- 검증한 적 없는 상수·임계·버전을 확정된 값처럼 적기 — 코드 심볼을 가리킵니다
- 표본을 열지 않고 완료 기준의 수치 적기 — 판정할 수 없으면 열린 질문에 둡니다
- 날짜·상태·담당·진행률 적기
- 구현 코드 블록 적기
