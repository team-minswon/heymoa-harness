# Linear 프로젝트 발행 흐름

## 저장·양식·동기화

- **입력 정본**: docs `origin/main`의 PRD, 프로젝트 문서, `docs/issue-map.md`, 이슈 초안입니다.
- **발행 정본**: 상태·담당·일정은 Linear에서 관리합니다.
- **연결**: Linear 본문에 `Source: PRO-N-Ixx`와 docs 경로·SHA를 남기고,
  `issue-map.md`에는 발급된 APP 번호만 되씁니다.

## 1. 세션과 main 병합을 확인합니다

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --project PRO-31
$HOME/.heymoa/moa/scripts/docs-read.sh --sha
```

문서를 읽기 전에 `transitioning-workflow-state` 스킬로 `opening-a-project`, `PRO-31`을
전환합니다.

프로젝트 경로 아래에 `prd.md`, `docs/README.md`, `docs/issue-map.md`, `docs/issues/`가 모두
있는지 `docs-read.sh --ls`로 확인합니다. 하나라도 없으면 PR이 아직 병합되지 않았거나 검토
묶음이 불완전한 것이므로 멈춥니다. 열린 PR은 `gh pr list`로 보여줍니다.

docs `origin/main`에 프로젝트 묶음이 있으면 문서 검토가 끝난 것으로 봅니다. 병합된 PR의
reviewer, 리뷰 상태, `## 필수 검토자` 표는 다시 확인하지 않습니다.

Linear MCP가 인증되어 있고 프로젝트·이슈 조회와 저장 도구를 제공하는지 확인합니다. 없거나
인증되지 않았으면 외부 쓰기를 시작하지 않고 `/mcp`에서 Linear 인증이 필요하다고 알립니다.

읽은 SHA를 이후 모든 Linear 이슈의 Source 표식에 사용합니다.

## 2. 초안과 중복을 읽습니다

`issue-map.md`와 모든 `PRO-N-Ixx-*.md`를 읽습니다. 초안 ID, 제목, 대상 레포, 선행 초안,
완료 기준이 서로 맞는지 확인합니다.

Linear에서는 같은 PRO 프로젝트와 각 `Source: PRO-N-Ixx` 표식을 검색합니다. 이미 있으면 새로
만들지 않고 그 ID를 재사용합니다. 제목만 같은 항목은 본문과 완료 기준까지 비교합니다.

## 3. 발행 미리보기를 보여주고 승인받습니다

아래를 표와 Mermaid로 보여줍니다.

- 만들거나 재사용할 Linear 프로젝트
- 초안 ID → 제목 → 대상 레포 → 예정 상태
- `blocks`/`blockedBy` 관계
- 읽은 docs SHA

표 뒤에 Linear에 저장할 **프로젝트 본문 전체**와 **각 이슈 본문 전체**를
접어서 보여줍니다. 제목·라벨·관계만 보여 준 것은 발행 승인으로 간주하지
않습니다.
템플릿 문장을 복사하지 않고, 해당 PRD와 이슈 초안의 판단 근거·경계·완료 조건으로 작성한 본문을 보여줍니다.

**“이 내용으로 Linear에 발행해도 된다”는 사용자의 답을 받은 뒤에만 저장합니다.** main 병합은
검토 완료의 근거지만 외부 쓰기 승인을 대신하지 않습니다.

## 4. 프로젝트와 이슈를 모두 만듭니다

프로젝트 필드는 `project.md`를 따릅니다. 이슈 본문은 `writing-an-issue`의 규칙과 양식을
읽어 초안에서 변환합니다.

먼저 모든 이슈를 관계 없이 만들거나 기존 이슈를 재사용해 `PRO-N-Ixx → APP-N` 지도를
완성합니다. 본문 끝에는 다음 표식을 둡니다.

```text
Source: PRO-31-I01 · docs projects/PRO-31-<이름>/docs/issues/PRO-31-I01-<slug>.md @ <SHA>
```

부분 실패 뒤 다시 실행할 때도 이 표식으로 기존 APP 번호를 찾습니다.

모든 APP 번호가 준비되면 `project.md`의 `## 구현 순서`를 실제 APP 링크·제품
결과·선행 관계로 채워 프로젝트 본문을 갱신합니다. 프로젝트 본문에 이슈 상태나
진행률은 복사하지 않습니다.

## 5. 관계를 저장하고 되읽습니다

모든 APP 번호가 준비된 뒤 `issue-map.md`의 선행 초안을 APP 번호로 바꿔
`blocks`/`blockedBy`를 저장합니다. 프로젝트와 모든 이슈를 다시 읽어 다음을 확인합니다.

- 프로젝트에 문제·사용자 결과·범위·주요 결정·완료 기준·APP 구현 순서가 있음
- 이슈에 배경·구현 범위·제외 범위·완료 기준·선행 관계·Source가 있음
- 관계의 APP 번호와 `blocks`/`blockedBy`가 일치하고 사이클이 없음
- 프로젝트·라벨·상태·담당·Source 표식이 맞음

선행이 없는 이슈는 `Todo`, 선행이 남은 이슈는 `Backlog`입니다.

## 6. APP 번호 대응표를 PR로 엽니다

`issue-map.md`의 `미발행`만 APP 번호 링크로 바꿉니다. 검토된 초안 본문은 고치지 않습니다.

```bash
$HOME/.heymoa/moa/scripts/docs-commit.sh --prepare \
  --branch docs/pro-31/linear-ids
$HOME/.heymoa/moa/scripts/docs-commit.sh --finish \
  --branch docs/pro-31/linear-ids \
  --title "PRO-31 Linear 이슈 번호 연결"
```

PR 본문 양식은 `$HOME/.heymoa/moa/rules/writing-a-pr.md`가 정합니다. 이 PR도 자동 병합하지
않습니다.

## 7. 다음 이슈를 안내합니다

관계 검증 결과와 지금 착수 가능한 첫 `Todo` 이슈를 보여줍니다.
선행 이슈가 없고 상태가 `Todo`이면 `/moa:issue APP-401`을 안내합니다. 다음 스킬은 새
세션에서 시작합니다.

## 하지 않는 것

- 검토 PR이 main에 병합되기 전 발행
- 사용자 승인 없는 Linear 쓰기
- `## 안 하는 것`이나 열린 질문을 이슈로 발행
- 초안 파일을 상태 저장소로 사용
- APP 번호를 추측하거나 PR을 자동 병합
