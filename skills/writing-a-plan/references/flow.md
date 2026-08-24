# 구현 계획 작성 흐름

`transitioning-workflow-state` 스킬로 `writing-a-plan`, `APP-123`을 전환합니다.

## 저장·양식·동기화

- **저장**: 현재 코드 레포의 `MOA_PLAN_PATH`입니다. 실제 경로는
  `repo-context.sh MOA_PLAN_PATH`로 받고 `{n}`과 `{slug}`만 치환합니다. `plan.md` 외의
  보조 문서는 같은 이슈 폴더의 `docs/` 아래에 둡니다.
- **양식**: `$HOME/.heymoa/moa/skills/writing-a-plan/references/plan.md`를 그대로
  씁니다. 같은 APP와 slug의 plan이 있으면 새 파일을 만들지 않고 그 파일을 고칩니다.
- **동기화**: docs에서 읽은 spec의 ref·경로·SHA, Linear 이슈 번호, 레지스트리의
  브랜치 base·검증 명령을 plan 머리에 기록합니다. 이후 spec SHA가 달라지면 plan을
  낡은 것으로 보고 다시 검토합니다. plan 본문은 docs나 Linear에 복사하지 않으며,
  `picking-up-an-issue`가 레지스트리 경로에서 직접 찾아 상태를 합칩니다.

**spec 이 없으면 쓰지 않습니다.** 첫 동작이 그 확인입니다.

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --spec APP-123
```

`exit 5` 면 멈추고 "`/moa:decide spec APP-123` 이 먼저입니다"라고 알립니다.
spec 없이 plan을 쓰면 검토할 설계 기준이 없어 이슈 본문을 반복하게 됩니다.

`--sha`로 **읽은 SHA를 확인하고** plan 머리에 기록합니다.

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --sha
```

## spec PR 이 아직 안 머지됐을 때

`origin/main` 에 spec 이 없고 열린 PR 브랜치에만 있으면, 그 브랜치에서 읽되
**읽은 ref 를 그대로 plan 머리에 적고** "spec PR 미머지" 를 함께 알립니다.
어디서 읽었는지가 남으면 나중에 대조가 됩니다.

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --ref docs/app-123/<slug> --spec APP-123
```

브랜치는 열린 spec PR에서 확인하며 추측하지 않습니다.

## spec을 검토합니다

plan은 spec을 현재 레포의 구현 계획으로 구체화합니다. 그대로 반복하지 말고 실제 코드와
계약에 맞는지 먼저 검토합니다.

다섯 관점으로 봅니다. 각 줄에 **답이 있어야** 합니다.

| 관점 | 무엇을 확인하나 | 어디서 |
|---|---|---|
| 계약 | 우리가 발행한 약속과 어긋나나 | `docs-read.sh contracts/specs/…` |
| 실측 | 근거로 댄 숫자가 실제로 잰 것인가 | 이 레포의 코드·테스트·로그 |
| 경계 | 영향받는 호출자·마이그레이션·테스트 더블을 모두 확인했나 | 코드와 설정에서 직접 셉니다 |
| 되돌리기 | 복구 비용은 얼마인가 | 어느 단계부터 데이터가 남는가 |
| 사람에게 물은 것 | spec 의 `## 열린 질문` 에 답이 났나 | 안 났으면 **묻고 갑니다** |

**한 줄이라도 "spec대로"이면 검토 근거가 부족합니다.** 어긋난 내용이 없으면
"확인했고 어긋나지 않는다 — 무엇을 봤는지"를 적습니다. 빈 칸과 다릅니다.

검토 중 spec이 틀린 것을 찾으면 **plan을 계속 쓰지 말고 알립니다.** spec을 고치는
것이 먼저입니다.

## 코드를 봅니다

바꿀 파일을 실제로 열어서 지금 무엇인지 적습니다. **배치가 애매한 파일은 여기서
정합니다** — 구현에 넘기면 방향이 어긋납니다.

## 씁니다

양식은 같은 폴더의 `plan.md`입니다. 저장 경로는 레지스트리가 정합니다.

```bash
$HOME/.heymoa/moa/scripts/repo-context.sh MOA_PLAN_PATH
# docs/issues/APP-{n}-{slug}/plan.md
```

`{slug}` 는 APP 브랜치 슬러그와 같게 씁니다 (`feat/app-123/tool-approval` →
`tool-approval`). APP 브랜치가 아직 없으면 영문 케밥으로 정합니다.

구현 순서나 파일 경계를 글만으로 이해하기 어려울 때만 `<plan 폴더>/docs/`를 만들고
보조 산출물을 더합니다.

- 저장·관계 구현을 그림으로 보는 편이 빠르면 `docs/domain-erd.md`에 변경 범위만 Mermaid
  `erDiagram`으로 그립니다.
- API·이벤트 구현의 필드 매핑, 오류 처리, 호환성 또는 발행·구독 경계를 실제 스키마로
  확인해야 하면 `docs/openapi.yaml` 또는 `docs/asyncapi.yaml`을 작성합니다.
- spec의 보조 문서를 가리키는 것으로 충분하면 복사하지 않습니다.
- 이 문서를 쓰려면 spec에 없는 설계 결정이 필요할 경우 plan 작성을 멈추고 spec을 먼저
  수정합니다.
- 레포에 기존 Mermaid·OpenAPI·AsyncAPI 검증 명령이 있으면 해당 산출물에 실행합니다.

`MOA_PROJECT_BRANCHES=true`이면 spec 경로의 `PRO-N-<이름>` 폴더에서 번호와 접미사를 읽어
`MOA_PROJECT_BRANCH_PATTERN`의 `{n}`과 `{project}`를 채웁니다. 예를 들어
`PRO-42-실시간-맥락-관리`는 `pro-42/실시간-맥락-관리`입니다. 프로젝트 이름을 번역하거나
새 slug를 만들지 않습니다.

APP slug는 영어만 사용하고 프로젝트 브랜치 이름은 docs 프로젝트 폴더를 그대로 따릅니다.
문서 본문은 한글입니다.

`- 검증:` 줄에는 `MOA_VERIFY` 전문을 그대로 적습니다. 요약하지 않습니다 —
사람이 그대로 복사해 돌릴 줄입니다.

plan 머리의 브랜치와 base는 이렇게 정합니다.

| 조건 | APP 브랜치 base | 최종 병합 |
|---|---|---|
| `MOA_PROJECT_BRANCHES=true`, `MOA_BRANCH_HIERARCHY=true`, 부모 이슈 있음 | 부모 APP 브랜치 | APP → 부모 APP → PRO는 `MOA_ISSUE_MERGE`, PRO → integration은 `MOA_PROJECT_MERGE` |
| `MOA_PROJECT_BRANCHES=true`, 그 외 | PRO 브랜치 | APP → PRO는 `MOA_ISSUE_MERGE`, PRO → integration은 `MOA_PROJECT_MERGE` |
| `MOA_PROJECT_BRANCHES=false`, `MOA_BRANCH_HIERARCHY=true`, 부모 이슈 있음 | 부모 APP 브랜치 | 기존 부모 계층을 따름 |
| 그 외 | `MOA_INTEGRATION_BRANCH` | 레포 기존 방식 |

server, web, ai의 기본 경로는 `APP 브랜치 → PRO 브랜치 → dev`입니다. APP 브랜치는
`squash`, PRO 브랜치는 `rebase`로 병합합니다. 병렬 APP는 같은 PRO 브랜치에서 시작하고
완료될 때마다 그 PRO 브랜치로 합칩니다.

APP를 합치기 전에는 최신 base로 rebase하고 해당 APP 검증을 통과합니다. squash commit에는
APP 번호를 남깁니다. PRO를 dev에 합치기 전에는 최신 dev로 rebase하고 레포의 전체
`MOA_VERIFY`를 통과합니다. PR을 쓰는 레포는 `Rebase and merge`, PR을 쓰지 않는 레포는
target worktree에서 `$HOME/.heymoa/moa/scripts/merge-worktree.sh <source-worktree>`로
마칩니다. PRO 전체를 squash하지 않습니다. 그래야 APP별 squash commit이 dev 기록에도
각각 남습니다.

**브랜치를 실제로 파지 않습니다.** 그건 구현 단계의 일입니다.

## 순서를 쪼갤 때

단계 하나가 커밋 하나쯤입니다. **각 단계가 독립적으로 검증 가능해야** 합니다.
"1·2·3을 다 하고 나서 돈다"이면 쪼갠 게 아니라 번호만 매긴 것입니다.

단계마다 그때 실제로 돌릴 명령을 적습니다. `MOA_VERIFY` 전문은 무겁습니다 —
단계에서는 그중 해당하는 것만 돌리고, 전문은 `## 마지막 관문` 에서 한 번 돕니다.

`MOA_USES_PR=false` 인 레포는 **마지막 관문이 유일한 관문**입니다. CI 가 없으니
거기서 안 걸리면 아무 데서도 안 걸립니다. 그 사실을 plan 에 적습니다.

## 끝나면

plan 경로를 알리고, 이슈에 **댓글은 달지 않습니다** — plan 은 착수 산출물이고,
댓글 다섯 순간의 ①은 브랜치를 팔 때입니다.

다음은 구현이고 **이 하네스의 범위 밖**입니다. plan의 마지막 관문과 사용자가 확인한 구현
범위를 요약하고 구현 레포의 하네스로 `APP-123`을 착수하라고 안내합니다.
