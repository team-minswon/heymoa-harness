# 레포 레지스트리

`registry/repos.json`은 레포 설정의 정본입니다. 레지스트리 값을 skill이나 rule에
복사하지 않습니다.

설정은 `scripts/repo-context.sh`로 읽습니다. 직접 `jq`로 조회하면 레포 판정 절차가
호출 위치마다 달라질 수 있습니다.

```bash
$HOME/.heymoa/moa/scripts/repo-context.sh              # 전부
$HOME/.heymoa/moa/scripts/repo-context.sh MOA_VERIFY   # 하나만
```

## 레포 판정

Git remote URL을 먼저 확인합니다. worktree 디렉터리 이름은 브랜치 이름과 같을 수
있으므로 레포 판정에 사용하지 않습니다. remote가 없는 새 레포에만 폴더 이름을
사용합니다.

등록되지 않은 레포에서는 기본값을 사용하지 않고 `exit 3`으로 종료합니다. 오류 메시지에
추가해야 할 레지스트리 항목을 출력합니다.

## 레포별 설정

| 필드 | 무엇을 정하나 |
|---|---|
| `github` | `gh` 명령에 넘길 `<org>/<repo>` |
| `integrationBranch` | 부모가 없는 이슈 브랜치의 기준 브랜치 |
| `linearLabel` | 이슈 조회와 생성에 사용할 라벨. `null`이면 라벨을 지정하지 않음 |
| `projectBranches` | APP 브랜치와 integration branch 사이에 PRO 브랜치를 두는지 여부 |
| `branchHierarchy` | 하위 이슈 브랜치가 부모 이슈 브랜치를 기준으로 생성되는지 여부 |
| `usesPullRequests` | integration 브랜치로 들어갈 때 PR을 쓰는지. APP → PRO는 값과 무관하게 로컬 squash |
| `planPath` | plan 문서 저장 경로. `{n}`은 이슈 번호, `{slug}`는 브랜치 슬러그 |
| `verify` | 해당 레포의 완료 검증 명령 전문 |
| `pathAliases` | 계측에서 같은 레포로 처리할 이전 경로 목록 |
| `note` | 해당 레포에서 주의할 사항. skill이 사용자에게 그대로 전달 |
| `contractMirrors` | 그 레포 코드가 원본인 생성 계약의 docs 사본 경로. `docs-commit.sh`가 `writablePrefixes` 밖이어도 이 파일만 허용합니다 — 미러는 이슈와 같은 흐름에서 옮겨야 소비자 레포가 낡은 계약으로 코드를 만들지 않습니다. 합본(다른 레포 구간이 섞인 파일)은 넣지 않습니다 |

## 공통 설정

모든 레포가 공유하는 이름 형식과 병합 전략은 최상위 `convention`이 정합니다. 브랜치 패턴,
merge 방식, PR 제목·본문 형식은 값을 여기 옮기지 않고 `repo-context.sh`로 받습니다.

레지스트리가 형식으로 표현하지 못하는 것만 아래에 둡니다.

- `projectBranch`의 `{project}`는 docs의 `PRO-N-<이름>` 폴더 접미사를 그대로 씁니다.
  번역하거나 새 slug를 만들지 않습니다.
- APP 브랜치의 `{slug}`는 영어만 씁니다. 문서 본문은 한글입니다.
- 병합 방식과 순서는 [`merging.md`](merging.md)가 정합니다. `issueMerge`·`projectMerge`·
  `usesPullRequests`는 그 원칙을 레포별로 담는 필드입니다.
- PR 제목의 `{title}`은 Linear 이슈 제목을 그대로 씁니다. 문체는
  [`writing-a-pr.md`](writing-a-pr.md)가 정합니다.
- 커밋 제목의 이슈 키는 선택 사항입니다. 번호를 다는 자리는
  [`issue-workflow.md`](issue-workflow.md)가 정합니다.

## 무엇은 레지스트리, 어디는 기기별

레지스트리에 **경로를 넣지 않습니다.** 레포가 무엇인지(github·브랜치·검증·라벨)는 팀이
공유하지만, 로컬 어디에 클론돼 있는지는 사람마다 다릅니다. 한 파일에 섞으면 팀 공통 파일이
기기별 값을 갖게 되고, 남의 경로가 내 설정을 덮습니다.

| | 무엇 | 어디에 | 누가 바꾸나 |
|---|---|---|---|
| **무엇** | `github`·`integrationBranch`·`verify`·`linearLabel`·`convention` | `registry/repos.json` | 팀. PR로 검토 |
| **어디** | 로컬 경로 | `~/.heymoa/config`와 환경 변수 | 개인. `moa-setup` |

다른 레포의 위치가 필요하면 직접 찾지 말고 스크립트에 묻습니다.

```bash
$HOME/.heymoa/moa/scripts/repo-context.sh --root heymoa-web
```

해석 순서는 `MOA_REPO_ROOT_<대문자_이름>` → `MOA_WORKSPACE_ROOT/<이름>` → 현재 레포의 형제
디렉터리입니다. 찾은 경로는 origin remote로 확인한 뒤에만 돌려줍니다.

`exit 3`은 레지스트리에 없는 레포, `exit 4`는 로컬에 없는 레포입니다. **둘 다 경로를
추측하지 않습니다.** 엉뚱한 레포에 쓰는 것이 최악입니다.

명시한 `MOA_REPO_ROOT_*`나 `MOA_DOCS_ROOT`가 그 레포가 아니면 자동 탐색으로 넘어가지 않고
멈춥니다. 넘어가면 오버라이드를 무시하고 진짜 저장소에 쓰게 됩니다.

## 새 레포 추가

`repos`에 항목을 추가하고 위 필드를 채웁니다. 확인할 수 없는 선택 필드는 `null`로
둡니다. 임의의 값을 기본값으로 넣지 않습니다.

수정한 뒤 `scripts/selfcheck.sh`를 실행하여 모든 레포가 올바르게 판정되는지 확인합니다.

## docs 설정은 코드 레포 설정과 별도입니다

`repos.docs`와 최상위 `docs`는 서로 다른 설정을 관리합니다.

- `repos.docs` — docs 레포에서 작업할 때 적용할 규칙
- 최상위 `docs` — 다른 레포에서 docs를 읽고 쓸 때 사용할 경로, ref, 쓰기 범위

`docs.writablePrefixes`는 이 하네스가 수정할 수 있는 docs 경로를 정합니다. 현재는
`projects/`만 허용합니다. 범위를 넓히려면 먼저 변경 이유와 정본 소유권을 확인합니다.
유일한 예외가 부르는 레포의 `contractMirrors`입니다 — 정본이 그 레포 코드이고 docs 쪽은
생성물이라 소유권이 분명합니다.
