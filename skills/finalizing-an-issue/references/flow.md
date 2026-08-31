# 이슈 마감 흐름

`transitioning-workflow-state` 스킬로 `finalizing-an-issue`, `APP-123`을 전환합니다.

```mermaid
flowchart TD
    CHECK["1. 전제 확인"] --> DOCS["2. docs 반영"]
    DOCS --> READY["3. 구현을 병합 직전까지"]
    READY --> DOCSMERGE["4. docs 병합"]
    DOCSMERGE --> MERGE["5. 구현 병합"]
    MERGE --> CLOSE["6. 이슈 닫기와 정리"]
```

**순서가 이 문서의 핵심입니다.** docs가 구현보다 먼저 들어가고, 구현이 들어갈 수 있는지를
그보다 먼저 확인합니다. 왜 그 순서인지는 `references/rules.md`에 있습니다.

## 1. 전제를 확인합니다

```bash
$HOME/.heymoa/moa/scripts/repo-context.sh
$HOME/.heymoa/moa/scripts/docs-read.sh --ref <spec 브랜치> --spec APP-123
$HOME/.heymoa/moa/scripts/repo-context.sh MOA_VERIFY   # 받은 명령 전문을 지금 돌립니다
```

재개하는 경우 구현과 spec이 이미 들어갔는지 먼저 봅니다. 끝난 단계는 건너뛰되 **docs 반영은
건너뛰지 않습니다.**

## 2. 구현에서 확정된 것을 docs에 반영합니다

무엇이 spec과 달라졌는지 이슈 댓글 ③, plan의 검토 표, 실제 코드에서 정리합니다.

| 무엇 | 어디에 |
|---|---|
| spec과 다르게 구현한 설계 | 그 spec의 해당 절 |
| spec에 없던 제약·실패 모드 | `## 실패와 되돌리기` |
| 실제로 잰 값 | 값을 옮기지 않고 코드 심볼을 가리킵니다 |
| 구현하며 만든 이해 자료 | `<spec 폴더>/docs/` |
| 답이 난 열린 질문 | 결정과 근거로. 안 난 것은 후속 이슈로 |

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --prepare --branch <spec 브랜치>
```

**Write 도구로** `$MOA_DOCS_WT` 아래에 씁니다. 셸 heredoc으로 넘기지 않습니다.

### 계약 미러

계약을 바꿨으면 같이 옮깁니다. 원본과 미러는 docs의 `contracts/README.md`가 정합니다.
경로를 외우지 않고 매번 확인합니다. 우리 레포가 원본인 것만, 생성물은 생성 명령의 결과로.

사슬이 docs에서 끝나지 않을 수 있습니다. 다른 레포 경로는 추측하지 말고 물어봅니다.

```bash
$HOME/.heymoa/moa/scripts/repo-context.sh --root heymoa-web
```

## 3. 구현을 병합 직전까지 만듭니다

**여기서 병합하지 않습니다.** 최신 base로 rebase하고 `MOA_VERIFY`를 **다시** 돌린 뒤
push합니다. 1의 결과는 다른 base 위에서 난 것입니다.

그다음 실제로 병합될 수 있는지 봅니다.

- **PR을 쓰는 레포** — PR이 없으면 엽니다. 있으면 `baseRefName`이 아래 표의 base인지
  확인합니다. `gh pr view --json mergeable,mergeStateStatus,reviewDecision,statusCheckRollup`
  으로 승인·체크·브랜치 보호를 봅니다. PR 번호를 받아 둡니다.
- **PR을 안 쓰는 레포** — target worktree가 깨끗하고 최신인지 봅니다. 여기가 막히는 원인은
  PR이 아니라 target 상태입니다.

막혀 있으면 무엇이 막는지 보고하고 멈춥니다.

## 4. docs를 main에 병합합니다

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --spec APP-123
```

| spec이 main에 | 2에서 고친 것 | 어떻게 |
|---|---|---|
| 없음 | — | 열린 PR이 있으면 `--checkpoint`로 얹고, 없으면 `--finish` |
| 있음 | 없음 | 5로 갑니다 |
| 있음 | 있음 | **새 브랜치로** 후속 PR |

본문 양식은 `$HOME/.heymoa/moa/rules/writing-a-pr.md`가 정합니다. `Closes APP-123`은 쓰지
않습니다 — 이슈를 닫는 것은 구현 PR입니다.

PR과 변경 요약을 보여주고 병합 승인을 받습니다. 사용자가 미루면 여기서 멈춥니다.

## 5. 구현을 병합합니다

무엇을 어디로 합칠지 보여주고 확인을 받습니다. 방식은 **base와 올라오는 브랜치**가 정합니다.

| base | 올라오는 것 | 방식 |
|---|---|---|
| APP · PRO | APP | `MOA_ISSUE_MERGE` |
| integration | PRO | `MOA_PROJECT_MERGE` |
| integration | APP (`MOA_PROJECT_BRANCHES=false`) | `MOA_ISSUE_MERGE` |

원칙 전문은 `$HOME/.heymoa/moa/rules/merging.md`에 있습니다.

PR을 안 쓰는 레포는 target worktree에서 `merge-worktree.sh <구현 worktree>`로 합칩니다.
**이 스크립트는 push하지 않습니다.** 이어서 직접 올리고, 원격 반영을 확인한 뒤 넘어갑니다.

## 6. 이슈를 닫고 정리합니다

4와 5가 둘 다 원격에서 확인된 뒤입니다. `Closes`가 이미 옮겼으면 상태만 확인합니다.

**⑤ 완료** 댓글 하나를 답니다. 형식은
`$HOME/.heymoa/moa/skills/picking-up-an-issue/references/tracking.md`가 정합니다.

```bash
git -C <레포 루트> worktree remove <구현 worktree>
git -C <레포 루트> fetch origin --prune
git -C <base 를 가진 트리> pull --ff-only
git -C <레포 루트> branch -D <APP 브랜치>
```

`branch -d`는 squash 병합에서 항상 거부합니다. 미병합 신호가 아닙니다. base가 다른
워크트리에 있으면 그 트리에서 당깁니다 — Git이 이중 체크아웃을 막습니다.

## 마치며 보고합니다

```markdown
**APP-123 마감**

- spec: <달라진 내용 또는 "변경 없음"> · docs PR <링크> 병합 완료
- 계약 미러: <SHA 또는 "해당 없음">
- 구현: <PR 링크 또는 squash commit> → `<base>`
- 검증: `<MOA_VERIFY>` 통과
- Linear: Done · 완료 댓글 작성

**남은 것**
- <후속 이슈 또는 "없습니다">
```
