# 하네스 개발

이 저장소를 고치는 사람을 위한 문서입니다. 사용법은 [README](../README.md), 설치는
[설치와 설정](setup.md)에 있습니다.

## 직접 실행할 수 있는 스크립트

설치 위자드와 SessionStart hook은 설치된 plugin을 가리키는 `$HOME/.heymoa/moa`와 아래
`moa-*` launcher를 등록합니다. plugin cache의 버전별 절대경로 대신 launcher를 사용하면
업데이트 뒤에도 같은 명령을 쓸 수 있습니다.

| launcher / script | 주요 사용법 | 역할 |
|---|---|---|
| `moa-setup` / `scripts/install.sh` | 대화형 실행, `--show`, `--check`, `--reinstall` | 최초 설치, 설정만 갱신, 명시적 플러그인 재설치를 구분해 실행 |
| `moa-repo-context` / `scripts/repo-context.sh` | `moa-repo-context [MOA_VERIFY]`, `--root <레포>` | remote로 현재 레포를 판정하고 레지스트리 설정 전체 또는 한 필드를 출력. `--root`는 다른 레포의 로컬 경로를 해석 |
| `moa-docs-read` / `scripts/docs-read.sh` | `--sha`, `--ls`, `--cat`, `--project`, `--prd`, `--spec`, `--spec-path`, `--ref` | docs를 fetch한 원격 ref에서 읽고 provenance를 stderr에 출력 |
| `moa-docs-commit` / `scripts/docs-commit.sh` | `--prepare`, `--checkpoint`, `--finish`, `--abort`와 `--branch` | 격리 docs worktree 준비, 허용 경로 검사, `--checkpoint`는 commit과 push, `--finish`는 거기에 PR까지 |
| `moa-merge-worktree` / `scripts/merge-worktree.sh` | `<source-worktree> [--title "[APP-N] 제목"]` | target에서 source를 rebase·검증하고 APP→PRO 또는 PRO→integration 규칙대로 병합. APP 병합은 `--title`이 squash 커밋 제목이고 필수 |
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
| `4` | docs 또는 대상 레포를 찾지 못함 | 형제 경로 또는 `MOA_DOCS_ROOT`·`MOA_REPO_ROOT_<이름>`, origin 확인 |
| `5` | 요청 문서·ref·저장 계측 없음 | 이전 단계가 병합·저장됐는지 확인. 빈 값으로 계속하지 않음 |
| `6` | docs 쓰기 경계 위반 | `projects/` 밖 변경을 별도 정본 PR로 분리 |
| `7` | docs worktree·Git·PR 처리 실패 | 남긴 worktree에서 변경과 충돌을 확인한 뒤 재개 |

### 환경 변수

| 변수 | 기본값·용도 |
|---|---|
| `MOA_DOCS_ROOT` | 자동 탐색 대신 사용할 docs 레포 절대경로. 그 레포가 아니면 `exit 4` |
| `MOA_WORKSPACE_ROOT` | HeyMoa 레포들의 상위 경로. 다른 레포 위치를 찾을 때 두 번째 후보 |
| `MOA_REPO_ROOT_<이름>` | 한 레포의 절대경로를 직접 지정 (`MOA_REPO_ROOT_HEYMOA_WEB`). 가장 우선 |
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

## 레포별 차이

정확한 값의 정본은 항상 [registry/repos.json](../registry/repos.json)입니다.

| 레포 | integration branch | 검증과 운영 시 주의점 |
|---|---|---|
| `heymoa-server` | `dev` | `./gradlew spotlessCheck build`; 계약 생성 작업 규칙 확인 |
| `heymoa-web` | `dev` | `pnpm test:run && pnpm verify`; GitHub PR·CI 없이 로컬 병합·검증 |
| `heymoa-ai` | `dev` | Ruff, mypy, import-linter, pytest; 유료 eval이 섞이지 않도록 옵션 주의 |
| `heymoa-infra` | `main` | Terraform format·validate; Linear 라벨 없음 |
| `heymoa-ontology` | `main` | 현재 등록된 검증 명령과 Linear 라벨 없음 |
| `heymoa-harness` | `main` | `scripts/selfcheck.sh` |
| `docs` | `main` | plan을 쓰지 않으며 하네스는 `projects/`만 수정 |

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
