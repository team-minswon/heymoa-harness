---
name: writing-a-prd
description: Use when a HeyMoa product capability needs to become a project — grills the idea against docs/product, then writes projects/PRO-N-<name>/prd.md (plus architecture.md and contract.md when the project changes structure or contracts) into the docs repo through a dedicated worktree and opens a PR for team review. The first stage of the HeyMoa workflow, before Linear projects and issues exist.
---

# PRD 를 쓰는 법

여기가 흐름의 **첫 칸**입니다. 아직 Linear 프로젝트도 이슈도 없습니다.

```
product 기능 명세 → 캐묻기 → PRD → docs PR → 팀 리뷰 → 합의 → 프로젝트·이슈
```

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

## 3. 캐묻습니다

`grilling` 스킬을 씁니다. PRD 층에서 캐물을 것은 이겁니다.

- 지금 무엇이 불편한가 — **사실인가 짐작인가.** 숫자면 언제 어떻게 쟀나
- 이번에 **안 할 것**은 무엇인가. 그게 없으면 spec 을 깎을 기준이 없습니다
- 무엇이 관측되면 끝인가
- 어느 레포가 닿나. 계약이 바뀌나
- 구조를 바꾸나 — 바꾸면 `architecture.md` 가 필요합니다

**사람이 "이제 같은 그림을 보고 있다"고 하기 전에는 쓰지 않습니다.**

## 4. 워크트리를 팝니다

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-commit.sh --prepare --branch docs/pro-31/meeting-viewer
```

## 5. 씁니다

**Write 도구로** `$MOA_DOCS_WT/projects/PRO-31-<한글-케밥>/` 아래에 씁니다.

| 파일 | 언제 |
|---|---|
| `prd.md` | 항상. 양식은 `templates/prd.md` |
| `architecture.md` | 구조가 바뀔 때만. 양식은 `templates/project-architecture.md` |
| `contract.md` | 계약이 바뀔 때만. 양식은 `templates/project-contract.md` |

**두 곁문서는 제안입니다.** 정본은 `docs/architecture/` 와 `docs/contracts/` 이고
이 하네스는 거기 쓰지 않습니다. 두 문서 끝의 `## 정본에 반영할 것` 체크박스가
합의 뒤 사람이 할 일을 남깁니다.

**전체 구조를 옮겨 적지 마세요.** 바꾸는 부분만 쓰고 나머지는 정본을 가리킵니다.
사본은 반드시 어긋납니다.

`## 하는 것` 의 각 줄이 이슈 하나가 됩니다. 줄 하나가 여러 레포에 걸치면
**레포별로 가릅니다** — 라벨이 레포와 1:1이라 안 가르면 라벨이 거짓말이 됩니다.

문체는 **평어**입니다.

## 6. 내립니다

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-commit.sh --finish \
  --branch docs/pro-31/meeting-viewer \
  --title "PRO-31 회의 실시간 뷰어" --body-file <본문 파일>
```

PR 본문은 리뷰어가 무엇을 봐야 하는지로 씁니다 — 무엇을 바꾸는가 한 줄, 닿는 곳,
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
