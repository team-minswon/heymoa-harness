# PRD 작성 흐름

이 단계에서는 아직 Linear 프로젝트나 이슈를 만들지 않습니다.

```
product 기능 명세 → 의사결정 확인 → PRD → docs PR → 팀 리뷰 → 합의 → 프로젝트·이슈
```

## 저장·양식·동기화

- **저장**: docs 레포의 `projects/PRO-<번호>-<한글-케밥>/prd.md` 입니다. 공유
  체크아웃이 아니라 `docs-commit.sh`가 만든 worktree에 쓰고 PR로 합칩니다.
- **양식**: `${CLAUDE_PLUGIN_ROOT}/skills/writing-a-prd/references/prd.md`를 그대로
  씁니다. 구조나 계약이 바뀔 때만 같은 폴더의 `architecture.md`와 `contract.md`를
  추가합니다.
- **동기화**: 제품 근거는 매번 `docs-read.sh`로 현재 ref에서 다시 읽습니다. PRD가
  `origin/main`에 머지된 뒤에만 `opening-a-project`가 Linear 프로젝트와 이슈를 만들고,
  그 스킬이 발급된 APP 번호만 PRD의 `## 이슈`에 다시 적습니다. Linear의 상태·날짜·
  진행률은 PRD로 복사하지 않습니다.

## 1. 근거를 모읍니다

`docs/product/` 가 제품 의도의 정본입니다. **읽는 순서가 정해져 있습니다** —
`foundation.md` → `market/` → `definition/` → `roadmap/`. `ledger/decisions.md` 는
순서 밖에서 전방위로 참조됩니다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --ls product/
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh product/definition/…
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha
```

**docs 의 규칙을 그대로 지킵니다.**

- 결정은 `product/ledger/decisions.md` 한 곳입니다. 다른 문서는 **결정 이름으로
  링크**하고 번호를 본문에 노출하지 않습니다
- **출처 없는 수치를 쓰지 않습니다.** 확인 못 한 것은 "미확인"입니다
- 코드·이슈가 있다는 것은 제품 판단의 근거가 아닙니다

## 2. 번호를 정합니다

**번호 정본은 폴더명입니다.** 마지막 번호 다음을 씁니다. 재사용하지 않습니다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --ls projects/ \
  | sed -n 's|^projects/PRO-\([0-9]*\)-.*|\1|p' | sort -n | tail -1
```

폴더 이름은 `PRO-<번호>-<한글-케밥>` 입니다. 이름은 사람과 함께 정합니다.

## 3. 의사결정을 확인합니다

`clarifying-decisions` skill을 씁니다. PRD에서 확인할 내용은 다음과 같습니다.

- 지금 무엇이 불편한가 — **사실인가 짐작인가.** 숫자면 언제 어떻게 쟀나
- 이번에 **안 할 것**은 무엇인가. 제외 범위가 없으면 spec의 범위를 정할 수 없습니다
- 무엇이 관측되면 끝인가
- 어느 레포가 영향을 받는가. 계약이 바뀌는가
- 구조를 바꾸나 — 바꾸면 `architecture.md` 가 필요합니다

**사용자가 범위와 결정 요약을 확인하기 전에는 쓰지 않습니다.**

## 4. worktree를 준비합니다

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-commit.sh --prepare --branch docs/pro-31/meeting-viewer
```

## 5. 씁니다

**Write 도구로** `$MOA_DOCS_WT/projects/PRO-31-<한글-케밥>/` 아래에 씁니다.

| 파일 | 언제 |
|---|---|
| `prd.md` | 항상. 양식은 같은 폴더의 `prd.md` |
| `architecture.md` | 구조가 바뀔 때만. 양식은 같은 폴더의 `architecture.md` |
| `contract.md` | 계약이 바뀔 때만. 양식은 같은 폴더의 `contract.md` |

**두 보조 문서는 제안입니다.** 정본은 `docs/architecture/`와 `docs/contracts/`이고
이 하네스는 거기 쓰지 않습니다. 두 문서 끝의 `## 정본에 반영할 것` 체크박스가
합의 뒤 사람이 할 일을 남깁니다.

**전체 구조를 옮겨 적지 마세요.** 바꾸는 부분만 쓰고 나머지는 정본을 가리킵니다.
사본은 반드시 어긋납니다.

`## 하는 것`의 각 줄이 이슈 하나가 됩니다. 줄 하나가 여러 레포와 관련되면
**레포별로 나눕니다** — 라벨이 레포와 1:1이므로 나누지 않으면 라벨이 부정확해집니다.

문체는 **평어**입니다.

## 6. PR을 엽니다

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-commit.sh --finish \
  --branch docs/pro-31/meeting-viewer \
  --title "PRO-31 회의 실시간 뷰어" --body-file <본문 파일>
```

PR 본문은 리뷰어가 확인할 내용으로 씁니다 — 변경 요약 한 줄, 영향받는 레포,
계약이 바뀌면 그 사실, 그리고 **아직 안 정한 것**. 존댓말입니다.

`exit 6` 이면 `projects/` 밖을 건드린 것입니다. 정본 갱신은 사람이 별도 PR 로 합니다.

## 7. 멈춥니다

**여기서 하네스가 할 일은 끝입니다.** 다음은 사람의 리뷰이고, 하네스가 대신
머지하지 않습니다.

머지된 뒤 `/moa:project PRO-31` 로 Linear 프로젝트와 이슈를 만든다고 알리고 멈춥니다.

## 하지 않는 것

- `product/`·`architecture/`·`contracts/`·`adr/` 고치기 (읽기만 합니다)
- PR 을 스스로 머지하기
- Linear 프로젝트·이슈를 여기서 만들기 (합의 전입니다)
- 상태·완료일·스프린트·진행률 적기 (Linear 이 정본입니다)
- 확인 못 한 숫자를 사실처럼 적기
