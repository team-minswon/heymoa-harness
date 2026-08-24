# heymoa-harness

`heymoa-harness`는 HeyMoa의 제품 결정부터 구현 계획까지를 하나의 흐름으로 연결하는 팀 공통
하네스입니다. Claude Code와 Codex에서 같은 문서 규칙을 사용하고, 단계별 작업 시간과 토큰을
기록합니다.

이 README는 하네스를 처음 쓰는 신규 팀원과 일상적으로 제품·개발 문서를 작성하는 내부
개발자를 위한 사용 설명서입니다.

## 빠른 탐색

- 처음 설치한다면: [사용 전에 준비할 것](#사용-전에-준비할-것) → [설치](#설치) →
  [5분 안에 첫 실행](#5분-안에-첫-실행)
- 새 제품 프로젝트를 연다면: [사용 흐름 1](#사용-흐름-1-새-프로젝트를-기획할-때)
- 기존 APP 이슈를 시작한다면: [사용 흐름 2](#사용-흐름-2-기존-app-이슈를-구현할-때)
- 어떤 자동화가 있는지 찾는다면: [명령 대응표](#claude-code와-codex-요청-대응표),
  [스킬 전체 목록](#스킬-전체-목록), [룰 전체 목록](#룰-전체-목록)
- 계측을 운영한다면: [workflow 상태와 로컬 spool](#workflow-상태와-로컬-spool),
  [팀 공통 Supabase 설정](#팀-공통-supabase-설정)
- 하네스를 수정한다면: [직접 실행할 수 있는 스크립트](#직접-실행할-수-있는-스크립트),
  [하네스를 수정하는 개발자 안내](#하네스를-수정하는-개발자-안내)

## 무엇을 해결하나요

하네스는 다음 산출물이 서로 끊기지 않도록 앞 단계의 근거와 결정을 다음 단계로 전달합니다.

```mermaid
flowchart LR
    D1["제품 결정 확인"] --> PRD["PRD"]
    PRD --> DOCS["프로젝트 공통 문서"]
    DOCS --> DRAFT["구현 이슈 초안"]
    DRAFT -->|"리뷰 및 main 병합"| PUBLISH["Linear 프로젝트·이슈 발행"]
    PUBLISH --> ISSUE["이슈 브리핑"]
    ISSUE --> D2["이슈 설계 결정"]
    D2 --> SPEC["spec"]
    SPEC -->|"spec PR 병합"| PLAN["구현 계획"]
    PLAN --> DEV["개발 레포에서 구현"]
```

하네스가 담당하는 일은 다음과 같습니다.

- PRD, 프로젝트 공통 문서, 이슈 초안, spec, plan의 작성 순서와 양식을 통일합니다.
- docs 레포의 최신 원격 ref를 읽고, 문서 쓰기는 별도 Git worktree에서 수행합니다.
- Linear에 쓰기 전에 생성 대상을 미리 보여주고 사용자 승인을 받습니다.
- 레포별 브랜치, 검증 명령, plan 경로와 Linear 라벨을 한 곳에서 관리합니다.
- 단계형 작업의 소요 시간과 Claude Code·Codex 토큰 사용량을 기록합니다.

개발 코드 구현과 코드 리뷰는 각 개발 레포의 `AGENTS.md` 및 하네스가 담당합니다. 이 저장소는
제품·설계 문서 흐름과 로컬 worktree 병합 경계를 제공합니다.

## 사용 전에 준비할 것

### 필수 도구

| 도구 | 사용하는 곳 |
|---|---|
| Git | 원격 문서 조회, 브랜치와 worktree 관리, 로컬 병합 |
| Bash | `scripts/*.sh` 실행 |
| `jq` | manifest와 레포 레지스트리 조회 |
| `gh` | docs 브랜치 push와 GitHub PR 생성 |
| `openssl` | workflow 상태 구간 식별자 생성 |
| Claude Code 또는 Codex CLI | 하네스 플러그인 실행 |

`gh auth status`로 GitHub 인증도 확인합니다. docs PR을 열려면 `team-minswon/docs`에 브랜치를
push하고 PR을 만들 권한이 필요합니다.

Linear 프로젝트나 이슈를 읽고 쓰는 단계에는 공식 Linear 플러그인 연결과 인증이 필요합니다.
인증되지 않은 상태에서는 문서 작성과 검토까지만 진행할 수 있으며 Linear 읽기·쓰기는
중단됩니다.

### 저장소 배치

하네스는 현재 개발 레포와 docs 레포를 함께 사용합니다. 가장 간단한 배치는 저장소들을 같은
상위 디렉터리에 두는 것입니다.

```text
HeyMoa/
├── docs/
├── heymoa-harness/
├── heymoa-server/
├── heymoa-web/
├── heymoa-ai/
├── heymoa-infra/
└── heymoa-ontology/
```

docs 레포가 형제 디렉터리에 없다면 `MOA_DOCS_ROOT`에 절대경로를 지정합니다.

```bash
export MOA_DOCS_ROOT=/absolute/path/to/docs
```

지정한 디렉터리의 `origin`이 `team-minswon/docs`가 아니면 하네스는 잘못된 문서를 읽는 것을
막기 위해 중단합니다.

## 설치

### 권장: 설치 위자드

하네스 저장소를 clone한 뒤 저장소 루트에서 다음 명령을 실행합니다.

```bash
./scripts/install.sh
```

위자드는 신규 팀원이 결정해야 하는 항목을 다음 순서로 하나씩 묻습니다.

1. `🤖 Agent 선택`에서 Claude Code, Codex, 둘 다 중 하나를 고릅니다.
2. `📦 설치 스코프`에서 `project`, `user`, `local` 중 하나를 고릅니다. 팀 레포에서는
   기본값인 `project`를 권장합니다.
3. `📁 저장소 위치`에서 HeyMoa 상위 경로와 docs 경로를 확인합니다. 기본값은 하네스의 상위
   디렉터리와 그 아래 `docs/`이므로 권장 배치라면 Enter만 누르면 됩니다.
4. `🔐 Supabase 설정`에서 env 파일 경로를 입력하거나 `paste`를 입력해 설정을 직접 붙여넣습니다.
5. `✅ 최종 확인`에서 적용할 설정을 미리 보고 승인합니다.
6. 위자드가 marketplace와 플러그인을 설치하고, 공통 launcher와 설정 파일을 만든 뒤
   Supabase 네 테이블에 실제로 접근할 수 있는지 검사합니다.

완료는 `✅`, 다시 확인할 항목은 `⚠️`, 설치를 중단하는 오류는 `❌`로 표시됩니다.

Supabase 입력은 다음 이름을 인식합니다. 프론트엔드 `.env`를 그대로 지정해도 HeyMoa 이름으로
정규화해 저장합니다.

| 저장할 값 | 인식하는 env 이름 |
|---|---|
| 프로젝트 URL | `MOA_SUPABASE_URL`, `SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_URL` |
| anon 키 | `MOA_SUPABASE_KEY`, `SUPABASE_ANON_KEY`, `NEXT_PUBLIC_SUPABASE_ANON_KEY` |
| 팀원 식별자 | `MOA_ACTOR`; 없으면 Git email, 그것도 없으면 `unknown` |

설치 결과는 다음 위치에 저장됩니다.

```text
~/.heymoa/
├── config          # HeyMoa 상위 경로와 docs 경로
├── credentials     # Supabase URL·anon 키·actor, 권한 600
├── bin/            # moa-setup, moa-transition 등 공통 CLI
└── workflow/       # 전송 전 spool과 전송 완료 기록
```

설정은 나중에 별도 CLI 위자드로 다시 열 수 있습니다. 기존 설치를 감지하면 기본적으로
marketplace, 플러그인, launcher를 건드리지 않고 설정 갱신 모드로 실행됩니다. workflow와
spool도 그대로 보존합니다.

```bash
$HOME/.heymoa/bin/moa-setup
$HOME/.heymoa/bin/moa-setup --show   # secret은 마스킹
$HOME/.heymoa/bin/moa-setup --check  # docs origin, launcher, Supabase 테이블 검사
```

Supabase 키만 교체할 때는 새 값만 env 파일에 적어 다음처럼 실행합니다. `--yes`를 함께 쓰는
설정 갱신에서는 `config`와 launcher를 다시 만들지 않고 `credentials`만 원자적으로 교체합니다.
env 파일에 없는 URL과 actor는 기존 값을 유지합니다.

```dotenv
SUPABASE_ANON_KEY=<rotated-legacy-anon-jwt>
```

```bash
$HOME/.heymoa/bin/moa-setup --env-file /secure/path/to/key-update.env --yes
```

경로까지 대화형으로 바꾸려면 옵션 없이 `moa-setup`을 실행합니다. 저장된 경로와 credentials가
기본값으로 표시되며, Enter를 누른 값은 유지됩니다.

플러그인 또는 launcher가 깨졌거나 Agent 설치 스코프를 다시 적용해야 할 때만 전체 재설치를
명시합니다.

```bash
$HOME/.heymoa/bin/moa-setup --reinstall
```

`--reinstall`은 Agent 선택부터 다시 진행하고 marketplace·플러그인·launcher를 갱신합니다.
입력 없는 전체 재설치에서는 최초 설치와 마찬가지로 `--agent`, `--root`, `--docs-root`, `--yes`를
함께 지정해야 합니다.

CI나 팀 온보딩 스크립트처럼 입력 없이 재현하려면 값을 옵션으로 줄 수 있습니다. secret 자체는
셸 history에 남지 않도록 `--env-file`로만 전달합니다.

```bash
./scripts/install.sh \
  --agent both \
  --claude-scope project \
  --root /absolute/path/to/HeyMoa \
  --docs-root /absolute/path/to/HeyMoa/docs \
  --env-file /secure/path/to/supabase.env \
  --yes
```

`--check`에서 테이블을 찾지 못하면 먼저 팀 공통 Supabase SQL Editor에
[`db/schema.sql`](db/schema.sql)을 적용한 뒤 다시 실행합니다. anon 키만으로는 새 테이블을
만들 수 없으므로 위자드는 스키마를 임의 생성하지 않습니다.

설치가 끝나면 Claude Code 또는 Codex 세션을 완전히 새로 시작합니다.

### 수동 설치: Claude Code

GitHub 저장소를 marketplace로 추가하고 플러그인을 설치합니다.

```bash
claude plugin marketplace add team-minswon/heymoa-harness
claude plugin install moa@heymoa --scope project
```

로컬에서 하네스를 개발 중이라면 저장소 경로를 marketplace로 추가할 수 있습니다.

```bash
claude plugin marketplace add /absolute/path/to/heymoa-harness
claude plugin install moa@heymoa --scope project
```

`--scope project`는 현재 프로젝트의 `.claude/settings.json`에 설치 상태를 공유합니다. 개인
환경에서만 쓰려면 `--scope user`, 저장소에 커밋하지 않는 로컬 설정으로 쓰려면
`--scope local`을 선택합니다.

설정 파일로 활성화하려면 기존 `.claude/settings.json`을 보존하면서 다음 키를 병합합니다.

```json
{
  "extraKnownMarketplaces": {
    "heymoa": {
      "source": {
        "source": "github",
        "repo": "team-minswon/heymoa-harness"
      }
    }
  },
  "enabledPlugins": {
    "moa@heymoa": true
  }
}
```

설치 후 새 Claude Code 세션을 시작합니다. `/moa:context`로 플러그인이 로드됐는지 확인합니다.

### 수동 설치: Codex

GitHub 저장소 또는 로컬 경로를 marketplace로 추가한 다음 플러그인을 설치합니다.

```bash
codex plugin marketplace add team-minswon/heymoa-harness
codex plugin add moa@heymoa
```

로컬 개발본을 사용할 때는 다음과 같이 등록합니다.

```bash
codex plugin marketplace add /absolute/path/to/heymoa-harness
codex plugin add moa@heymoa
```

설치 상태는 다음 명령으로 확인합니다.

```bash
codex plugin marketplace list
codex plugin list
```

현재 Codex CLI의 로컬 플러그인 설치는 user scope입니다. 설치하면 HeyMoa가 아닌 workspace에도
스킬과 hook이 노출될 수 있으므로 다른 조직의 저장소에서는 사용하지 않습니다.

Codex에서는 Claude Code용 `/moa:*` 슬래시 명령 대신 자연어로 작업을 요청합니다. 설치된
`moa:*` 스킬이 요청에 맞춰 선택됩니다.

```text
PRO-18의 PRD 작성을 시작해줘.
APP-321 이슈를 불러와 현재 단계와 다음 작업을 알려줘.
APP-321의 spec을 검토하고 구현 plan을 작성해줘.
저장된 workflow 상태별 시간과 토큰을 보여줘.
```

플러그인이나 hook을 설치하거나 갱신한 뒤에는 새 Codex 세션을 시작합니다.

Codex CLI에서는 `/plugins`로 marketplace별 플러그인을 살펴보고 설치·활성화 상태를 바꿀 수도
있습니다. 플러그인 설치 뒤 새 세션이 필요하다는 동작은
[OpenAI의 Plugins 문서](https://learn.chatgpt.com/docs/plugins)와
[plugin packaging 문서](https://developers.openai.com/plugins/build/plugins)에 설명돼 있습니다.

## 5분 안에 첫 실행

1. 개발 레포와 `docs`, `heymoa-harness`를 같은 `HeyMoa/` 아래에 둡니다.
2. `./scripts/install.sh`를 실행해 Agent, 경로, Supabase를 순서대로 설정합니다.
3. 새 세션을 개발 레포 루트에서 엽니다.
4. 아래 요청으로 레포 판정부터 확인합니다.

   Claude Code:

   ```text
   /moa:context
   ```

   Codex:

   ```text
   현재 레포에서 하네스가 인식한 레포, 브랜치, 검증 명령, docs 위치를 보여줘.
   ```

5. 할 일에 맞는 진입점을 하나 고릅니다.

   ```text
   새 프로젝트:  /moa:decide prd <주제>
   기존 프로젝트 PRD: /moa:prd PRO-18
   기존 이슈:     /moa:issue APP-321
   저장 계측:     /moa:metrics
   ```

6. Codex에서는 슬래시 명령 대신 같은 결과를 자연어로 요청합니다. 예를 들어
   `APP-321을 불러와 현재 단계와 다음 작업을 알려줘`라고 요청합니다.

하네스는 여러 단계를 한 번에 건너뛰지 않습니다. 현재 단계의 근거, 산출물, 승인 조건이
확인돼야 다음 skill로 넘어갑니다.

## 먼저 실행할 확인 명령

개발 레포에서 하네스가 인식한 현재 문맥을 확인합니다.

Claude Code:

```text
/moa:context
```

Codex:

```text
현재 레포에서 하네스가 인식한 브랜치, 검증 명령, docs 위치를 보여줘.
```

다음 항목이 실제 환경과 일치하는지 봅니다.

- 현재 레포와 브랜치
- integration branch
- Linear 팀과 레포 라벨
- APP 및 PRO 브랜치 규칙
- 구현 plan 저장 경로와 레포별 검증 명령
- docs 레포 경로와 읽을 원격 ref

판정 결과가 틀리면 임의로 계속하지 말고 [registry/repos.json](registry/repos.json)을
확인합니다. 레지스트리에 없는 레포에는 기본값을 추측해 적용하지 않습니다.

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
| `/moa:spec APP-N` | 설계 결정 확인 뒤 | docs 레포의 이슈별 `spec.md` PR |
| `/moa:plan APP-N` | spec PR의 main 병합 뒤 | 개발 레포의 구현 `plan.md` |
| `/moa:merge <source-worktree>` | APP 또는 PRO 작업을 합칠 때 | rebase, 검증, 규칙에 맞는 로컬 병합 |
| `/moa:metrics` | workflow 비용 확인 | 상태별 시간과 토큰 사용량 |

명령은 Claude Code의 얇은 진입점입니다. 실제 판단 절차와 양식은 [skills](skills/)와 각
스킬의 `references/`에 있습니다.

## Claude Code와 Codex 요청 대응표

Codex는 `commands/`의 Claude 전용 슬래시 명령을 직접 실행하지 않습니다. 아래처럼 결과를
자연어로 요청하면 설치된 `moa:*` skill이 설명과 현재 문맥을 기준으로 선택됩니다. 자동 선택이
애매하면 `moa:<skill-name>`을 명시합니다.

| Claude Code | Codex에서 요청하는 예 | 실행되는 주요 skill |
|---|---|---|
| `/moa:context` | `현재 레포 문맥과 docs ref를 확인해줘` | 스크립트 직접 실행 |
| `/moa:decide prd 알림 센터` | `알림 센터 PRD 전 결정을 moa:clarifying-decisions로 확인해줘` | `clarifying-decisions` |
| `/moa:prd PRO-18` | `PRO-18 PRD를 작성해줘` | `writing-a-prd` |
| `/moa:project-docs PRO-18` | `PRO-18에 필요한 프로젝트 공통 문서만 작성해줘` | `writing-project-docs` |
| `/moa:draft-issues PRO-18` | `PRO-18 구현 이슈 초안과 의존 관계를 작성해줘` | `drafting-project-issues` |
| `/moa:project PRO-18` | `검토된 PRO-18을 Linear에 발행할 대상을 미리 보여줘` | `opening-a-project` |
| `/moa:issue APP-321` | `APP-321을 불러와 현재 단계와 다음 작업을 알려줘` | `picking-up-an-issue` |
| `/moa:split APP-321` | `APP-321을 한 PR 단위의 하위 이슈로 나눠줘` | `decomposing-issues` |
| `/moa:decide spec APP-321` | `APP-321 spec 전 설계 결정을 확인해줘` | `clarifying-decisions` |
| `/moa:spec APP-321` | `APP-321의 spec을 작성하고 docs PR을 열어줘` | `writing-a-spec` |
| `/moa:plan APP-321` | `APP-321 spec을 검토하고 구현 plan을 작성해줘` | `writing-a-plan` |
| `/moa:metrics` | `저장된 workflow 상태별 시간과 토큰을 보여줘` | 상태 스크립트 직접 실행 |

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
| `opening-a-project` | 위 docs PR이 `origin/main`에 병합됐을 때 | 미리보기와 승인 뒤 Linear 프로젝트·APP 이슈 생성, 관계 검증, issue-map PR | main 미병합, 중복 프로젝트, 사용자 발행 승인 없음 |
| `picking-up-an-issue` | `APP-N` 작업을 시작·재개하거나 다음 단계를 판정할 때 | Linear 관계·댓글, PRD, spec, plan, blocker를 읽은 브리핑. 읽기 전용 | 이슈를 식별할 수 없거나 blocker가 남음 |
| `decomposing-issues` | 한 이슈가 여러 레포·PR·독립 변경을 섞을 때 | 승인된 범위를 하위 Linear 이슈로 만들고 차단 관계 검증 | 중복 이슈, 분할 필요 없음, 분할 승인 없음 |
| `writing-a-spec` | 이슈 요구는 정해졌지만 구현 설계가 열려 있을 때 | 전용 docs worktree의 `spec/APP-N/spec.md`, 필요시 보조 스키마, docs PR과 결정 요약 | 설계 결정 미확정, 근거 문서 누락, 쓰기 범위 밖 변경 |
| `writing-a-plan` | 병합된 spec을 현재 개발 레포에서 구현 순서로 바꿀 때 | 레지스트리가 정한 `docs/issues/APP-N-<slug>/plan.md` | spec 없음, spec과 코드 불일치, 열린 설계 결정 존재 |
| `writing-an-issue` | 프로젝트 발행이나 이슈 분할이 Linear 이슈를 만들거나 고칠 때 내부 호출 | 제목·본문·필드·관계·중복 확인을 공통 규칙으로 적용 | 독립 진입점이 아님. 중복이면 기존 이슈를 보완 |
| `transitioning-workflow-state` | 단계형 작업을 실제 시작하거나 다음 단계로 바꾸기 직전 | `state`와 `scope`를 로컬 spool에 기록하고 전환 | 단순 질의·읽기 작업에는 사용하지 않음 |

### 스킬을 직접 지정하는 법

Claude Code에서는 대응하는 `/moa:*` 명령을 쓰는 것이 가장 간단합니다. Codex에서는 일반
요청으로 자동 선택시키거나, 선택이 중요한 경우 다음처럼 이름을 명시합니다.

```text
moa:picking-up-an-issue를 사용해서 APP-321을 읽기 전용으로 브리핑해줘.
moa:writing-a-plan을 사용해서 APP-321의 병합된 spec과 현재 코드를 대조해줘.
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
| [`rules/writing-style.md`](rules/writing-style.md) | PRD, 프로젝트 문서, 이슈, spec, plan | 대상·행동·경로·정본·검증 기준을 구체적으로 씀. 참고 자료의 구조를 복사하거나 링크로 설명을 대신하지 않음 |

### skill별 핵심 룰

- 의사결정은 코드와 docs에서 확인 가능한 내용을 먼저 조사하고, 관련 질문을 짧은 라운드로
  묶으며 추천안과 근거를 같이 제시합니다.
- PRD는 제품 근거, 범위, 제외 범위, 성공 기준, 영향 레포를 확인한 뒤 작성하며 PR 생성이나
  Linear 발행까지 진행하지 않습니다.
- 프로젝트 공통 문서는 여러 이슈가 함께 참고하는 내용만 분리합니다. 빈 문서, PRD 반복,
  이슈 하나만의 설계를 만들지 않습니다.
- 이슈 초안은 한 레포·한 PR·한 리뷰·한 되돌림 단위로 나누고 `PRO-N-Ixx`를 사용합니다.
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

## 사용 흐름 1: 새 프로젝트를 기획할 때

아래 예시는 “모임 초대 링크”라는 새 기능을 프로젝트로 여는 흐름입니다. 각 단계는 별도
세션으로 진행할 수 있으며, 이전 단계의 인계 내용을 다음 단계가 확인합니다.

### 1. 제품 결정을 확인합니다

```text
/moa:decide prd 모임 초대 링크
```

하네스는 기존 제품 문서와 관련 근거를 먼저 찾고, 범위·사용자·성공 기준·제약·위험을 짧은
질문 단위로 확인합니다. 새 주제는 PRO 번호를 확정하기 전까지
`PRD-<영문-slug>`를 임시 scope로 사용합니다.

결정 요약을 검토해 승인하면 다음 프로젝트 번호와 다음 세션에서 사용할 요청을 안내합니다.
결정되지 않은 항목이 남은 상태에서 PRD 작성으로 넘어가지 않습니다.

### 2. PRD를 작성합니다

```text
/moa:prd 모임 초대 링크
```

기존 프로젝트를 수정하는 경우에는 주제 대신 번호를 넘깁니다.

```text
/moa:prd PRO-18
```

새 프로젝트 번호는 docs의 기존 `PRO-N` 목록 다음 번호를 사용하며 빈 번호를 재사용하지
않습니다. 결과는 `projects/PRO-18-모임-초대-링크/prd.md`에 작성되고 전용 docs 브랜치의
checkpoint commit으로 남습니다. 이 시점에는 Linear 프로젝트를 만들지 않습니다.

### 3. 필요한 프로젝트 공통 문서만 작성합니다

```text
/moa:project-docs PRO-18
```

하네스는 PRD를 기준으로 아키텍처, 계약, 데이터 흐름, ERD, 보안, 운영, 관측성, QA,
rollout 문서가 실제로 필요한지 먼저 선택합니다. 모든 문서를 기계적으로 만들지 않습니다.
선택된 문서는 PRD와 같은 프로젝트 폴더와 docs 브랜치에 추가되고 checkpoint로 남습니다.

### 4. 구현 이슈 초안을 만듭니다

```text
/moa:draft-issues PRO-18
```

구현 범위를 레포 단위의 `PRO-18-Ixx` 초안으로 나누고 선행·차단 관계를 Mermaid 의존
관계도로 작성합니다. 이 식별자는 검토용 초안 번호이며 아직 Linear의 `APP-N`이 아닙니다.

PRD, 프로젝트 공통 문서, 이슈 초안을 포함한 docs PR이 열리면 사람이 전체 내용을 검토하고
`main`에 병합합니다. 이 병합은 필수 승인 지점입니다.

### 5. 검토된 초안을 Linear에 발행합니다

docs PR이 `main`에 병합된 것을 확인한 뒤 실행합니다.

```text
/moa:project PRO-18
```

하네스는 생성할 Linear 프로젝트, 이슈, 레포 라벨, 부모·자식 관계와 선행 관계를 먼저
보여줍니다. 사용자가 명시적으로 승인한 뒤에만 Linear에 씁니다. 발행 후 생성 대상을 다시
읽어 필드와 관계를 검증하고, `PRO-18-Ixx`와 실제 `APP-N` 대응표를 docs PR로 남깁니다.

## 사용 흐름 2: 기존 APP 이슈를 구현할 때

### 1. 현재 단계를 브리핑받습니다

```text
/moa:issue APP-321
```

APP 번호를 생략하면 현재 브랜치명에서 번호를 찾습니다. 예를 들어
`feat/app-321/invite-link`에서는 `APP-321`을 찾을 수 있습니다. 브랜치에도 번호가 없으면
현재 레포의 Linear 라벨과 담당자 기준으로 후보를 찾고, 하나로 정할 수 없을 때 묻습니다.

브리핑에는 이슈 상태와 관계, blocker, 연결된 PRD와 프로젝트 문서, spec과 plan의 존재 여부,
docs 기준 SHA, 현재 단계의 다음 작업이 포함됩니다. `/moa:issue`는 읽기 전용이며 이슈나 문서를
수정하지 않습니다.

### 2. 필요하면 이슈를 분리합니다

```text
/moa:split APP-321
```

한 이슈가 둘 이상의 레포에 걸리거나 서로 독립적인 변경을 섞거나 한 PR로 검토하기 어려울 때
사용합니다. 기존 이슈와 댓글까지 검색해 중복을 확인한 뒤 하위 이슈와 선행 관계를 만듭니다.

### 3. 설계 결정을 확인합니다

```text
/moa:decide spec APP-321
```

요구사항은 결정됐지만 API, 데이터 흐름, 오류 처리, 호환성 같은 구현 설계가 열려 있을 때
사용합니다. 하네스가 근거와 현재 코드를 조사한 뒤 선택지와 장단점을 제시하며, 사용자 확인을
받은 결정만 spec 단계로 넘깁니다.

### 4. spec을 작성하고 리뷰받습니다

```text
/moa:spec APP-321
```

spec은 `projects/PRO-18-모임-초대-링크/spec/APP-321/spec.md`와 같은 위치에 작성됩니다.
하네스는 공유 docs checkout을 바꾸지 않고 `docs/app-321/<slug>` 브랜치용 worktree를
준비합니다. 작성 후 PR을 열고, spec이 `main`에 병합될 때까지 plan 단계로 넘어가지 않습니다.

### 5. 개발 레포에 구현 계획을 작성합니다

spec PR이 docs `main`에 병합된 뒤 실제 구현 대상 레포에서 실행합니다.

```text
/moa:plan APP-321
```

하네스는 병합된 spec, 관련 계약, 현재 코드를 검토하고
`docs/issues/APP-321-<slug>/plan.md`에 계획을 씁니다. 계획에는 구현 순서, 변경 파일, 검증
명령과 완료 기준이 포함됩니다. spec이 없거나 아직 병합되지 않았다면 plan을 작성하지 않습니다.

### 6. 개발 레포의 규칙으로 구현합니다

plan이 준비되면 해당 개발 레포의 `AGENTS.md`를 따라 구현과 리뷰를 진행합니다. 레포마다 검증
명령, 브랜치 계층, PR 사용 여부가 다르므로 레지스트리 값을 임의로 바꾸지 않습니다.

## 문서 저장과 안전 경계

### docs는 원격 ref에서 읽습니다

하네스는 공유 docs checkout의 현재 브랜치를 읽지 않습니다. 읽기 전에 `origin`을 fetch하고,
경로별로 [registry/repos.json](registry/repos.json)에 지정된 ref를 선택합니다. 읽은 ref와
SHA는 `docs origin/main @ a1b2c3d`처럼 표시됩니다.

### docs 쓰기는 `projects/`로 제한합니다

하네스가 docs 레포에서 쓸 수 있는 경로는 `projects/`뿐입니다. `product/`, `architecture/`,
`contracts/`, `adr/`는 읽기 전용입니다. 문서 작성은 전용 worktree에서 이루어지며, 커밋 전에
변경 파일을 검사해 허용 범위 밖의 파일이 있으면 staging을 취소하고 중단합니다.

### 주요 승인 지점

하네스는 다음 작업을 자동으로 통과시키지 않습니다.

1. 제품 및 설계 결정 요약에 대한 사용자 확인
2. PRD와 프로젝트 문서가 포함된 docs PR 리뷰 및 `main` 병합
3. Linear 프로젝트·이슈 발행 직전의 명시적 승인
4. 이슈별 spec PR 리뷰 및 `main` 병합
5. 충돌, 검증 실패 또는 정본 불일치에 대한 사람의 판단

확인하지 못한 APP 번호, 수치, 계약 상태 또는 문서 경로를 추측해 채우지 않습니다.

## 개발 브랜치와 worktree 병합

`heymoa-server`, `heymoa-web`, `heymoa-ai`는 기본적으로 다음 계층을 사용합니다.

```text
dev
└── pro-18/<project-slug>
    └── feat/app-321/<issue-slug>
```

- APP 브랜치는 PRO 브랜치에 squash merge합니다.
- PRO 브랜치는 integration branch에 rebase 후 fast-forward합니다.
- `heymoa-ai`의 하위 이슈는 부모 이슈 브랜치를 대상으로 삼을 수 있습니다.
- infra, ontology, harness 등은 레지스트리의 기존 브랜치 정책을 따릅니다.

병합은 **target worktree에서** source worktree 경로를 넘겨 실행합니다.

```text
/moa:merge /absolute/path/to/source-worktree
```

또는 스크립트를 직접 실행합니다.

```bash
/absolute/path/to/heymoa-harness/scripts/merge-worktree.sh \
  /absolute/path/to/source-worktree
```

스크립트는 두 worktree가 서로 다르면서 같은 Git 저장소인지, 양쪽이 깨끗한지 확인합니다.
source를 target 위로 rebase하고 레지스트리의 전체 `verify` 명령을 실행한 뒤, APP → PRO이면
squash commit 하나를 만들고 PRO → integration이면 `--ff-only`로 병합합니다. 충돌이나 검증
실패가 발생하면 병합하지 않습니다.

## workflow 상태와 로컬 spool

단계형 작업을 시작하거나 PRD, spec, plan, 구현, 테스트, 리뷰 등 다음 단계로 넘어갈 때
하네스는 `state`와 `scope`를 전환합니다. 단순 질의와 읽기 작업은 계측하지 않습니다.

```bash
$HOME/.heymoa/bin/moa-transition start \
  --state writing-a-plan \
  --scope APP-321
```

같은 state와 scope를 다시 시작하면 새 구간을 만들지 않고 `재개`로 처리합니다. 다른 상태를
시작하면 이전 구간을 `outcome=transitioned`로 닫고, 세션이 끝나면 마지막 구간을
`outcome=session-ended`로 닫습니다.

### hook이 자동으로 하는 일

Claude Code와 Codex manifest는 다음 네 이벤트를 등록합니다.

| 이벤트 | 처리 |
|---|---|
| `SessionStart` | 세션 ID·runtime·transcript·cwd를 저장하고 공통 launcher를 등록하며 밀린 spool 전송을 시도 |
| `SessionEnd` | 활성 상태 구간과 session 종료 시각을 저장 |
| `SubagentStart` | `agent_id`, `agent_type`, `turn_id`, 부모 `interval_id`를 열린 상태로 저장 |
| `SubagentStop` | 서브에이전트 시간·토큰을 계산해 `interval_subagent` 행으로 저장 |

Codex의 `SessionEnd` timeout은 실제 런타임 상한에 맞춰 3초이고, 나머지 Codex
Subagent hook은 10초입니다. Claude hook은 모두 5초입니다. hook 전송이 실패해도 에이전트의
본 작업을 막지 않도록 계측 전송 함수는 실패를 로컬 spool에 남기고 0으로 끝납니다.

### 로컬 파일 구조

```text
~/.heymoa/
├── credentials                 Supabase URL·키·actor. 직접 배포하며 Git에 넣지 않음
├── bin/
│   ├── moa-transition          설치된 plugin script를 가리키는 launcher
│   ├── moa-docs-read
│   ├── moa-docs-commit
│   ├── moa-repo-context
│   └── moa-merge-worktree
├── moa -> <설치된 plugin root>  공용 skill·rule을 찾는 링크
└── workflow/
    ├── spool.jsonl              아직 Supabase에 보내지 못한 행
    ├── sent.jsonl               전송 완료 후 metrics용으로 보존한 행
    ├── measurements.tsv.migrated 과거 TSV를 1회 이관했다는 표시
    └── <run-key>/
        ├── session.json         현재 세션과 transcript 정보
        ├── active.json          현재 상태, 시작 시각, 토큰 기준값
        └── subagents/*.json     아직 끝나지 않은 서브에이전트 상태
```

`run-key`는 `MOA_WORKFLOW_KEY` → `CLAUDE_CODE_SESSION_ID` → `CODEX_SESSION_ID` → 현재 경로
checksum 순으로 선택합니다. 따라서 같은 디렉터리에서 Claude Code와 Codex를 함께 실행해도
세션 ID가 있으면 상태 파일을 서로 덮어쓰지 않습니다.

`spool.jsonl`의 한 줄은 다음 형태입니다.

```json
{"table":"interval","row":{"interval_id":"…","state":"writing-a-plan","scope":"APP-321"}}
```

전송 전에 테이블별 primary key가 같은 행을 하나로 합칩니다. session 시작·종료처럼 같은 키가
두 번 기록돼도 한 번의 PostgREST upsert 요청에 중복 primary key가 들어가지 않습니다.

### 기록하는 값

| 구분 | 주요 값 |
|---|---|
| session | runtime, actor, repo, branch, harness revision, 시작·종료 시각 |
| interval | state, scope, 순서, 시간, outcome, model, effort, 입력·출력·cache 토큰, denial·hook error, enrichment 상태 |
| interval skill | Claude transcript의 `attributionSkill`, plugin, turn 수 |
| interval subagent | agent·turn·부모 interval ID, agent type, 시간과 토큰 |

Codex transcript에 skill attribution이 없으면 `interval_skill`을 만들지 않고 interval의
`enrichment`를 `none`으로 둡니다. transcript가 없으면 `failed`, model이나 effort 일부만
찾으면 `partial`, Claude에서 둘 다 찾으면 `ok`입니다. state·scope·시간은 enrichment 실패와
무관하게 유효합니다.

### 로컬 조회와 수동 전송

Claude Code:

```text
/moa:metrics
```

직접 실행 또는 Codex:

```bash
$HOME/.heymoa/bin/moa-transition status
$HOME/.heymoa/bin/moa-transition metrics
$HOME/.heymoa/bin/moa-transition flush
```

`metrics`는 `sent.jsonl`과 `spool.jsonl`의 interval을 합쳐 state, scope, seconds, input,
output, started_at 순으로 보여줍니다. 아직 닫힌 구간이 없으면 종료 코드 5입니다. `flush`는
전송을 시도한 뒤 남은 spool 줄 수를 출력합니다.

이 지표는 완료율이나 개인 성과가 아니라 어느 workflow 단계의 문맥과 절차를 줄일지 찾는
용도로만 사용합니다.

## 팀 공통 Supabase 설정

### 1. 스키마를 적용합니다

팀 공통 Supabase 프로젝트의 SQL Editor에서 [`db/schema.sql`](db/schema.sql)을 한 번
실행합니다. 다음 네 테이블과 `anon` 역할의 insert/select/update RLS policy가 만들어집니다.

| 테이블 | primary key | 용도 |
|---|---|---|
| `session` | `session_id` | 에이전트 세션과 작업 위치 |
| `interval` | `interval_id` | workflow 상태별 시간·토큰·결과 |
| `interval_skill` | `(interval_id, skill)` | Claude skill attribution |
| `interval_subagent` | `agent_id` | 부모 상태에 연결된 서브에이전트 구간 |

외래키는 의도적으로 두지 않습니다. spool은 테이블별로 전송되므로 부모 interval보다 skill이나
subagent 행이 먼저 도착해도 적재할 수 있어야 합니다. 이 프로젝트는 소수 내부 팀의 활용성을
우선해 anon 역할의 읽기·쓰기를 허용합니다. 외부 공개 프로젝트나 신뢰하지 않는 클라이언트에
같은 policy를 복사하지 않습니다.

### 2. 팀원별 credentials를 만듭니다

현재 전송 스크립트는 `apikey`와 `Authorization: Bearer`에 같은 값을 보냅니다. 따라서
`MOA_SUPABASE_KEY`에는 현재 **Legacy API Keys의 `anon` JWT 키**를 사용해야 합니다.
`sb_publishable_...` 키는 JWT가 아니므로 현재 구현에서 `Invalid JWT`가 날 수 있습니다.
`service_role` 또는 `sb_secret_...` 키는 RLS를 우회하므로 배포하지 않습니다. Supabase의
[API key 문서](https://supabase.com/docs/guides/getting-started/api-keys)도 publishable key를
Bearer JWT로 보내지 않도록 구분합니다.

권장 방식은 설치 위자드에서 env 파일 경로를 주거나 `paste`로 붙여넣는 것입니다.

```bash
$HOME/.heymoa/bin/moa-setup
```

수동으로 설정할 때만 각 팀원의 `~/.heymoa/credentials`에 따옴표 없이 적습니다.

```dotenv
MOA_SUPABASE_URL=https://<project-ref>.supabase.co
MOA_SUPABASE_KEY=<legacy-anon-jwt>
MOA_ACTOR=<팀에서 합의한 표시 이름 또는 이메일>
```

```bash
chmod 600 "$HOME/.heymoa/credentials"
```

파일 대신 같은 이름의 환경 변수를 주입할 수도 있습니다. 환경 변수가 모두 있으면 credentials
파일보다 우선합니다. 다른 위치의 파일을 쓸 때는 `MOA_SUPABASE_ENDPOINT`에 경로를 지정합니다.

### 3. 연결을 확인합니다

새 Claude Code 또는 Codex 세션을 열고 상태를 두 번 전환해 첫 구간을 닫습니다.

```bash
$HOME/.heymoa/bin/moa-transition start --state smoke-start --scope HARNESS-SMOKE
$HOME/.heymoa/bin/moa-transition start --state smoke-end --scope HARNESS-SMOKE
$HOME/.heymoa/bin/moa-transition flush
```

`spool: 0`이면 로컬 대기 행이 모두 처리됐다는 뜻입니다. Supabase SQL Editor에서는 다음처럼
확인합니다.

```sql
select actor, runtime, repo, branch, started_at, ended_at
from session
order by ingested_at desc
limit 20;

select state, scope, seconds, input, output, cached, enrichment, started_at
from interval
order by started_at desc
limit 50;

select i.state, i.scope, s.skill, s.turns
from interval_skill s
join interval i using (interval_id)
order by i.started_at desc;

select i.state, i.scope, a.agent_type, a.seconds, a.input, a.output
from interval_subagent a
left join interval i using (interval_id)
order by a.started_at desc;
```

### 실패와 재전송

- 자격증명이 없거나 Supabase가 응답하지 않으면 행은 `spool.jsonl`에 남고 본 작업은 계속됩니다.
- 성공한 테이블의 줄만 `sent.jsonl`로 옮깁니다. 일부 테이블만 실패하면 실패한 테이블만 다음
  `SessionStart`, 상태 전환 또는 `flush`에서 다시 보냅니다.
- 요청은 primary key 기준 upsert이므로 같은 spool을 다시 보내도 행 수가 계속 늘지 않습니다.
- `spool: N`이 계속 줄지 않으면 URL, legacy anon 키, SQL 적용 여부와 RLS policy를 확인합니다.
- `sent.jsonl`은 metrics를 위해 유지됩니다. 삭제하면 이미 보낸 로컬 구간이 `/moa:metrics`에서
  보이지 않습니다.
- 과거 `measurements.tsv`가 있으면 첫 SessionStart에 JSONL interval로 이관하고 원본을
  `measurements.tsv.migrated`로 바꿉니다.

현재 shell 전송은 실패를 에이전트 작업의 실패로 만들지 않기 위해 HTTP 본문을 출력하지
않습니다. 원격 원인 분석이 필요하면 credentials를 노출하지 말고 Supabase API logs와 로컬
spool의 `table`·`row` 구조를 확인합니다.

## 직접 실행할 수 있는 스크립트

설치 위자드와 SessionStart hook은 설치된 plugin을 가리키는 `$HOME/.heymoa/moa`와 아래
`moa-*` launcher를 등록합니다. plugin cache의 버전별 절대경로 대신 launcher를 사용하면
업데이트 뒤에도 같은 명령을 쓸 수 있습니다.

| launcher / script | 주요 사용법 | 역할 |
|---|---|---|
| `moa-setup` / `scripts/install.sh` | 대화형 실행, `--show`, `--check`, `--reinstall` | 최초 설치, 설정만 갱신, 명시적 플러그인 재설치를 구분해 실행 |
| `moa-repo-context` / `scripts/repo-context.sh` | `moa-repo-context [MOA_VERIFY]` | remote로 현재 레포를 판정하고 레지스트리 설정 전체 또는 한 필드를 출력 |
| `moa-docs-read` / `scripts/docs-read.sh` | `--sha`, `--ls`, `--cat`, `--project`, `--prd`, `--spec`, `--spec-path`, `--ref` | docs를 fetch한 원격 ref에서 읽고 provenance를 stderr에 출력 |
| `moa-docs-commit` / `scripts/docs-commit.sh` | `--prepare`, `--checkpoint`, `--finish`, `--abort`와 `--branch` | 격리 docs worktree 준비, 허용 경로 검사, checkpoint, push와 PR 생성 |
| `moa-merge-worktree` / `scripts/merge-worktree.sh` | `<source-worktree>` | target에서 source를 rebase·검증하고 APP→PRO 또는 PRO→integration 규칙대로 병합 |
| `moa-transition` / `scripts/transition.sh` | `start`, `status`, `metrics`, `flush` | workflow 상태와 spool 관리 |
| `scripts/telemetry.sh` | 직접 실행하지 않음 | `transition.sh`가 source하는 JSONL 적재·enrichment·Supabase 전송 모듈 |
| `scripts/selfcheck.sh` | 인자 없음 | manifest, shell, docs 경계, 레포 판정, merge, 계측 회귀 검사 |

### 주요 종료 코드

| 코드 | 의미 | 대표 복구 |
|---|---|---|
| `0` | 정상 또는 계측 전송을 건너뜀 | 없음 |
| `1` | `selfcheck.sh`에서 하나 이상 실패 | 출력된 ❌ 항목을 수정하고 전체 재실행 |
| `2` | 인자·필수 도구·상태 이름 문제 | usage와 `jq`, `openssl` 설치 확인 |
| `3` | 현재 레포가 레지스트리에 없음 | `registry/repos.json`에 사실을 확인해 등록 |
| `4` | docs 레포를 찾지 못함 | 형제 경로 또는 `MOA_DOCS_ROOT`, docs origin 확인 |
| `5` | 요청 문서·ref·저장 계측 없음 | 이전 단계가 병합·저장됐는지 확인. 빈 값으로 계속하지 않음 |
| `6` | docs 쓰기 경계 위반 | `projects/` 밖 변경을 별도 정본 PR로 분리 |
| `7` | docs worktree·Git·PR 처리 실패 | 남긴 worktree에서 변경과 충돌을 확인한 뒤 재개 |

### 환경 변수

| 변수 | 기본값·용도 |
|---|---|
| `MOA_DOCS_ROOT` | 자동 탐색 대신 사용할 docs 레포 절대경로 |
| `MOA_WORKFLOW_DIR` | workflow store 자체를 바꿈. 테스트 격리에 유용 |
| `MOA_METRICS_DIR` | 기본 `$HOME/.heymoa`; workflow와 launcher의 상위 경로 |
| `MOA_WORKFLOW_KEY` | 세션 환경 변수보다 우선하는 run key. 테스트나 명시적 다중 실행에 사용 |
| `MOA_CONFIG_DIR` | 기본 `$HOME/.heymoa`; 위자드 설정·credentials·launcher 상위 경로 |
| `MOA_CONFIG_ENDPOINT` | 기본 `$HOME/.heymoa/config`; 저장된 docs 경로 설정 파일 override |
| `MOA_LAUNCHER_DIR` | 기본 `$HOME/.heymoa/bin`; 공통 `moa-*` launcher 위치 |
| `MOA_INSTALL_ROOT` | 기본 launcher 상위 경로; `moa` plugin symlink 위치 |
| `MOA_SUPABASE_URL` | Supabase 프로젝트 URL |
| `MOA_SUPABASE_KEY` | 현재 구현에서는 legacy anon JWT |
| `MOA_SUPABASE_ENDPOINT` | 기본 `$HOME/.heymoa/credentials`; credentials 파일 경로 override |
| `MOA_ACTOR` | session 행에 저장할 팀원 식별 문자열. 없으면 `git config user.email` 사용 |

환경 변수를 영구 설정하기 전에 테스트 명령에서 한 번만 주입해 동작을 확인합니다.
`MOA_WORKFLOW_DIR`와 `MOA_WORKFLOW_KEY`는 실제 팀 계측과 분리된 selfcheck·smoke test에 특히
유용합니다.

## 레포별 차이

정확한 값의 정본은 항상 [registry/repos.json](registry/repos.json)입니다.

| 레포 | integration branch | 검증과 운영 시 주의점 |
|---|---|---|
| `heymoa-server` | `dev` | `./gradlew spotlessCheck build`; 계약 생성 작업 규칙 확인 |
| `heymoa-web` | `dev` | `pnpm test:run && pnpm verify`; GitHub PR·CI 없이 로컬 병합·검증 |
| `heymoa-ai` | `dev` | Ruff, mypy, import-linter, pytest; 유료 eval이 섞이지 않도록 옵션 주의 |
| `heymoa-infra` | `main` | Terraform format·validate; Linear 라벨 없음 |
| `heymoa-ontology` | `main` | 현재 등록된 검증 명령과 Linear 라벨 없음 |
| `heymoa-harness` | `main` | `scripts/selfcheck.sh` |
| `docs` | `main` | plan을 쓰지 않으며 하네스는 `projects/`만 수정 |

## 자주 발생하는 문제

### `docs 레포를 못 찾았습니다`

`team-minswon/docs`가 개발 레포의 형제 디렉터리에 있는지 확인합니다. 다른 위치라면
`MOA_DOCS_ROOT`를 절대경로로 지정하고, docs 레포의 `origin` URL도 확인합니다.

### `레지스트리에 '<repo>'가 없습니다`

하네스는 모르는 레포에 기본 브랜치나 Linear 라벨을 추측하지 않습니다.
[rules/repo-registry.md](rules/repo-registry.md)의 필드를 확인해 레포를 등록하고 자체 검사를
실행합니다.

### APP 번호를 찾지 못합니다

명령에 `APP-N`을 명시하거나 브랜치 이름에 `app-N`을 포함합니다. 번호를 생략했고 브랜치에도
힌트가 없으면 하네스는 Linear 후보를 조회한 뒤 하나로 정할 수 없을 때 질문합니다.

### spec 또는 PRD가 없다고 나옵니다

해당 문서가 원격 정본 ref에 병합됐는지 확인합니다. spec PR이 열려 있기만 하고 `main`에
병합되지 않았다면 `/moa:plan`은 정상적으로 중단합니다.

### docs worktree가 이미 남아 있습니다

이전 실행이 중단되었을 수 있습니다. 오류에 표시된 worktree의 변경 내용을 먼저 확인합니다.
필요한 변경을 보존하거나 정리한 뒤 `docs-commit.sh --abort --branch <브랜치>`를 사용합니다.
`--abort`는 해당 worktree와 로컬 브랜치를 강제로 지우므로 확인 전에 실행하지 않습니다.

### Linear 읽기 또는 발행이 중단됩니다

공식 Linear 플러그인의 연결 상태와 workspace 권한을 확인합니다. 미리보기 단계에서 멈췄다면
발행 승인을 명시했는지도 확인합니다.

### 명령이나 hook 변경이 반영되지 않습니다

플러그인 설치본이나 marketplace를 갱신한 다음 Claude Code 또는 Codex 세션을 완전히 새로
시작합니다. hook과 스킬은 세션 시작 시 로드됩니다.

```bash
# Claude Code
claude plugin update moa@heymoa --scope project

# Codex: marketplace snapshot 갱신 후 /plugins에서 moa를 다시 설치·활성화
codex plugin marketplace upgrade heymoa
codex
# Codex 안에서 /plugins
```

로컬 marketplace를 쓰는 경우 source 디렉터리가 현재 checkout을 가리키는지도
`claude plugin list`, `codex plugin marketplace list`, `codex plugin list`로 확인합니다.

### `flush` 뒤에도 `spool`이 줄지 않습니다

- `$HOME/.heymoa/credentials`가 `KEY=value` 형식이며 따옴표나 공백이 없는지 확인합니다.
- 현재 구현에는 `sb_publishable_...`가 아니라 legacy anon JWT가 필요합니다.
- `db/schema.sql`의 네 테이블과 insert/select/update policy가 모두 적용됐는지 확인합니다.
- `MOA_SUPABASE_URL`이 `/rest/v1` 없이 프로젝트 루트 URL인지 확인합니다.
- Supabase API logs에서 `Invalid JWT`, RLS, 테이블 없음 오류를 확인합니다.
- 원인을 고친 뒤 `moa-transition flush`를 다시 실행합니다. spool 파일을 수동으로 지우지
  않습니다.

### `metrics`가 종료 코드 5로 끝납니다

아직 닫힌 interval이 없다는 뜻입니다. 상태 하나를 시작한 뒤 다른 상태로 전환하거나 세션을
정상 종료하고 다시 조회합니다. session 행만 존재하는 것은 오류가 아닙니다.

### worktree 병합이 실패합니다

- source와 target에 커밋하지 않은 변경이 없는지 확인합니다.
- APP 브랜치의 target이 올바른 `pro-N/*`인지 확인합니다.
- PRO 브랜치의 target이 레지스트리의 integration branch인지 확인합니다.
- rebase 충돌을 source worktree에서 해결합니다.
- 레지스트리의 전체 검증 명령을 직접 실행해 실패 원인을 확인합니다.

## 하네스를 수정하는 개발자 안내

### 디렉터리 구조

| 경로 | 책임 |
|---|---|
| `commands/` | Claude Code의 `/moa:*` 진입 명령 |
| `skills/` | 단계별 판단, 절차, 규칙과 산출물 양식 |
| `rules/` | 여러 스킬이 공유하는 docs·레포·문체 경계 |
| `hooks/claude-hooks.json` | Claude Code 세션·서브에이전트 시작과 종료 계측 |
| `hooks/codex-hooks.json` | Codex 세션·서브에이전트 시작과 종료 계측 |
| `scripts/` | docs 접근, 레포 판정, 상태·spool 기록, Supabase 전송, 병합, 자체 검증 |
| `db/schema.sql` | 팀 공통 Supabase의 네 계측 테이블과 RLS policy |
| `registry/repos.json` | HeyMoa 레포별 실행 설정의 정본 |
| `.claude-plugin/` | Claude Code 플러그인과 marketplace manifest |
| `.codex-plugin/` | Codex 플러그인 manifest |

최상위 `templates/`는 두지 않습니다. 양식은 실제로 사용하는 스킬의 `references/`에 둡니다.

### 변경 원칙

- 레포별 사실은 `registry/repos.json`에서만 관리하고 문서나 스킬에 사본을 만들지 않습니다.
- 공용 `skills/`와 `rules/`에는 Claude Code 전용 환경 변수나 경로를 넣지 않습니다.
- Claude Code와 Codex hook은 각각의 manifest가 명시한 파일을 사용합니다.
- docs 경계나 실행 규칙을 고칠 때 관련 스크립트와 자체 검사도 함께 갱신합니다.
- 재현된 오류를 수정할 때는 같은 오류가 돌아오지 않도록 자체 검사에 검증을 추가합니다.

### 자체 검증

하네스를 수정한 뒤 저장소 루트에서 실행합니다.

```bash
./scripts/selfcheck.sh
```

자체 검사는 JSON·셸 문법, 플러그인과 hook 구조, 스킬 reference, docs 읽기·쓰기 경계,
레포 판정, worktree 병합, workflow 상태 전환과 Claude Code·Codex 토큰 계측을 확인합니다.
설치본을 바꿨다면 검증 후 플러그인을 갱신하고 새 세션에서도 확인합니다.

## 현재 범위 밖

- 개발 레포의 실제 구현과 코드 리뷰
- 원격 PR의 자동 승인 또는 병합
- 사람의 검토 없이 docs PR을 `main`에 병합하는 작업
- 사용자 승인 없이 Linear 프로젝트나 이슈를 만드는 작업
- Linear 발행 이후의 실제 개발 진행률 관리
- Claude Code와 Codex 사이의 교차 적대적 코드 리뷰 실행 및 리뷰 계측

하네스는 판단과 승인 지점을 없애는 자동화가 아니라, 필요한 근거와 결과물을 빠뜨리지 않고 다음
단계로 전달하기 위한 작업 안전장치입니다.
