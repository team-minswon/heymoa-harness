---
name: writing-a-plan
description: Use when a HeyMoa issue already has a spec in the docs repo and needs an implementation plan in the working repo — attacks the spec from five angles, surveys this repo's code, and writes docs/issues/APP-nnn-slug/plan.md. Use after writing-a-spec and before any implementation. Refuses to run when no spec exists.
---

# 계획을 쓰는 법

**spec 이 없으면 쓰지 않습니다.** 첫 동작이 그 확인입니다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --spec APP-123
```

`exit 5` 면 멈추고 "`/moa:spec APP-123` 이 먼저입니다"라고 알립니다.
spec 없이 plan 을 쓰면 공격할 대상이 없어서 이슈 본문을 옮겨 적게 됩니다.

`--sha` 로 **읽은 SHA 를 챙깁니다.** plan 머리에 박습니다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/docs-read.sh --sha
```

## spec PR 이 아직 안 머지됐을 때

`origin/main` 에 spec 이 없고 열린 PR 브랜치에만 있으면, 그 브랜치에서 읽되
**읽은 ref 를 그대로 plan 머리에 적고** "spec PR 미머지" 를 함께 알립니다.
어디서 읽었는지가 남으면 나중에 대조가 됩니다.

## spec 을 공격합니다

**받은 것을 그대로 넘기는 단계는 지워도 되는 단계입니다.** plan 은 spec 을 이 레포의
말로 옮기는 자리이고, 옮기려면 먼저 공격해야 합니다.

다섯 관점으로 봅니다. 각 줄에 **답이 있어야** 합니다.

| 관점 | 무엇을 확인하나 | 어디서 |
|---|---|---|
| 계약 | 우리가 발행한 약속과 어긋나나 | `docs-read.sh contracts/specs/…` |
| 실측 | 근거로 댄 숫자가 실제로 잰 것인가 | 이 레포의 코드·테스트·로그 |
| 경계 | 이 변경이 닿는 자리를 다 셌나 | 호출자·마이그레이션·테스트 더블을 직접 셉니다 |
| 되돌리기 | 틀렸을 때 얼마나 비싼가 | 어느 단계부터 데이터가 남나 |
| 사람에게 물은 것 | spec 의 `## 열린 질문` 에 답이 났나 | 안 났으면 **묻고 갑니다** |

**한 줄이라도 "spec 대로"이면 공격을 안 한 것입니다.** 정말 어긋난 게 없으면
"확인했고 어긋나지 않는다 — 무엇을 봤는지"를 적습니다. 빈 칸과 다릅니다.

공격하다 spec 이 틀린 것을 찾으면 **plan 을 계속 쓰지 말고 알립니다.** spec 을 고치는
것이 먼저입니다.

## 코드를 봅니다

바꿀 파일을 실제로 열어서 지금 무엇인지 적습니다. **배치가 애매한 파일은 여기서
정합니다** — 구현에 넘기면 방향이 어긋납니다.

## 씁니다

양식은 `templates/plan.md` 입니다. 저장 자리는 레지스트리가 정합니다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh MOA_PLAN_PATH
# docs/issues/APP-{n}-{slug}/plan.md
```

`{slug}` 는 브랜치 슬러그와 같게 씁니다 (`feat/app-123/agent-tools` → `agent-tools`).
브랜치가 아직 없으면 영문 케밥으로 정하고, 그 이름을 plan 의 `- 브랜치:` 줄에 적습니다.

**식별자는 영어만**입니다. 문서 본문은 한글입니다.

`- 검증:` 줄에는 `MOA_VERIFY` 전문을 그대로 적습니다. 요약하지 않습니다 —
사람이 그대로 복사해 돌릴 줄입니다.

`- 브랜치:` 의 base 는 이렇게 정합니다.

| | base |
|---|---|
| `MOA_BRANCH_HIERARCHY=true` 이고 부모 이슈가 있음 | 부모 이슈 브랜치 |
| 그 외 | `MOA_INTEGRATION_BRANCH` |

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

다음은 구현이고 **이 하네스의 범위 밖**입니다. 각 레포의 하네스로 넘긴다고 말하고 멈춥니다.
