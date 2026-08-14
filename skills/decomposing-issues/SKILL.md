---
name: decomposing-issues
description: Use when a HeyMoa Linear issue (APP-nnn) is too large for one PR, spans more than one repo, or mixes unrelated work — creates sub-issues under the parent with the right repo label, wires blocks/blockedBy ordering, and decides each child's branch base. Also use when asked to split, break down, or 쪼개다 an issue.
---

# 이슈를 쪼개는 법

**먼저 안 쪼개는 쪽을 봅니다.** 할 일을 두 절로 가르는 것이 이슈를 둘로 가르는 것보다
거의 항상 낫습니다. 이슈가 늘면 읽는 사람이 전체를 못 봅니다.

## 쪼개는 근거가 안 되는 것

| 이유 | 왜 근거가 아닌가 |
|---|---|
| 할 일이 많다 | 체크박스를 늘리면 됩니다 |
| 단계가 여럿이다 | 절을 나누면 됩니다 |
| 본문이 길다 | 근거를 spec 으로 보내면 됩니다 |
| 나중에 따로 볼 것 같다 | 그때 쪼갭니다 |

## 쪼개는 기준

**티켓 하나 = PR 하나 = 리뷰 하나 = 되돌림 하나.**

리뷰어가 하나를 반려하면서 이웃은 승인할 수 있는 경계에서만 자릅니다. 근거 없이
잘게 쪼개면 리뷰가 조각나고, 독립 서브시스템을 한 티켓에 묶으면 반려가 전부를
되돌립니다.

**강제 조건 하나** — 이슈가 **두 레포 이상에 걸치면 반드시 레포별로 쪼갭니다.**
Linear 라벨이 레포와 1:1이라 안 쪼개면 라벨이 거짓말이 되고, plan 이 갈 자리도
두 곳이 됩니다.

## 만들기 전에 중복부터 봅니다

```
list_issues  team=App  label=<MOA_LINEAR_LABEL>  query="<주제어>"
list_comments  issueId=<후보>
```

**댓글까지 읽습니다.** 본문만 보면 안 겹쳐 보이는데 착수 댓글에 이미 같은 진단이
적혀 있는 경우가 있습니다. 하루에 여섯 개를 만들어 넷이 중복이었던 적이 있고,
원인이 정확히 그것이었습니다.

겹치면 새로 만들지 말고 **그 이슈의 본문을 고칩니다.**

## 만듭니다

`save_issue` 한 번에 처리합니다.

```
save_issue(
  team     = <MOA_LINEAR_TEAM>
  title    = <명사형>
  description = <rules/writing-issues.md 의 네 덩어리>
  parentId = APP-123
  labels   = [<그 자식이 사는 레포의 linearLabel>]   # null 이면 이 인자를 생략
  project  = <부모와 같은 프로젝트>
  assignee = me
  state    = Todo   또는   Backlog
)
```

- **`labels` 는 전체 교체입니다.** 기존 라벨을 지우지 않으려면 읽어서 합쳐 넘깁니다
- **부모가 이미 Done 이어도 `parent` 를 겁니다.** 계보가 남아야 이 이슈가 왜 생겼는지를
  다음 사람이 찾습니다. `related` 는 계보가 아닌 참조에만 씁니다
- 자식마다 라벨이 다를 수 있습니다 — 레포별로 쪼갠 경우가 그렇습니다

## 순서를 겁니다

순서 의존은 Linear relation `blocks`/`blockedBy` 입니다. **댓글로만 남기면 아무도
못 읽습니다.**

```
save_issue(id="APP-125", blockedBy=["APP-124"])
```

- 선행은 `Todo`, 후행은 `Backlog`. 블로커가 풀리면 `Backlog → Todo` 로 올립니다
- 다 걸고 나서 `get_issue(includeRelations=true)` 로 **되읽어 사이클을 확인합니다.**
  사이클은 쪼갠 선이 틀렸다는 신호이므로, 발견하면 쪼개기를 다시 합니다
- `blocks` 는 실행 순서에만 씁니다. "관련 있다" 정도면 `related` 입니다.
  남발하면 전부 Backlog 가 되어 아무것도 착수 못 합니다

## 브랜치 계층

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh MOA_BRANCH_HIERARCHY
```

| | 자식의 base |
|---|---|
| `true` | 부모 이슈 브랜치 |
| `false` | `MOA_INTEGRATION_BRANCH` |

**브랜치를 실제로 파지 않습니다** — 구현 단계의 일입니다. 정해진 base 를 각 자식의
plan `- 브랜치:` 줄에 적습니다. 부모 브랜치가 아직 없으면 "부모 브랜치를 먼저 판다"를
부모 이슈의 `## 조심할 것` 에 남깁니다.

## 마지막 두 가지

1. **부모 본문의 `## 할 일` 체크박스를 자식 링크로 바꿉니다.** 안 하면 같은 일이
   두 군데 적혀 갈라집니다
2. **부모에 댓글 하나**만 답니다 — 왜 이렇게 쪼갰나, 자식 목록, 순서. 순서가
   자명하지 않으면 mermaid 한 장. 자식마다 "만들었습니다" 댓글은 소음입니다

```mermaid
flowchart LR
    A[APP-124 스키마] --> B[APP-125 핸들러]
    A --> C[APP-126 마이그레이션]
```

## 끝나면

만든 이슈 목록과 순서를 보여주고, 첫 자식으로 `/moa:spec APP-124` 를 제안하고 **멈춥니다.**

## 하지 않는 것

- 근거 없이 잘게 쪼개기
- blocking 을 relation 이 아니라 댓글로만 남기기
- 독립 서브시스템을 한 티켓에 묶기
- 라벨이 `null` 인 레포에 아무 라벨이나 붙이기
- 자식 이슈에 설계를 적기 (그건 spec 의 몫입니다)
