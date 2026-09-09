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

spec 은 `writing-a-spec` 이 push 한 **브랜치에 있습니다.** base(docs PRO 브랜치 또는
`origin/main`)에는 구현이 끝나고 `finalizing-an-issue` 가 합친 뒤에야 들어갑니다. 그래서
브랜치를 먼저 읽습니다.

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --ref docs/app-123/<slug> --spec APP-123
$HOME/.heymoa/moa/scripts/docs-read.sh --ref docs/pro-15/specs --spec APP-123  # 이미 PRO 에 합쳐진 경우
$HOME/.heymoa/moa/scripts/docs-read.sh --spec APP-123    # 이미 main 에 합쳐진 경우
```

브랜치 이름은 이슈의 **② 설계 확정** 댓글에 있습니다. 추측하지 않습니다. 댓글에도 없고
`docs.specBranch` 형식으로도 찾지 못하면 사용자에게 묻습니다.

둘 다 `exit 5` 면 멈추고 "`/moa:decide spec APP-123` 이 먼저입니다"라고 알립니다.
spec 없이 plan을 쓰면 검토할 설계 기준이 없어 이슈 본문을 반복하게 됩니다.

**읽은 ref 와 SHA 를 그대로 plan 머리에 적습니다.** 어디서 읽었는지가 남아야 나중에 spec 이
바뀌었을 때 대조가 됩니다.

```bash
$HOME/.heymoa/moa/scripts/docs-read.sh --ref docs/app-123/<slug> --sha
```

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

병렬 APP는 같은 PRO 브랜치에서 시작하고 완료될 때마다 그 PRO 브랜치로 합칩니다.

병합 방식과 순서는 `$HOME/.heymoa/moa/rules/merging.md`가 정합니다. plan 머리의 `- 병합:`
줄에는 그 원칙을 이 이슈에 적용한 결과만 적습니다 — 어느 브랜치로, 어느 방식으로,
무엇을 통과한 뒤인지입니다.

이 표로 정한 브랜치를 **다음 단계에서 실제로 만듭니다.** plan 을 그 브랜치에 올려야
구현이 시작되기 전에 읽을 수 있습니다.

## 순서를 쪼갤 때

단계 하나가 커밋 하나쯤입니다. **각 단계가 독립적으로 검증 가능해야** 합니다.
"1·2·3을 다 하고 나서 돈다"이면 쪼갠 게 아니라 번호만 매긴 것입니다.

단계마다 그때 실제로 돌릴 명령을 적습니다. `MOA_VERIFY` 전문은 무겁습니다 —
단계에서는 그중 해당하는 것만 돌리고, 전문은 `## 마지막 관문` 에서 한 번 돕니다.

`MOA_USES_PR=false` 인 레포는 **마지막 관문이 유일한 관문**입니다. CI 가 없으니
거기서 안 걸리면 아무 데서도 안 걸립니다. 그 사실을 plan 에 적습니다.

## APP 브랜치에 올립니다

plan 은 구현의 입력이므로 구현이 시작되기 전에 원격에 있어야 합니다
(`$HOME/.heymoa/moa/rules/issue-workflow.md`).

**브랜치를 만들기 직전에 이슈를 먼저 잡습니다.** 상태를 `In Progress` 로 옮기고 `assignee`
를 채웁니다. 순서를 뒤집으면 브랜치와 원격 plan 이 이미 있는데 이슈는 `Todo` 로 남아, 옆에서
보는 사람이 아직 아무도 안 잡은 것으로 알고 같은 이슈를 집을 수 있습니다. 이미
`In Progress` 인 이슈를 배정받았으면 그대로 둡니다.

**base 가 실제로 있는지 먼저 봅니다.** 프로젝트의 첫 APP 이면 PRO 브랜치가 아직 없습니다.
없는 base 로 `worktree add` 하면 그 자리에서 실패합니다.

```bash
git -C <레포 루트> fetch origin --prune
git -C <레포 루트> rev-parse --verify "origin/<base>"   # 없으면 아래로
```

**없을 때 무엇을 할지는 base 가 무엇이냐에 따라 다릅니다.** 위 표에서 base 는 PRO 브랜치일
수도 있고 부모 APP 브랜치일 수도 있습니다.

| 없는 base | 무엇을 하나 |
|---|---|
| **PRO 브랜치** | `MOA_INTEGRATION_BRANCH` 에서 만들어 올립니다. 프로젝트의 첫 APP 이면 정상입니다 |
| **부모 APP 브랜치** | 만들지 않고 **멈춥니다.** 부모가 아직 착수되지 않았거나 이미 병합돼 지워진 것이고, 둘은 대응이 다릅니다 |

부모 APP 브랜치가 없으면 그 이슈의 상태를 먼저 확인해 사용자에게 알립니다. 부모가 `Done`
이면 base 는 부모가 아니라 그 위 단계입니다 — 표를 다시 봅니다. 부모가 아직 진행 중이면
그 이슈가 브랜치를 올린 뒤에 이 이슈를 착수합니다. **부모 자리에 PRO 브랜치를 만들지
않습니다.** 계층이 어긋난 채로 굳습니다.

PRO 브랜치를 만들 때 이름은 `MOA_PROJECT_BRANCH_PATTERN` 이 정하고, `{project}` 는 docs
프로젝트 폴더 접미사 그대로입니다.

```bash
git -C <레포 루트> push origin "origin/<integration>:refs/heads/<PRO 브랜치>"
```

나중에 로컬 병합의 target 이 될 PRO 워크트리도 함께 만듭니다. APP → PRO 는 PR 없이
`merge-worktree.sh` 로 합치고, 그 스크립트는 PRO 트리 안에서 실행돼야 합니다.

```bash
git -C <레포 루트> fetch origin --prune
git -C <레포 루트> worktree add <PRO 워크트리 경로> -b <PRO 브랜치> "origin/<PRO 브랜치>"
```

그다음 base 에서 APP 브랜치를 **워크트리로** 만들고 `plan.md` 와 그 폴더의 보조 문서만
커밋합니다. 브랜치 이름은 `repo-context.sh` 가 준 `MOA_BRANCH_PATTERN` 형식으로 만듭니다.

**base 는 `origin/` 을 붙여 원격 ref 로 씁니다.** PRO 브랜치를 방금 원격에만 만들었으면
같은 이름의 로컬 ref 가 없어서 `worktree add` 가 그 자리에서 실패합니다.

```bash
git -C <레포 루트> worktree add <워크트리 경로> -b <APP 브랜치> "origin/<base>"
# plan.md 를 그 워크트리 안의 MOA_PLAN_PATH 에 씁니다
git -C <워크트리 경로> add <MOA_PLAN_PATH 폴더>
git -C <워크트리 경로> commit -m "docs: 도구 승인 UX 구현 계획을 작성합니다"
git -C <워크트리 경로> push -u origin <APP 브랜치>
```

커밋 제목에 이슈 번호를 붙이지 않습니다. conventional prefix 와 한국어 요약만 씁니다 —
번호를 다는 자리는 `$HOME/.heymoa/moa/rules/issue-workflow.md` 가 정합니다.

**메인 트리를 브랜치로 끌고 다니지 않습니다.** `switch -c` 로 메인 트리를 옮기면 base 를
보고 있던 다른 작업이 같이 딸려 갑니다. 구현도 이 워크트리에서 이어 하고, 마감할 때
`finalizing-an-issue` 가 같은 워크트리를 지웁니다.

**push 까지 해야 끝입니다.** 로컬 커밋만 남기면 다음 세션이나 다른 사람이 plan 을 찾지
못합니다. push 에 실패하면 원인을 알리고 멈춥니다 — 올라간 것처럼 보고하지 않습니다.

구현 코드는 이 커밋에 넣지 않습니다. 이 브랜치의 첫 커밋은 계획 하나입니다.

## 끝나면

**① 착수** 댓글 하나를 답니다. 형식은
`$HOME/.heymoa/moa/skills/picking-up-an-issue/references/tracking.md` 가 정합니다. 상태와
assignee 는 브랜치를 만들 때 이미 옮겼습니다.

다음은 구현이고 **이 하네스의 범위 밖**입니다. plan 경로와 브랜치 이름, 마지막 관문,
사용자가 확인한 구현 범위를 요약하고 구현 레포의 하네스로 `APP-123`을 착수하라고 안내합니다.

구현이 끝나면 `/moa:finalize APP-123` 이 docs 반영, 병합, Linear 종료까지 처리한다고 알립니다.
