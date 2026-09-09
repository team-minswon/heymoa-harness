# 이슈 브리핑 흐름

**읽기만 합니다.** 이슈 상태를 바꾸지도, 브랜치를 파지도, 문서를 쓰지도 않습니다.
이 스킬의 산출물은 **브리핑 하나**입니다.

이슈 번호를 확인한 뒤 세션을 기록합니다.

`transitioning-workflow-state` 스킬로 `picking-up-an-issue`, `APP-123`을 전환합니다.

## 저장·양식·동기화

- **저장**: 브리핑은 저장하지 않고 대화로만 전달합니다. 이슈 정본은 Linear, PRD와 spec
  정본은 docs, plan 정본은 현재 코드 레포입니다.
- **양식**: 아래 `브리핑` 형식을 씁니다. 원문을 합쳐 새 문서를 만들지 않습니다.
- **동기화**: 실행할 때마다 Linear의 본문·댓글·관계, docs의 원격 ref, 레지스트리가
  정한 plan 경로를 각각 다시 읽어 현재 상태를 조합합니다. 어느 한쪽 값을 다른 정본에
  쓰지 않습니다.

## 현재 레포를 확인합니다

```bash
$HOME/.heymoa/moa/scripts/repo-context.sh
```

`MOA_REPO`·`MOA_LINEAR_LABEL`·`MOA_ISSUE_HINT`·`MOA_NOTE` 를 씁니다.
`exit 3` 이면 레지스트리에 없는 레포입니다 — 거기서 멈추고 사람에게 알립니다.

## 이슈 번호가 없을 때

세 단계로 찾습니다. 지어내지 않습니다.

1. `MOA_ISSUE_HINT` — 브랜치명에서 뽑힌 것. 있으면 그걸로 갑니다
2. Linear에서 후보를 조회합니다 — `team=<MOA_LINEAR_TEAM>`, `label=<MOA_LINEAR_LABEL>`,
   `assignee=me`, 상태 `Todo`·`In Progress`. 번호를 매겨 보여주고 고르게 합니다.
   라벨이 빈 레포는 라벨 없이 팀만으로 찾습니다
3. 그래도 없으면 **묻습니다**

`APP-123`·`app-123`·`123`·Linear URL 을 전부 `APP-123` 으로 읽습니다.
그 형식이 아니면 **즉시 멈춥니다** — 엉뚱한 이슈를 만지는 것이 최악입니다.

## 모으는 것

| 어디서 | 무엇 |
|---|---|
| Linear | 이슈 본문 · 상태 · assignee · 프로젝트 · 라벨 |
| Linear | **부모 · 자식 · blocks/blockedBy** (`includeRelations`) |
| Linear | **댓글 전부.** 본문만 보면 놓칩니다 |
| docs | 그 프로젝트의 `prd.md` |
| docs | 이 이슈의 `spec.md` (있으면) |
| 현재 레포 | `docs/issues/APP-nnn-*/plan.md` (있으면) |

docs 는 `docs-read.sh` 로만 읽습니다 (`$HOME/.heymoa/moa/rules/reading-docs.md`).

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --spec APP-123     # 없으면 exit 5
$HOME/.heymoa/moa/scripts/docs-read.sh --ref <docs PRO 브랜치> --spec APP-123   # 프로젝트 진행 중이면 여기
$HOME/.heymoa/moa/scripts/docs-read.sh --prd PRO-15
```

**댓글을 반드시 읽습니다.** 착수 댓글에 이미 진단이 적혀 있는 경우가 있고, 그걸
안 읽어서 같은 조사를 다시 한 적이 있습니다.

## 브리핑

읽은 것을 그대로 붙여 넣지 않습니다. **지금 무엇을 알아야 하는지**로 줄입니다.

```markdown
**APP-123** <제목> · <상태> · <프로젝트>

무엇을 하려는 이슈인가 — 2~3줄

**계보**
- 부모 APP-100 <상태> / 자식 APP-124·125
- APP-124 가 막고 있음 (Backlog)

**지금까지 남은 것**
- 댓글에서 알아야 할 것만. 없으면 "댓글 없음"

**문서**
- PRD: 있음 (docs origin/main @ 3627661)
- spec: 없음
- plan: 없음

**이 레포에서 조심할 것**
- <MOA_NOTE>

**다음** — spec 결정이 필요합니다. `/moa:decide spec APP-123` 입니다.
```

## 다음을 정하는 판정

| 상태 | 다음 |
|---|---|
| 자식이 있거나 한 이슈가 두 레포에 걸침 | `/moa:split APP-nnn` |
| spec 이 없음 | `/moa:decide spec APP-nnn` |
| spec 은 있고 plan 이 없음 | `/moa:plan APP-nnn` |
| 셋 다 있음, 구현 전 | 구현입니다. **이 하네스의 범위 밖**이라 상태만 보고하고 멈춥니다 |
| 구현이 끝나고 검증을 통과함 | `/moa:finalize APP-nnn` |
| 상태가 `Backlog` | 블로커를 짚어주고 멈춥니다. 착수는 `Todo` 부터입니다 |

**제안만 하고 멈춥니다.** 다음 스킬을 이어서 부르지 않습니다 — 단계마다 사람의 판단이
필요합니다. 단계를 자동으로 연속 실행하면 사용자가 중간 결과를 검토할 수 없습니다.

판정한 다음 명령을 안내합니다. 분할이 필요하면 `/moa:split APP-123`, spec이 없으면
`/moa:decide spec APP-123`, spec은 있고 plan이 없으면 `/moa:plan APP-123`입니다.
구현 단계면 구현 레포 하네스로 넘어가야 한다고 알리고, 구현이 끝난 이슈면
`/moa:finalize APP-123`을 안내합니다.

## 하지 않는 것

- 이슈 상태를 바꾸기 (브랜치를 파는 쪽이 합니다)
- 브랜치·워크트리 만들기
- 문서 쓰기
- 이슈 본문이나 댓글을 그대로 옮겨 붙이기
