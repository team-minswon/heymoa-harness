---
name: writing-a-spec
description: Use when a HeyMoa Linear issue (APP-nnn) is decided but its design is not — grills the design round by round with the human, then writes spec.md into the docs repo at projects/PRO-N/spec/APP-nnn/ through a dedicated git worktree and opens a PR. Use after picking up an issue and before writing a plan. Never touches the shared docs checkout.
---

# spec 을 쓰는 법

spec 은 **구현 착수 때** 씁니다. 이슈를 만들 때가 아닙니다 — 그때는 아직 무엇을
정해야 할지도 모릅니다.

spec 은 **docs 레포**에 삽니다. 팀이 보는 정본이라 이 레포에 두지 않습니다.

## 1. 문맥을 모읍니다

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --prd PRO-15
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha
```

읽는 것: 이슈 본문과 댓글 · 그 프로젝트의 PRD · 건드릴 계약
(`contracts/specs/*.yml`) · 관련 ADR · 지금 코드.

**`--sha` 값을 챙깁니다.** spec 머리의 `- 읽은 문서:` 에 박습니다.

이미 spec 이 있으면 새로 쓰지 말고 **고칩니다.** 두 벌이 생기면 갈라집니다.

## 2. 캐묻습니다

`grilling` 스킬을 씁니다. spec 층에서 캐물을 것은 이겁니다.

- 어느 대안을 왜 버리나 — 이게 안 나오면 첫 아이디어를 적게 됩니다
- 계약을 깨나. 깬다면 누가 먼저 배포돼야 하나
- 잘못됐을 때 조용히 죽나 시끄럽게 죽나
- 못 되돌리는 지점이 어디인가 (데이터가 이미 바뀐 뒤)
- 이번에 일부러 안 할 것은 무엇인가

**계약이 뭐라고 정했는지·코드가 어떻게 생겼는지는 묻지 않고 열어봅니다.**

**사람이 "이제 같은 그림을 보고 있다"고 하기 전에는 쓰지 않습니다.**

## 3. 워크트리를 팝니다

docs 의 공유 체크아웃을 절대 건드리지 않습니다 (`rules/reading-docs.md`).

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-commit.sh --prepare --branch docs/app-123/agent-tools
# → MOA_DOCS_WT=… MOA_DOCS_BRANCH=… MOA_DOCS_BASE=…
```

브랜치는 `docs/app-<번호>/<영문-slug>` 입니다. slug 는 작업 브랜치와 같게 씁니다.

## 4. 씁니다

**Write 도구로** `$MOA_DOCS_WT/<spec 경로>` 에 씁니다. 셸 heredoc 으로 넘기지
않습니다 — 한글·백틱·`$` 가 섞인 문서는 셸을 통과하면 깨집니다.

경로는 이렇게 얻습니다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --project PRO-15
# → projects/PRO-15-관측-스택-Grafana-이관
```

**폴더 이름을 추측하지 마세요.** 한글이고, Linear 프로젝트 제목에서 케밥으로 바꾸는
규칙이 확실하지 않습니다. 위 명령이 정확한 경로를 냅니다.

양식은 `templates/spec.md` 입니다. 절을 빼거나 더하지 않습니다.

특히 이 둘이 비면 되돌려 보냅니다.

- `## 무엇을 포기했나` — 비면 설계가 아니라 첫 아이디어입니다
- `## 어떻게 실패하나` — 비면 위험을 안 본 것입니다

문체는 **평어**입니다 (docs 의 설명 산문). 이슈 댓글과 PR 본문은 존댓말입니다.

## 5. 내립니다

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-commit.sh --finish \
  --branch docs/app-123/agent-tools \
  --title "[APP-123] 도구 승인 UX 설계" \
  --body-file <본문 파일>
```

- 제목은 **명사형**으로 끝냅니다
- 본문에 `Closes APP-123` 은 쓰지 않습니다 — 이건 docs 레포 PR 이고, 이슈를 닫는 것은
  구현 PR 입니다. 대신 이슈를 링크합니다
- `exit 6` 이면 `projects/` 밖 파일이 섞인 것입니다. **정본을 고치려 한 것이므로**
  그 파일을 되돌리고, 정본 갱신은 사람이 별도 PR 로 한다고 알립니다

먼저 `--dry-run` 으로 무엇이 커밋될지 보여주고 사람의 확인을 받는 것을 권합니다.

## 6. 남깁니다

이슈에 **② 설계 확정** 댓글 하나를 답니다 (`rules/issue-tracking.md`).
무엇을 정했고 무엇을 일부러 안 했나, 그리고 spec PR 링크. 존댓말입니다.

다음은 `/moa:plan APP-123` 이라고 제안하고 **멈춥니다.**

PR 이 아직 안 머지됐으면 그 사실을 함께 알립니다 — plan 이 `origin/main` 을 먼저
보기 때문에 어디서 읽을지가 달라집니다.

## 하지 않는 것

- 공유 docs 체크아웃에서 `checkout`·`stash`
- `projects/` 밖 파일 고치기
- 계약 스키마를 spec 에 베끼기 (가리킵니다)
- 날짜·상태·담당·진행률 적기
- 구현 코드 블록 적기
