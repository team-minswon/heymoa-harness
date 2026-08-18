# Linear 프로젝트 생성 흐름

**합의된 뒤에만 돕니다.** PRD 가 아직 PR 에 있으면 합의 안 된 것으로 일이 나뉩니다.

## 저장·양식·동기화

- **저장**: 프로젝트와 이슈의 정본은 Linear입니다. 프로젝트를 별도 Markdown 파일로
  만들지 않고, 근거 PRD만 docs의 `projects/PRO-<번호>-<이름>/prd.md`에 둡니다.
- **양식**: 프로젝트는
  `${CLAUDE_PLUGIN_ROOT}/skills/opening-a-project/references/project.md`, 이슈는
  `moa:writing-an-issue` 스킬의 `references/issue.md`를 따릅니다.
- **동기화**: 머지된 PRD의 `## 하는 것`만 Linear 이슈로 옮깁니다. 같은 PRO/APP가
  있으면 새로 만들지 않고 기존 항목을 고칩니다. 생성 뒤 관계를 Linear에서 되읽고,
  발급된 APP 번호만 PRD의 `## 이슈`에 적어 docs PR을 엽니다. 이후 상태·담당·일정은
  Linear에서만 바꾸며 PRD에 복사하지 않습니다.

## 1. 머지됐는지 봅니다

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --project PRO-31
```

`exit 5` 면 `origin/main` 에 아직 없다는 뜻입니다. **멈추고** 열린 PR 을 짚어줍니다.

```bash
gh pr list -R team-minswon/docs --search "PRO-31"
```

이미 Linear 에 같은 번호의 프로젝트가 있는지도 봅니다 (`list_projects`).
있으면 새로 만들지 말고 **그것을 고칩니다.**

## 2. PRD 를 읽습니다

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --prd PRO-31
```

`## 하는 것` 의 각 줄이 이슈 하나가 됩니다. `## 안 하는 것` 은 이슈로 만들지
**않습니다** — 거기 적힌 "나중에 할 것"에 번호가 붙어 있으면 그것만 확인합니다.

## 3. 프로젝트를 만듭니다

양식은 같은 폴더의 `project.md`입니다. 번호와 이름은 폴더명이 정본이라 그대로 씁니다.

**description 에 본문을 넣지 않습니다.** `무엇을 바꾸는가` 한 줄 · 영향받는 레포 ·
PRD 링크까지입니다.

Sprint 1 이 MVP 범위를 통째로 description 에 넣었다가 골이 바뀐 뒤에도 안 고쳐진
선례가 있습니다. **변하는 값은 Linear 필드가, 왜·무엇을은 PRD 가 갖습니다.**

## 4. 이슈를 만듭니다

`moa:writing-an-issue` 스킬로 만듭니다. `## 하는 것` 한 줄 → 이슈 하나입니다.
**줄 하나가 여러 레포에 관련되면 레포별로 나눕니다.**
라벨이 레포와 1:1이므로 나누지 않으면 라벨과 plan 저장 경로가 부정확해집니다.

만들기 전에 `list_issues` + `list_comments` 로 **중복부터 봅니다**
(`skills/decomposing-issues` 와 같은 이유).

```
save_issue(
  team     = <MOA_LINEAR_TEAM>
  title    = <명사형>
  description = <moa:writing-an-issue 의 references/issue.md 본문>
  project  = <방금 만든 프로젝트>
  labels   = [<이슈 대상 레포의 linearLabel>]   # null 이면 생략
  assignee = me
  state    = Todo   또는   Backlog
)
```

라벨을 정하려면 그 이슈가 어느 레포 일인지 알아야 합니다. PRD 의
`- 영향받는 서비스:`와
줄 내용으로 정하고, **애매하면 지어내지 말고 묻습니다.**

이슈 본문에 설계를 적지 않습니다. spec 은 착수 때 씁니다 — 지금은 `설계:` 줄도
없습니다.

## 5. 순서를 겁니다

`blocks`/`blockedBy` relation 으로만 겁니다. 선행은 `Todo`, 후행은 `Backlog`.

```
save_issue(id="APP-402", blockedBy=["APP-401"])
```

다 걸고 `get_issue(includeRelations=true)` 로 **되읽어 사이클을 확인합니다.**

계약이 바뀌는 프로젝트면 대개 **계약 합의 → 발행 쪽 → 소비 쪽** 순서입니다.
`contract.md`에 순서 다이어그램이 있으면 그대로 옮깁니다.

## 6. PRD 에 번호를 적습니다

PRD의 `## 이슈` 절에 만든 번호를 적고 docs PR을 한 번 더 엽니다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-commit.sh --prepare --branch docs/pro-31/issues
# Write 도구로 prd.md 의 ## 이슈 절만 고침
${CLAUDE_PLUGIN_ROOT}/scripts/docs-commit.sh --finish \
  --branch docs/pro-31/issues --title "PRO-31 이슈 번호 기재"
```

**번호만 적습니다.** 제목·상태·날짜는 적지 않습니다. 해당 값은 Linear에서 관리합니다.

## 7. 끝나면

만든 프로젝트와 이슈를 순서와 함께 보여줍니다. 착수 가능한 것(`Todo`)이 무엇인지
짚어주고, 첫 이슈로 `/moa:issue APP-401` 을 제안하고 **멈춥니다.**

## 하지 않는 것

- PRD 가 머지되기 전에 만들기
- PR 을 스스로 머지하기
- Linear description 에 PRD 본문 넣기
- 이슈 본문에 설계 적기
- 애매한 라벨을 지어내기
- `## 안 하는 것` 을 이슈로 만들기
