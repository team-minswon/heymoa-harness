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
| `integrationBranch` | 부모가 없는 이슈 브랜치의 기준 브랜치 |
| `linearLabel` | 이슈 조회와 생성에 사용할 라벨. `null`이면 라벨을 지정하지 않음 |
| `projectBranches` | APP 브랜치와 integration branch 사이에 PRO 브랜치를 두는지 여부 |
| `branchHierarchy` | 하위 이슈 브랜치가 부모 이슈 브랜치를 기준으로 생성되는지 여부 |
| `usesPullRequests` | `false`이면 PR 없이 `verify`로 완료를 검증함 |
| `planPath` | plan 문서 저장 경로. `{n}`은 이슈 번호, `{slug}`는 브랜치 슬러그 |
| `verify` | 해당 레포의 완료 검증 명령 전문 |
| `pathAliases` | 계측에서 같은 레포로 처리할 이전 경로 목록 |
| `note` | 해당 레포에서 주의할 사항. skill이 사용자에게 그대로 전달 |

## 공통 설정

모든 레포가 공유하는 규칙은 최상위 `convention`에서 관리합니다.

- 프로젝트 브랜치 `pro-{n}/{project}` — `project`는 docs의 `PRO-N-<이름>` 폴더 접미사를 그대로 사용
- APP 브랜치 `{type}/app-{n}/{slug}` — APP slug는 영어만 사용
- APP 브랜치는 최신 base로 rebase하고 검증한 뒤, 부모 APP 또는 PRO 브랜치에 APP 하나당
  commit 하나가 남도록 `squash` merge
- PRO 브랜치는 최신 `integrationBranch`로 rebase하고 전체 검증한 뒤 `rebase` merge. 로컬
  병합은 integration branch에서 `--ff-only`로 마칩니다. PRO 전체를 squash하지 않아 APP별
  commit 기록을 유지합니다.
- 로컬 worktree 병합은 target worktree에서
  `$HOME/.heymoa/moa/scripts/merge-worktree.sh <source-worktree>`로 실행합니다. Git hook은
  fast-forward를 빠짐없이 막지 못하므로 병합 관문으로 사용하지 않습니다.
- PR 제목 `[APP-{n}] {title}` — 제목은 명사형으로 작성
- PR 본문 `Closes APP-{n}`
- 커밋 제목의 이슈 키 — 선택 사항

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
