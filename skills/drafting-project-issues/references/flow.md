# 프로젝트 이슈 초안 작성 흐름

## 저장·양식·동기화

- **저장**: `projects/PRO-N-<이름>/docs/issues/PRO-N-Ixx-<slug>.md`와
  `docs/issue-map.md`입니다.
- **양식**: 같은 폴더의 `issue.md`와 `issue-map.md`를 사용합니다.
- **동기화**: PRD부터 이어 온 docs 브랜치에서 초안을 쓰고 전체 문서를 한 PR로 엽니다.
  main 병합 뒤 `opening-a-project`가 초안 ID로 중복을 확인해 Linear에 발행하고
  `issue-map.md`의 `미발행`만 APP 번호로 바꿉니다.

## 1. 세션과 근거를 확인합니다

`transitioning-workflow-state` 스킬로 `drafting-project-issues`, `PRO-31`을 전환합니다.

인계에 기록된 checkpoint 브랜치에서 PRD, `docs/README.md`, 실제로 만든 프로젝트 문서를
읽습니다. 브랜치 이름은 추측하지 않습니다.

```bash
ref=docs/pro-31/<영문-slug>
project_dir="$($HOME/.heymoa/moa/scripts/docs-read.sh --ref "$ref" --project PRO-31)"
$HOME/.heymoa/moa/scripts/docs-read.sh --ref "$ref" --prd PRO-31
$HOME/.heymoa/moa/scripts/docs-read.sh --ref "$ref" --cat "$project_dir/docs/README.md"
$HOME/.heymoa/moa/scripts/docs-read.sh --ref "$ref" --ls "$project_dir/docs/"
```

목록에 나온 프로젝트 문서는 같은 `--ref "$ref" --cat <경로>`로 각각 읽습니다. 열린 질문 중
구현 범위를 바꾸는 것이 남아 있으면 초안을 쓰지 않고 결정부터 요청합니다.

## 2. 초안을 나눕니다

사용자 결과에서 시작해 레포·리뷰·되돌림 경계로 자릅니다. 조사만을 위한 이슈는 조사 결과가
다른 구현 범위를 실제로 가를 때만 만듭니다.

초안 ID는 `PRO-31-I01`부터 빈 번호 없이 늘립니다. 기존 초안이 있으면 ID를 재사용하지 않고
그 파일을 고칩니다.

## 3. 같은 docs 브랜치에 씁니다

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --prepare \
  --branch docs/pro-31/<영문-slug>
```

모든 초안 파일을 먼저 만든 뒤 `issue-map.md`에 순서를 겁니다. Mermaid와 표의 선행 관계가
같은지 확인하고 사이클이 있으면 분할을 다시 검토합니다. `docs/README.md`에도 이슈 지도를
추가합니다.

## 4. 전체 문서를 PR로 엽니다

PR에는 PRD, 프로젝트 보조 문서, 이슈 초안, 의존 관계가 함께 들어가야 합니다.

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --finish \
  --branch docs/pro-31/<영문-slug> \
  --title "[PRO-31] <프로젝트 이름> 기획과 이슈 초안" \
  --body-file <PR 본문 파일>
```

PR 본문 양식은 `$HOME/.heymoa/moa/rules/writing-a-pr.md`가 정합니다. 여기에 더해 다음을 적습니다.

- 사용자에게 달라지는 결과
- 검토할 문서와 변경된 계약·데이터·운영 경계
- 이슈 초안 수와 선행 관계
- 아직 닫히지 않은 결정
- **Linear에는 아직 발행하지 않았음**

PR을 자동으로 병합하지 않습니다. 사람이 `origin/main`에 **squash**로 병합하면 문서 검토가
끝난 것으로 보며, 별도 GitHub reviewer나 `APPROVED` 리뷰를 요구하지 않습니다. 병합 커밋
제목은 PR 제목 그대로 `[PRO-31] …`입니다.

## 5. 병합 대기를 안내합니다

docs PR이 `origin/main`에 병합된 뒤 실행할 `/moa:project PRO-31`을 안내합니다. 현재
세션에서는 Linear를 열거나 다음 스킬을 실행하지 않습니다.
