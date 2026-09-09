# 병합 원칙

브랜치를 합치는 방식은 레포마다 다르지만 원칙은 하나입니다. **integration 브랜치의 기록이
"이슈 하나 = 커밋 하나"로 읽혀야 합니다.** 되돌릴 단위와 리뷰 단위와 기록 단위를 같게
두려는 것입니다.

## 계층

```
APP 브랜치  →  PRO 브랜치  →  integration 브랜치
```

`MOA_PROJECT_BRANCHES`가 `false`인 레포는 PRO 단계 없이 APP에서 integration으로 갑니다.
`MOA_BRANCH_HIERARCHY`가 `true`이고 부모 이슈가 있으면 APP 위에 부모 APP이 한 단계 더
붙습니다. 어느 조합인지는 `repo-context.sh`가 줍니다.

docs도 같은 계층입니다. spec 브랜치 → docs PRO 브랜치(`docs.projectBranch`) → `main`이고,
방식도 같습니다. spec → PRO는 `docs-commit.sh --land`가 PR 없이 squash 커밋 하나로 넣고,
PRO → `main`은 `--finish`가 PR을 열어 rebase로 합칩니다. `MOA_PROJECT_BRANCHES=false`면 spec
브랜치가 `--land`로 `main`에 squash입니다. 각 단계에서 docs가 코드보다 먼저 들어갑니다.

**docs PR은 PRD 묶음 검토와 프로젝트 마감(PRO → `main`) 두 곳입니다.** 그 밖의 docs 변경은
commit 동기화입니다. PRO 브랜치 안에서는 그 프로젝트가 인터페이스를 확인하고 실험합니다.
`main`은 검토가 끝난 것만 받습니다. 이슈마다 PR을 열면 구현이 그 병합을 기다리거나 병합 전에
시작해 두 벌이 됩니다.

docs 기록도 코드와 같이 **이슈 하나 = 커밋 하나**입니다. squash 커밋 제목은 `[APP-N] …` 또는
`[PRO-N] …`로 시작하고, `--land`가 이 형식을 확인합니다. PRD 묶음 PR도 `[PRO-N] …`로 squash
합니다. PRO → `main`만 rebase이고, 그 안의 `[APP-N]` 커밋이 그대로 남습니다.

## 방식

**방식은 어디로 합치느냐가 정합니다.** 무엇을 합치느냐가 아닙니다.

| 받는 브랜치 | 올라오는 것 | 방식 | 왜 |
|---|---|---|---|
| APP 브랜치 | 하위 APP | **squash** | 하위 이슈 하나가 커밋 하나로 남습니다 |
| PRO 브랜치 | APP | **squash** | 이슈 하나가 커밋 하나로 남습니다. 구현 중의 시행착오 커밋은 브랜치에만 두고 기록에는 결과만 남깁니다 |
| integration 브랜치 | PRO | **rebase** | 그 안의 APP별 squash 커밋을 그대로 살립니다. 여기서 또 squash하면 프로젝트 전체가 커밋 하나가 되어 이슈 단위 되돌리기가 불가능해집니다 |
| integration 브랜치 | **APP** | **squash** | PRO를 거치지 않은 APP 브랜치에는 plan 커밋과 구현 커밋이 그대로 있습니다. rebase하면 그게 전부 integration에 남아 `이슈 하나 = 커밋 하나`가 깨집니다 |

레포별 실제 값은 `MOA_ISSUE_MERGE`와 `MOA_PROJECT_MERGE`가 정합니다. 위 표는 그 값이 왜 그
값인지를 적은 것이고, 값 자체를 문서에서 읽지 않습니다.

**integration 브랜치에 squash하지 않습니다.** 이것이 가장 자주 틀리는 자리입니다. PR UI의
기본 버튼이 squash로 맞춰진 레포가 있어서, PRO 브랜치를 integration에 올리는 PR에서도 그
버튼을 그대로 누르기 쉽습니다.

**마지막 줄이 예외입니다.** `MOA_PROJECT_BRANCHES`가 `false`인 레포는 APP이 integration으로
바로 가는데, 이때는 받는 쪽이 integration이어도 **squash**입니다.

integration으로 rebase하는 규칙은 *올라오는 것이 이미 APP별로 squash된 PRO 브랜치일 때*
성립합니다. APP 브랜치가 직접 오면 그 안에 plan 커밋과 구현 커밋이 그대로 있어서, 살릴
squash 커밋이 아직 없습니다. `MOA_ISSUE_MERGE`가 이 레포들에도 `squash`인 이유입니다.

## 순서

병합 하나마다 셋을 이 순서로 합니다. 건너뛰지 않습니다.

1. **최신 base로 rebase합니다.** merge commit을 만들지 않습니다. 기록이 갈라지면 "이슈 하나
   = 커밋 하나"가 깨집니다.
2. **검증을 통과시킵니다.** APP이나 PRO로 합칠 때는 그 단계에 해당하는 검증, integration으로
   합칠 때는 `MOA_VERIFY` 전문입니다. rebase 뒤에 다시 돌립니다 — rebase 전 결과는 다른
   코드의 결과입니다.
3. **합칩니다.** squash 커밋에는 APP 번호를 남깁니다.

계약을 바꿨으면 **미러가 먼저입니다.** docs 미러를 올린 뒤에 구현을 병합합니다. 순서가
뒤집히면 그 사이에 소비자 레포가 낡은 계약으로 코드를 생성합니다.

## 합치는 방법

**PR은 integration 관문에서만 엽니다.** APP → PRO와 하위 APP → 부모 APP은 PR 없이 target
worktree에서 로컬로 합치고 push합니다. 각 PRO 브랜치 안에서는 그 프로젝트가 인터페이스를
확인하고 실험하며, 리뷰는 integration으로 들어갈 때 한 번입니다.

```bash
$HOME/.heymoa/moa/scripts/merge-worktree.sh <source-worktree> --title "[APP-N] <Linear 이슈 제목>"
```

이 스크립트가 계층을 판정하고 rebase, 검증, squash 또는 fast-forward를 순서대로 처리합니다.
APP 을 합칠 때 `--title` 이 squash 커밋 제목이고 필수입니다. 이슈 하나 = 커밋 하나이므로 그
제목이 기록에서 이슈를 대표해야 하고, 브랜치 slug 로는 무엇을 했는지 읽히지 않습니다.
`docs-commit.sh --land` 와 같은 규칙이며 번호가 source 브랜치와 다르면 거부합니다. PRO →
integration 은 fast-forward 라 제목을 받지 않습니다.
`exit 3`은 전제 위반, `exit 4`는 rebase 충돌입니다. 둘 다 손으로 풀고 다시 실행합니다.
**push는 하지 않으니** 이어서 직접 올립니다.

integration으로 들어갈 때는 `MOA_USES_PR`이 정합니다.

- `true`이면 PR로 합칩니다. 올라오는 것이 PRO면 rebase, PRO 없는 레포의 APP이면 squash
  버튼입니다.
- `false`이면 같은 스크립트로 fast-forward합니다.

이 스크립트는 `APP → PRO`, `APP → 부모 APP`, `PRO → integration`만 받습니다. PRO 단계가 없는
레포는 모두 `MOA_USES_PR=true`라서 PR로 합치므로 여기 오지 않습니다. `APP → integration`을
넣으면 `exit 3`으로 거부합니다.

**로컬 병합을 손으로 하지 않습니다.** Git hook은 fast-forward를 빠짐없이 막지 못하므로 병합
관문으로 쓰지 않습니다. 관문은 이 스크립트 하나입니다.

로컬로 합칠 때 integration 브랜치에서 마치는 단계는 `--ff-only`입니다. 여기서 merge commit이
생기면 앞의 rebase가 제대로 되지 않았다는 뜻입니다.

## 하지 않는 것

- rebase 없이 합치기, 또는 rebase 뒤 검증을 다시 돌리지 않기
- integration 브랜치에 squash하기
- 구현을 먼저 병합하고 계약 미러를 나중에 올리기
- 병합이 원격에 반영된 것을 확인하기 전에 브랜치나 worktree를 지우기
- `branch -D`나 `worktree remove --force`로 경고 넘기기. 그 경고는 병합했다고 믿은 것이
  틀렸다는 신호입니다
