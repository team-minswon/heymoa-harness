# 이슈 마감 흐름

`transitioning-workflow-state` 스킬로 `finalizing-an-issue`, `APP-123`을 전환합니다.

```mermaid
flowchart TD
    CHECK["1. 전제 확인"] --> DOCS["2. docs 반영"]
    DOCS --> READY["3. 구현을 병합 직전까지"]
    READY --> DOCSMERGE["4. docs 병합"]
    DOCSMERGE --> MERGE["5. 구현 병합"]
    MERGE --> PROJECT["6. 마지막 이슈면 프로젝트 마감"]
    PROJECT --> CLOSE["7. 이슈 닫기와 정리"]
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

- **base가 PRO나 부모 APP** — PR이 없습니다. target worktree가 깨끗하고 최신인지 봅니다.
  여기가 막히는 원인은 target 상태입니다.
- **base가 integration이고 `MOA_USES_PR=true`** (PRO 없는 레포) — PR이 없으면 엽니다. 있으면
  `baseRefName`을 확인합니다. `gh pr view --json mergeable,mergeStateStatus,reviewDecision,statusCheckRollup`
  으로 승인·체크·브랜치 보호를 봅니다. PR 번호를 받아 둡니다.

막혀 있으면 무엇이 막는지 보고하고 멈춥니다.

## 4. docs를 base에 병합합니다

base는 코드와 같은 계층입니다. `MOA_PROJECT_BRANCHES=true`면 docs PRO 브랜치
(`docs.projectBranch`에 PRO 번호), `false`면 `main`입니다. base는 2의 `--prepare`에만
`--base`로 주고, 뒤 호출은 브랜치가 기억합니다. `main`이면 `--base`를 생략합니다.

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --ref <docs PRO 브랜치> --spec APP-123
```

| spec이 base에 | 2에서 고친 것 | 어떻게 |
|---|---|---|
| 없음 | — | `--land` |
| 있음 | 없음 | 5로 갑니다 |
| 있음 | 있음 | **새 브랜치로** 같은 절차 |

`--land`는 PR 없이 squash 커밋 하나로 base에 넣고 push까지 합니다. 제목은 `[APP-123] <이슈
제목>`입니다. 무엇이 들어갈지 보여주고 확인을 받습니다. 사용자가 미루면 여기서 멈춥니다.

## 5. 구현을 병합합니다

무엇을 어디로 합칠지 보여주고 확인을 받습니다. 방식은 **base와 올라오는 브랜치**가 정합니다.

| base | 올라오는 것 | 방식 |
|---|---|---|
| APP · PRO | APP | `MOA_ISSUE_MERGE` |
| integration | PRO | `MOA_PROJECT_MERGE` |
| integration | APP (`MOA_PROJECT_BRANCHES=false`) | `MOA_ISSUE_MERGE` |

원칙 전문은 `$HOME/.heymoa/moa/rules/merging.md`에 있습니다.

base가 PRO나 부모 APP이면 target worktree에서 `merge-worktree.sh <구현 worktree> --title "[APP-123] <이슈 제목>"`로
합칩니다. 제목은 `--land`에 준 것과 같은 Linear 이슈 제목이고 squash 커밋 제목이 됩니다.
PR을 열지 않습니다. **이 스크립트는 push하지 않습니다.** 이어서 직접 올리고, 원격 반영을
확인한 뒤 넘어갑니다. base가 integration이면 `MOA_USES_PR`에 따라 PR 병합 또는 같은
스크립트입니다.

## 6. 마지막 이슈면 프로젝트를 마감합니다

프로젝트에 PRO 브랜치를 쓰는 레포(`MOA_PROJECT_BRANCHES=true`)가 하나라도 있으면 있는
단계입니다. 이 이슈의 레포가 아니어도 판정합니다. 재개할 때도 건너뛰지 않습니다. Linear에서 이
프로젝트의 다른 이슈가 모두 `Done`이면 이 이슈가 마지막입니다. 아니면 7로 갑니다.

마지막이면 docs PRO 브랜치를 PR로 `main`에 올리고, 그 **뒤에** 코드 PRO 브랜치를
integration으로 올립니다. 프로젝트가 여러 레포에 걸쳐 있으면 docs PR 하나 뒤에 레포마다 PRO
→ integration을 차례로 합니다. 다른 레포의 PRO가 남아 있으면 그것까지 끝나야 마감입니다.

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --prepare --branch <docs PRO 브랜치>
$HOME/.heymoa/moa/scripts/docs-commit.sh --finish --branch <docs PRO 브랜치> \
  --title "[PRO-15] <프로젝트 이름> spec"
```

코드 PRO → integration은 `MOA_USES_PR=true`면 PR(제목 `[PRO-15] <프로젝트 이름>`), `false`면
integration worktree에서 `merge-worktree.sh <PRO worktree>`와 push입니다. docs PR과 코드 모두
**rebase**로 합칩니다. squash하면 APP별 커밋이 하나로 뭉쳐 이슈 단위로 되돌릴 수 없습니다.
원칙은 `$HOME/.heymoa/moa/rules/merging.md`에 있습니다.

## 7. 이슈를 닫고 정리합니다

4와 5가 둘 다 원격에서 확인된 뒤입니다. 이슈를 `Done`으로 옮깁니다. PRO 없는 레포에서
`Closes`가 이미 옮겼으면 상태만 확인합니다.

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

- spec: <달라진 내용 또는 "변경 없음"> · `<base>`에 <SHA> 반영 완료
- 계약 미러: <SHA 또는 "해당 없음">
- 구현: <PR 링크 또는 squash commit> → `<base>`
- 검증: `<MOA_VERIFY>` 통과
- Linear: Done · 완료 댓글 작성

**남은 것**
- <후속 이슈 또는 "없습니다">
```
