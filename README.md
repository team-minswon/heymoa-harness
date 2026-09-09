# heymoa-harness

HeyMoa의 제품 결정부터 구현 계획, 이슈 마감까지를 하나의 흐름으로 잇는 팀 공통 하네스입니다.
Claude Code와 Codex에서 같은 문서 규칙을 쓰고, 단계별 시간과 토큰을 기록합니다.

```mermaid
flowchart LR
    D1["결정 확인"] --> PRD["PRD"] --> DOCS["프로젝트 문서"]
    DOCS --> DRAFT["이슈 초안"] -->|"검토·병합"| PUBLISH["Linear 발행"]
    PUBLISH --> ISSUE["이슈 브리핑"] --> D2["설계 결정"] --> SPEC["spec"]
    SPEC --> PLAN["구현 계획"] --> DEV["구현"] --> FIN["마감"]
```

## 무엇을 해결하나

앞 단계의 근거와 결정이 다음 단계로 끊기지 않고 넘어가게 합니다.

- PRD, 프로젝트 문서, 이슈, spec, plan의 순서와 양식을 통일합니다.
- docs 레포의 최신 원격 ref를 읽고, 쓰기는 별도 Git worktree에서 합니다.
- Linear에 쓰기 전에 대상을 보여주고 승인을 받습니다.
- 레포별 브랜치·검증 명령·plan 경로·Linear 라벨을 한 곳에서 관리합니다.
- 단계형 작업의 소요 시간과 토큰 사용량을 기록합니다.

구현과 코드 리뷰는 각 개발 레포의 `AGENTS.md`가 맡습니다. 이 저장소는 문서 흐름과 병합
경계를 제공합니다.

## 시작하기

```bash
git clone git@github.com:team-minswon/heymoa-harness.git
cd heymoa-harness
./scripts/install.sh
```

준비물, 저장소 배치, Supabase 값을 어디서 가져오는지, 확인과 문제 해결은
**[설치와 설정](docs/setup.md)**에 있습니다.

설치 뒤 새 세션에서 확인합니다.

```bash
$HOME/.heymoa/bin/moa-setup --check
```

## 첫 실행

```text
/moa:context              지금 레포의 규칙과 docs 위치
/moa:issue APP-321        이슈를 불러와 현재 단계 브리핑
```

`/moa:issue`는 읽기만 하고 다음 단계를 제안한 뒤 멈춥니다. 단계마다 사람이 판단할 자리를
남기려는 것이라, 스킬이 다음 스킬을 자동으로 부르지 않습니다.

## Claude Code 명령 빠른 참조

| 명령 | 언제 쓰나요 | 주요 결과 |
|---|---|---|
| `/moa:context` | 작업 시작 전 | 레포, 브랜치, 검증 명령, docs 위치 확인 |
| `/moa:decide prd <주제>` | 새 제품 범위를 정할 때 | PRD 전 결정과 열린 질문 확인 |
| `/moa:prd <주제 또는 PRO-N>` | 제품 결정 확인 뒤 | `projects/PRO-N-<이름>/prd.md` checkpoint |
| `/moa:project-docs PRO-N` | PRD checkpoint 뒤 | 필요한 프로젝트 공통 문서만 작성 |
| `/moa:draft-issues PRO-N` | 프로젝트 문서 준비 뒤 | `PRO-N-Ixx` 이슈 초안, 의존 관계, docs PR |
| `/moa:project PRO-N` | docs PR의 main 병합 뒤 | 승인 후 Linear 프로젝트와 APP 이슈 발행 |
| `/moa:issue APP-N` | 기존 이슈 시작·재개 | 이슈, blocker, PRD, spec, plan 브리핑 |
| `/moa:split APP-N` | 이슈가 한 PR보다 크거나 여러 레포에 걸릴 때 | 하위 이슈와 선행 관계 생성 |
| `/moa:decide spec APP-N` | 구현 설계가 열려 있을 때 | 설계 선택지, 결정, 위험 확인 |
| `/moa:spec APP-N` | 설계 결정 확인 뒤 | docs 레포 spec 브랜치에 `spec.md` push (PR 없음) |
| `/moa:plan APP-N` | spec 브랜치가 올라간 뒤 | 개발 레포의 구현 `plan.md`를 APP 브랜치에 push |
| `/moa:finalize APP-N` | 구현과 검증이 끝난 뒤 | docs 반영, 계약 미러, 병합, Linear 종료, 로컬 정리 |
| `/moa:merge <source-worktree>` | APP 또는 PRO 작업을 합칠 때 | rebase, 검증, 규칙에 맞는 로컬 병합 |
| `/moa:metrics` | workflow 비용 확인 | 상태별 시간과 토큰 사용량 |

명령은 Claude Code의 얇은 진입점입니다. 실제 판단 절차와 양식은 [skills](skills/)와 각
스킬의 `references/`에 있습니다.

## 스킬 전체 목록

skill은 반복 가능한 작업 절차입니다. 각 `SKILL.md`의 `description`이 선택 조건이고,
`state`가 workflow 계측에 기록할 기본 상태 이름입니다. `references/rules.md`는 반드시 지킬
경계, `references/flow.md`는 실제 실행 순서, 그 밖의 reference는 필요한 순간에만 읽는
양식이나 상세 지침입니다.

| skill / state | 언제 사용하나 | 결과와 쓰기 범위 | 핵심 중단 조건 |
|---|---|---|---|
| `clarifying-decisions` | PRD 전 제품 결정이나 spec 전 설계 결정이 열려 있을 때 | 근거, 선택지, 추천안, 결정·위험·열린 질문 요약. 파일과 Linear는 쓰지 않음 | 사용자가 결정 요약을 확인하지 않음 |
| `writing-a-prd` | 제품 결정이 확인된 새 주제 또는 기존 `PRO-N` | 전용 docs worktree의 `projects/PRO-N-*/prd.md` checkpoint | 결정 인계가 없거나 범위·성공 기준이 미확정 |
| `writing-project-docs` | PRD 뒤 여러 이슈가 공유할 아키텍처·계약·데이터·운영·QA 설명이 필요할 때 | 선택한 문서만 프로젝트 `docs/`에 추가하고 같은 docs branch에 checkpoint | PRD만으로 충분하거나 문서가 답할 질문이 없음 |
| `drafting-project-issues` | PRD와 선택한 프로젝트 문서가 준비됐을 때 | 레포별 `PRO-N-Ixx` 초안, Mermaid 의존 관계, 전체 docs 검토 PR | 문서가 구체화되지 않았거나 Linear 발행을 요구함 |
| `opening-a-project` | 위 docs PR이 `origin/main`에 병합됐을 때 | 미리보기와 승인 뒤 Linear 프로젝트·APP 이슈 생성, 관계 검증, issue-map 반영 | main 미병합, 중복 프로젝트, 사용자 발행 승인 없음 |
| `picking-up-an-issue` | `APP-N` 작업을 시작·재개하거나 다음 단계를 판정할 때 | Linear 관계·댓글, PRD, spec, plan, blocker를 읽은 브리핑. 읽기 전용 | 이슈를 식별할 수 없거나 blocker가 남음 |
| `decomposing-issues` | 한 이슈가 여러 레포·PR·독립 변경을 섞을 때 | 승인된 범위를 하위 Linear 이슈로 만들고 차단 관계 검증 | 중복 이슈, 분할 필요 없음, 분할 승인 없음 |
| `writing-a-spec` | 이슈 요구는 정해졌지만 구현 설계가 열려 있을 때 | 전용 docs worktree의 `spec/APP-N/spec.md`, 필요시 보조 스키마. PR 없이 브랜치 push와 결정 요약 | 설계 결정 미확정, 근거 문서 누락, 쓰기 범위 밖 변경 |
| `writing-a-plan` | spec 브랜치를 현재 개발 레포에서 구현 순서로 바꿀 때 | 레지스트리가 정한 `docs/issues/APP-N-<slug>/plan.md`를 APP 브랜치에 push | spec 없음, spec과 코드 불일치, 열린 설계 결정 존재 |
| `finalizing-an-issue` | 구현과 검증이 끝난 이슈를 닫을 때 | 구현에서 확정된 내용을 spec·계약에 반영하고 병합, Linear 종료, worktree 정리 | 미커밋 변경, 검증 실패, spec 브랜치 없음, 마지막 관문 미통과 |
| `writing-an-issue` | 프로젝트 발행이나 이슈 분할이 Linear 이슈를 만들거나 고칠 때 내부 호출 | 제목·본문·필드·관계·중복 확인을 공통 규칙으로 적용 | 독립 진입점이 아님. 중복이면 기존 이슈를 보완 |
| `transitioning-workflow-state` | 단계형 작업을 실제 시작하거나 다음 단계로 바꾸기 직전 | `state`와 `scope`를 로컬 spool에 기록하고 전환 | 단순 질의·읽기 작업에는 사용하지 않음 |

### 스킬을 직접 지정하는 법

Claude Code에서는 대응하는 `/moa:*` 명령을 쓰는 것이 가장 간단합니다. Codex에서는 일반
요청으로 자동 선택시키거나, 선택이 중요한 경우 다음처럼 이름을 명시합니다.

```text
moa:picking-up-an-issue를 사용해서 APP-321을 읽기 전용으로 브리핑해줘.
moa:writing-a-plan을 사용해서 APP-321의 spec 브랜치와 현재 코드를 대조해줘.
```

스킬 하나를 지정했다고 다음 스킬까지 자동 승인되는 것은 아닙니다. 예를 들어
`picking-up-an-issue`는 다음 단계를 제안한 뒤 멈추고, `writing-a-prd`는 PRD checkpoint까지만
진행합니다.

## 룰 전체 목록

### 팀 공통 룰

| 파일 | 적용 범위 | 반드시 지키는 내용 |
|---|---|---|
| [`rules/reading-docs.md`](rules/reading-docs.md) | docs를 읽는 모든 skill | 공유 checkout을 직접 읽지 않고 `docs-read.sh`로 fetch한 원격 ref를 읽음. ref와 SHA를 기록하고 `exit 5`를 문서 없음으로 처리 |
| [`rules/repo-registry.md`](rules/repo-registry.md) | 레포·브랜치·검증·Linear 설정이 필요한 모든 작업 | [`registry/repos.json`](registry/repos.json)을 유일한 정본으로 사용. 미등록 레포에 기본값을 추측하지 않음 |
| [`rules/writing-style.md`](rules/writing-style.md) | PRD, 프로젝트 문서, 이슈, spec, plan | 대상·행동·경로·정본·검증 기준을 구체적으로 씀. 정본이 따로 있는 값을 옮겨 적거나 참고 자료의 구조를 복사하지 않음 |
| [`rules/issue-workflow.md`](rules/issue-workflow.md) | `APP-N` 하나를 착수·구현·마감하는 모든 단계 | 번호 없이 구현하지 않음. spec과 plan을 착수 전에 브랜치로 push(PR 없음). 마감에서 구현 결과를 docs로 되돌려 반영 |
| [`rules/writing-a-pr.md`](rules/writing-a-pr.md) | integration·docs `main` 관문에서 PR을 열 때 | 제목은 Linear 이슈·프로젝트 제목 그대로, 본문은 배경·변경·검증·영향 명사 라벨. 레포 템플릿이 있으면 그쪽이 우선 |
| [`rules/merging.md`](rules/merging.md) | 브랜치를 합치는 모든 단계 | APP → PRO는 PR 없이 squash. integration·docs `main`으로는 PRO면 rebase, PRO 없는 레포의 APP과 PRD 묶음은 squash. rebase → 검증 → 병합 순서를 지키고 계약 미러를 구현보다 먼저 올림 |

### skill별 핵심 룰

- 의사결정은 코드와 docs에서 확인 가능한 내용을 먼저 조사하고, 관련 질문을 짧은 라운드로
  묶으며 추천안과 근거를 같이 제시합니다.
- PRD는 제품 근거, 범위, 제외 범위, 성공 기준, 영향 레포를 확인한 뒤 작성하며 PR 생성이나
  Linear 발행까지 진행하지 않습니다.
- 프로젝트 공통 문서는 여러 이슈가 함께 참고하는 내용만 분리합니다. 빈 문서, PRD 반복,
  이슈 하나만의 설계를 만들지 않습니다.
- 이슈 초안은 한 레포·한 squash 커밋·한 되돌림 단위로 나누고 `PRO-N-Ixx`를 사용합니다.
  APP 번호를 추측하지 않습니다.
- 프로젝트 발행은 docs `origin/main` 병합을 검토 완료로 보고, 생성 미리보기와 명시적 사용자
  승인 뒤에만 Linear를 수정합니다.
- 이슈 브리핑은 읽기 전용입니다. 상태·브랜치·댓글·문서를 고치지 않고 다음 단계를 제안한 뒤
  멈춥니다.
- 이슈 분할은 중복 검색 후 실제 순서가 있을 때만 `blocks`/`blockedBy`를 만들고 사이클을
  재검증합니다.
- spec은 대안, 호환성, 배포 순서, 실패 감지와 복구 경계가 결정된 뒤 작성합니다. 계약 정본을
  복사하거나 수정하지 않습니다.
- plan은 spec의 경로·ref·SHA와 현재 코드를 대조합니다. 계획 단계에서는 구현 코드나 브랜치를
  수정하지 않습니다.
- Linear 이슈는 명사형 제목, 관측 가능한 성공 기준, 레지스트리의 team·label을 사용합니다.
  담당자는 지정하되 상태·날짜·진행률은 본문에 복사하지 않습니다.
- workflow state는 skill frontmatter의 `state`를 그대로 쓰고, scope는 가능한 한 `PRO-N` 또는
  `APP-N`을 사용합니다.

상세 규칙은 각 [`skills/<name>/references/rules.md`](skills/)가 정본입니다. README는 탐색을
돕는 요약이며, 충돌하면 실제 rule 파일과 `registry/repos.json`을 따릅니다.


## 사용 흐름

### 새 프로젝트를 기획할 때

```text
/moa:decide prd <주제>   결정과 열린 질문을 확인
/moa:prd PRO-18          PRD 작성, checkpoint
/moa:project-docs PRO-18 필요한 프로젝트 문서만
/moa:draft-issues PRO-18 이슈 초안과 의존 관계, 검토 PR
/moa:project PRO-18      main 병합 뒤 승인받아 Linear 발행
```

PRD는 제품 결과까지만 씁니다. 예상 이슈와 기능 분해는 넣지 않습니다 — 그 판단의 근거는
아직 없고, 이슈 초안 단계가 프로젝트 문서까지 읽은 뒤 다시 정합니다.

### 이슈를 구현할 때

```text
/moa:issue APP-321          현재 단계 브리핑
/moa:decide spec APP-321    설계 결정 확인
/moa:spec APP-321           spec 을 docs 브랜치에 push (PR 없음)
/moa:plan APP-321           구현 계획을 APP 브랜치에 push
                            → 구현은 그 레포의 AGENTS.md 를 따릅니다
/moa:finalize APP-321       docs 반영, 병합, Linear 종료, 정리
```

spec과 plan은 **구현 전에 브랜치로 올라갑니다.** PR은 열지 않습니다 — 둘 다 구현의
입력이고 리뷰 관문은 integration으로 들어가는 PR 하나면 됩니다. APP → PRO와 spec → docs PRO
브랜치는 PR 없이 squash 커밋으로 넣고, 프로젝트가 끝날 때 PRO → integration과 docs PRO →
`main`을 PR로 엽니다.

## 사람이 승인하는 자리

하네스는 다음 작업을 자동으로 통과시키지 않습니다.

1. 제품 및 설계 결정 요약에 대한 사용자 확인
2. PRD와 프로젝트 문서가 포함된 docs PR 리뷰 및 `main` 병합
3. Linear 프로젝트·이슈 발행 직전의 명시적 승인
4. 프로젝트 마감의 docs PRO → `main` PR 리뷰 및 병합
5. 충돌, 검증 실패 또는 정본 불일치에 대한 사람의 판단

확인하지 못한 APP 번호, 수치, 계약 상태 또는 문서 경로를 추측해 채우지 않습니다.

## 문서

| 문서 | 무엇 |
|---|---|
| [설치와 설정](docs/setup.md) | 준비물, 저장소 배치, Supabase 값, 확인, 문제 해결 |
| [Supabase 계측 운영](docs/supabase-telemetry.md) | 스키마·RLS, 키 회전, 전송 실패 대응 |
| [하네스 개발](docs/development.md) | 스크립트, 종료 코드, 환경 변수, 수정 규칙 |
| [registry/repos.json](registry/repos.json) | 레포·브랜치·검증·Linear 설정의 정본 |

## 기여

하네스를 고칠 때는 [하네스 개발](docs/development.md)을 먼저 읽습니다. 규칙 하나를 고치면
그 규칙을 참조하는 skill을 함께 훑고, `./scripts/selfcheck.sh`를 통과시킨 뒤 올립니다.

플러그인 내용을 바꿨으면 **버전을 올려야 합니다.** Claude는 캐시를 버전 문자열로 가르기
때문에 버전이 그대로면 옛 사본을 계속 씁니다.
