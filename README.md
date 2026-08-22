# heymoa-harness

HeyMoa의 제품 결정을 PRD, 프로젝트 문서, 구현 이슈, spec, plan으로 연결하는 공통
하네스입니다. Claude Code와 Codex에서 같은 문서 규칙을 사용하고, 단계별 작업 시간과 토큰을
기록합니다.

구현과 코드 리뷰는 각 개발 레포의 하네스가 맡습니다. 로컬 worktree 병합은 이 하네스가
레포별 검증 명령과 브랜치 규칙을 읽어 실행합니다.

## 작업 흐름

```mermaid
flowchart LR
    D1["결정 확인<br/>/moa:decide prd"] --> PRD["PRD<br/>/moa:prd"]
    PRD --> DOCS["필요한 프로젝트 문서<br/>/moa:project-docs"]
    DOCS --> DRAFT["이슈 초안과 docs PR<br/>/moa:draft-issues"]
    DRAFT -->|"필수 리뷰 · main 병합"| PUBLISH["Linear 발행<br/>/moa:project"]
    PUBLISH --> ISSUE["이슈 확인<br/>/moa:issue"]
    ISSUE --> D2["설계 결정<br/>/moa:decide spec"]
    D2 --> SPEC["spec PR<br/>/moa:spec"]
    SPEC -->|"main 병합"| PLAN["구현 계획<br/>/moa:plan"]
    PLAN --> DEV["개발 레포 하네스"]
```

각 단계는 결과를 보여주고 필요한 사람의 판단을 기다립니다. PR 검토, 외부 쓰기 승인,
main 병합을 자동으로 건너뛰지 않습니다.

## 주요 명령

| 명령 | 결과 |
|---|---|
| `/moa:decide prd <주제>` | PRD 작성 전 범위, 결정, 위험, 열린 질문 확인 |
| `/moa:prd PRO-N` | `projects/PRO-N-<이름>/prd.md` checkpoint |
| `/moa:project-docs PRO-N` | 필요한 아키텍처·계약·데이터·운영·QA 문서만 작성 |
| `/moa:draft-issues PRO-N` | `PRO-N-Ixx` 이슈 초안, 의존 관계, docs 검토 PR |
| `/moa:project PRO-N` | 승인 후 Linear 프로젝트와 APP 이슈 발행 |
| `/moa:issue APP-N` | 이슈, 블로커, PRD, spec, plan을 읽고 다음 단계 판정 |
| `/moa:split APP-N` | 큰 이슈를 하위 이슈와 선행 관계로 분리 |
| `/moa:decide spec APP-N` | 이슈별 설계 결정 확인 |
| `/moa:spec APP-N` | `projects/PRO-N-<이름>/spec/APP-N/spec.md` PR |
| `/moa:plan APP-N` | 개발 레포의 `docs/issues/APP-N-<slug>/plan.md` |
| `/moa:merge <source-worktree>` | source를 rebase·검증한 뒤 현재 worktree에 규칙대로 병합 |
| `/moa:context` | 현재 레포의 브랜치, 검증 명령, docs 위치 확인 |
| `/moa:metrics` | 저장된 workflow 상태별 시간과 토큰 조회 |

명령은 Claude Code의 얇은 진입점입니다. 실제 절차와 양식은 각 [skill](skills/)의
`references/`에 있습니다.

## 문서와 Linear 경계

- docs 레포에서는 `projects/`만 씁니다. `product/`, `architecture/`, `contracts/`,
  `adr/`는 읽기 전용입니다.
- docs는 공유 checkout이 아니라 원격 ref에서 읽습니다.
- 문서를 쓸 때는 별도 worktree를 사용합니다.
- 프로젝트와 이슈 초안은 docs PR에서 검토하고 main에 병합한 뒤 Linear에 발행합니다.
- Linear 쓰기는 미리보기를 보여주고 사용자가 승인한 뒤에만 실행합니다.
- 확인하지 못한 APP 번호, 수치, 계약 상태는 추측하지 않습니다.

문서 조회는 [docs-read.sh](scripts/docs-read.sh), 쓰기 경계와 worktree 처리는
[docs-commit.sh](scripts/docs-commit.sh)가 맡습니다. 레포별 브랜치, 검증 명령, plan 경로,
Linear 라벨의 정본은 [registry/repos.json](registry/repos.json)입니다.

## 개발 브랜치 계층

server, web, ai는 `dev → pro-N/<프로젝트-이름> → feat/app-N/<slug>` 순서로 브랜치를
만듭니다. APP 브랜치는 PRO 브랜치로 squash merge하고, PRO 브랜치는 dev로 rebase
merge해 APP별 commit 기록을 유지합니다. docs는 이 계층을 쓰지 않고 PRD부터 이슈
초안까지 하나의 docs PR로 검토합니다.

target worktree에서 source worktree 경로를 넘깁니다.

```bash
<플러그인 루트>/scripts/merge-worktree.sh <source-worktree>
```

스크립트는 두 worktree가 같은 저장소인지와 양쪽이 깨끗한지 확인하고, source를 target에
rebase한 뒤 `MOA_VERIFY`를 실행합니다. 검증이 성공하면 APP → PRO는 squash commit,
PRO → integration branch는 `--ff-only`로 끝냅니다. Git pre-hook은 fast-forward 병합을
빠짐없이 다루지 못하므로 설치하지 않습니다.

## 플러그인 구조

| 경로 | 책임 |
|---|---|
| `commands/` | Claude Code의 `/moa:*` 진입 명령 |
| `skills/` | 단계별 판단, 절차, 규칙, 산출물 양식 |
| `rules/` | 여러 스킬이 함께 쓰는 docs·레포·문체 경계 |
| `hooks/claude-hooks.json` | Claude 세션 시작·종료 계측 |
| `hooks/codex-hooks.json` | Codex 세션 시작·종료 계측 |
| `scripts/` | docs 접근, 레포 판정, 상태 기록, 자체 검증 |
| `registry/repos.json` | HeyMoa 레포별 실행 설정 |

최상위 `templates/`는 두지 않습니다. 양식은 사용하는 스킬의 `references/`에 두고 필요한
순간에만 읽습니다.

## 상태 계측

`SessionStart`는 단계형 작업을 시작하거나 다음 단계로 넘어가기 전에
`transitioning-workflow-state` 스킬로 `state`와 `scope`를 전환하라는 기준을 추가합니다.
단순 질의와 읽기는 계측하지 않습니다.

새 상태가 시작되면 이전 상태 구간을 저장하고, `SessionEnd`는 마지막 구간을 저장합니다.
Claude와 Codex는 서로 다른 hook 파일을 사용하지만 [transition.sh](scripts/transition.sh)와
저장 형식은 공유합니다.

```text
~/.heymoa/workflow/<run>/session.json   현재 세션과 transcript
~/.heymoa/workflow/<run>/active.json    현재 상태와 시작 기준값
~/.heymoa/workflow/measurements.tsv     닫힌 상태 구간
```

```text
interval_id  runtime  session  state  scope  started_at  ended_at  seconds  input  output  cached  cache_write  cwd
```

`interval_id`는 상태 전이마다 `openssl`로 만든 128비트 식별자입니다. `cwd`로 어느
레포·worktree에서 실행한 구간인지 구분합니다. 이전 11열·12열 TSV는 처음 읽거나 새 구간을
저장할 때 보존한 채 `interval_id=-`, 누락된 `cwd=-`로 변환합니다.

완료율, 인계율, 산출물 완료 조건, skill·rule 사용 빈도는 기록하지 않습니다.

## 설치

### Claude Code

각 레포의 `.claude/settings.json`에 기존 설정을 보존하면서 다음 키를 병합합니다.

```json
{
  "extraKnownMarketplaces": {
    "heymoa": {
      "source": { "source": "github", "repo": "team-minswon/heymoa-harness" }
    }
  },
  "enabledPlugins": { "moa@heymoa": true }
}
```

로컬 개발본은 Claude Code에서 다음 경로를 마켓플레이스로 추가합니다.

```text
/plugin marketplace add /Users/min/Projects/HeyMoa/heymoa-harness
```

### Codex

```bash
codex plugin marketplace add /Users/min/Projects/HeyMoa/heymoa-harness
codex plugin add moa@heymoa
```

현재 Codex CLI의 로컬 플러그인 설치는 user scope입니다. 설치하면 HeyMoa가 아닌
workspace에도 스킬과 hook이 노출될 수 있습니다. 런타임별 skill root와 HeyMoa 경로 guard를
도입하기 전까지는 이 제약을 확인하고 사용합니다.

Linear 명령에는 공식 Linear 플러그인 인증이 필요합니다. 인증되지 않으면 문서 작성과 검토까지만
진행하고 Linear 읽기·쓰기는 중단합니다.

## 검증

```bash
./scripts/selfcheck.sh
```

JSON과 셸 문법, 플러그인 구조, docs 읽기 경계, worktree 보존, 상태 전환, Claude·Codex 토큰
계측을 확인합니다. hook이나 플러그인 설치본을 바꾼 뒤에는 새 세션을 시작해야 반영됩니다.

## 현재 범위 밖

- 개발 레포의 구현·코드 리뷰·원격 PR 병합
- Claude와 Codex의 교차 적대적 코드 리뷰 실행기와 리뷰 계측
- Linear 발행 이후 실제 개발 진행률 관리
