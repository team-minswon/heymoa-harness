# workflow 계측을 팀 공통 Supabase로 모읍니다

- 대상 레포: `heymoa-harness`
- 바꾸는 것: `scripts/transition.sh`, `hooks/claude-hooks.json`, `hooks/codex-hooks.json`, `skills/*/SKILL.md`
- 새로 만드는 것: Supabase 프로젝트 하나, `$HOME/.heymoa/credentials`, `$HOME/.heymoa/workflow/spool.jsonl`
- 읽은 근거: 이 문서의 `## 확인한 사실`

## 누가 왜 무엇을 바꾸는가

HeyMoa 팀이 각자 로컬에 쌓고 있는 workflow 계측을 팀 공통 저장소 한 곳으로 모읍니다.
목적은 셋입니다.

1. **skill 활용 분석** — 어떤 skill이 실제로 쓰이고 어떤 것이 한 번도 안 잡히는가
2. **상태별 시간** — 각 state에 얼마나 머무는가, `(repo, scope)` 하나가 끝나는 데 얼마나 걸리는가
3. **토큰 집계** — state·skill별 토큰 사용량

## 현재와 목표

지금은 계측이 사람마다 `$HOME/.heymoa/workflow/`에 따로 쌓이고, 저장 키가
`cwd-$(cksum PWD)`입니다. 같은 레포를 봐도 사람마다, worktree마다 저장이 갈라져
합칠 방법이 없습니다. 계측 파일은 `measurements.tsv` 하나이고, 열이 바뀔 때마다
`transition.sh`에 헤더 변환 분기가 하나씩 쌓입니다(현재 3종).

목표는 모든 세션의 상태 구간이 `interval_id`를 기본키로 팀 공통 Postgres 한 곳에
모이고, 스키마 변경이 `transition.sh`가 아니라 Postgres 마이그레이션에서 처리되는
상태입니다.

## 범위

- `session`, `interval`, `interval_skill`, `interval_subagent` 네 테이블에 적재
- 에이전트별 저장 키 분리 — 같은 디렉터리에서 도는 두 에이전트가 서로를 덮어쓰지 않게
- `SubagentStart`/`SubagentStop` hook 등록과 서브에이전트 구간 기록
- 각 moa skill이 자기 state 이름을 `SKILL.md`에 선언

## 전제

사용자 3명의 팀 내부 도구입니다. 접근 통제, 위조 방지, 감사 추적은 설계 대상이 아닙니다.
이 규모에서는 하루 적재량이 수백 행을 넘지 않습니다.

## 범위 밖

- 실시간 팀 현황 화면. 목적 셋이 전부 사후 집계라 `active.json`을 원격에 올리지 않습니다
- 도구 단위·턴 단위 계측. `PreToolUse`/`PostToolUse`는 양쪽 런타임에 있지만 등록하지 않습니다
- 비용 금액 저장. 단가가 바뀌면 과거 행이 거짓이 되므로 `model`과 토큰에서 view로 계산합니다
- 사용자가 입력한 텍스트(`userFeedback`), 프롬프트와 메시지 본문

## 설계 원칙

**정본은 하네스가 만듭니다.** `moa-transition start --state --scope`가 만드는 상태 구간이
정본이고 런타임과 무관합니다. transcript에서 긁어오는 값은 전부 부가이며, 없어도 구간은
저장됩니다. Codex transcript에는 skill 귀속 정보가 아예 없으므로(`## 확인한 사실` 참조)
transcript를 정본으로 두면 Codex 행이 절반 비게 됩니다.

**hook은 세션을 막지 않습니다.** 전송 실패, 지연, 자격증명 부재 중 무엇이 일어나도
`transition.sh`는 0으로 끝납니다.

**유실은 편향입니다.** 전송 실패를 감수하면 실패가 긴 세션과 재개 직후에 몰려 집계가
한쪽으로 기웁니다. 그래서 로컬 spool에 먼저 적고 나중에 다시 보냅니다.

**막지 말고 잽니다.** state 이름을 거부하지 않고, 선언된 어휘 밖의 state 비율을 지표로
남깁니다.

## 에이전트 신원과 저장 키

`~/.orca/agent-hooks/codex-hook.sh`가 같은 문제를 이미 풉니다. 세션을 추론하지 않고
런처가 `ORCA_PANE_KEY`, `ORCA_TAB_ID`, `ORCA_WORKTREE_ID`를 env로 주입합니다.
같은 방식을 씁니다. `transition.sh`의 `run_key()`에 이미 자리가 있습니다.

| 순위 | 키 | 상태 |
| --- | --- | --- |
| 1 | `MOA_WORKFLOW_KEY` (런처 주입) | `run_key()`에 이미 구현됨. 문서화만 필요 |
| 2 | 런타임별 세션 식별자 — Claude 는 `CLAUDE_CODE_SESSION_ID`, Codex 는 `CODEX_SESSION_ID` | 양쪽 런타임 모두 셸 env 로 노출됨을 확인 |
| 3 | `cwd-$(cksum PWD)` | 최후 폴백. 같은 디렉터리 다중 에이전트에서 충돌 |

Codex 는 `CODEX_SESSION_ID` 와 `CODEX_THREAD_ID` 둘을 노출하고 확인 시점에 두 값이
같았습니다. 키로는 `CODEX_SESSION_ID` 하나만 씁니다. 둘이 갈라지는 조건을 확인하지
않았으므로 같다고 전제하지 않습니다.

**`XDG_SESSION_ID` 는 쓰지 않습니다.** OS 로그인 세션 식별자라 에이전트 세션과 수명도
범위도 다릅니다. 한 로그인 아래 도는 모든 에이전트가 같은 값을 받아 지금 고치려는
충돌이 그대로 남습니다.

터미널 환경 변수(`TMUX_PANE`·`WEZTERM_PANE`)는 쓰지 않습니다. `d64a963` 이 그 결합을 의도적으로 제거했고 `scripts/selfcheck.sh` 의 `workflow 경로는 터미널 환경과 무관` 검사가 잠그고 있습니다. 같은 에이전트 세션이 페인에 묶여 있지 않으므로, 페인으로 키를 잡으면 세션이 옮겨지거나 detached 로 돌 때 구간이 갈라지거나 고아가 됩니다. 양쪽 런타임이 세션 식별자를 env 로 주므로 이 계층은 필요하지 않습니다.

hook 은 payload 로 실제 `session_id` 를 받으므로, 3번 폴백으로 떨어진 경우에도 hook 이
매핑을 바로잡아 `session` 행에 정확한 값을 씁니다.

## 수집 대상

| 층 | 무엇 | 출처 | Codex에서 |
| --- | --- | --- | --- |
| 정본 | `state`, `scope`, `started_at`, `ended_at`, `seconds`, `outcome`, `seq` | `moa-transition start`와 `close_active` | 동일 |
| 정본 | `session_id`, `runtime`, `actor`, `repo`, `branch`, `harness_rev` | hook payload + 로컬 git | 동일 |
| 부가 | `input`, `output`, `cached`, `cache_write` | Claude `.message.usage` 합산 / Codex `token_count.total_token_usage` | 있음 |
| 부가 | `model`, `effort` | Claude `.message.model`·`.effort` / Codex `turn_context.model`·`.effort` | 있음 |
| 부가 | `denials`, `hook_errors` | Claude `toolDenialKind`·`hookErrors` | **없음.** Codex의 거부는 `permission_request` hook으로만 보이는데 등록하지 않는다 |
| Claude 전용 | skill별 `turns` | `attributionSkill`, `attributionPlugin` | **없음** |
| 정본 | 서브에이전트 구간 | `SubagentStart`/`SubagentStop` hook | 있음 |

### `actor`

`actor`는 **식별 가능한 값**으로 둡니다. 기본값은 `git config user.email`이고, 다른 값을 쓸
때만 자격증명 파일에서 `MOA_ACTOR`로 덮습니다.

가명을 쓰지 않으므로 각 구간의 `state`, `scope`, `seconds`, 토큰이 사람 단위로 조회됩니다.
누가 어떤 이슈에 얼마나 걸렸는지가 팀에 보인다는 뜻이고, 이것이 목적에 포함됩니다.

이 값은 집계용 라벨입니다. 위조나 오용은 관측 대상이 아닙니다.

## 스키마

```sql
create table if not exists session (
  session_id       text primary key,
  workflow_key     text,          -- 위 신원 표에서 실제로 쓰인 키
  actor            text,
  repo             text,
  branch           text,
  runtime          text,          -- claude | codex
  runtime_version  text,
  harness_rev      text,
  started_at       timestamptz,
  ended_at         timestamptz,   -- null = SessionEnd hook 미실행
  ingested_at      timestamptz default now()
);

create table if not exists interval (
  interval_id      text primary key,   -- openssl rand -hex 16, 이미 생성 중
  session_id       text,
  schema_version   int,
  seq              int,                -- 세션 내 순번
  state            text,
  scope            text,
  started_at       timestamptz,
  ended_at         timestamptz,
  seconds          int,
  outcome          text,               -- transitioned | session-ended | resumed | legacy
  model            text,
  effort           text,
  input            bigint,
  output           bigint,
  cached           bigint,
  cache_write      bigint,
  denials          int default 0,
  hook_errors      int default 0,
  enrichment       text,               -- ok | partial | none | failed (아래 정의)
  ingested_at      timestamptz default now()
);

create table if not exists interval_skill (
  interval_id      text,
  skill            text,               -- moa:writing-a-spec
  plugin           text,               -- moa | superpowers
  turns            int,
  primary key (interval_id, skill)
);

create table if not exists interval_subagent (
  agent_id         text primary key,   -- payload agent_id. 생성된 thread ID 와 같다
  interval_id      text,
  turn_id          text,
  agent_type       text,               -- payload agent_type
  started_at       timestamptz,
  ended_at         timestamptz,        -- null = SubagentStop 미도달
  seconds          int,
  input            bigint,
  output           bigint,
  cached           bigint,
  cache_write      bigint,
  ingested_at      timestamptz default now()
);

-- upsert 는 충돌 시 기존 행을 읽고 갱신하므로 anon 에 SELECT·UPDATE 도 허용합니다.
-- 세 명이 쓰는 내부 계측이며 접근 통제는 이 설계의 목표가 아닙니다.
-- 실제 정책 전체는 db/schema.sql 이 정본입니다.
```

테이블 사이에 외래키를 걸지 않습니다. spool 이 table 단위로 올라가므로 `interval_skill` 이 자기 `interval` 보다 먼저 도착할 수 있고, 외래키가 있으면 그 행이 거부됩니다. 참조 무결성보다 적재가 막히지 않는 쪽을 택했습니다.

`prev_state`는 저장하지 않습니다. `lag(state) over (partition by session_id order by seq)`로
나오고, 저장하면 `seq` 정렬과 어긋날 여지만 생깁니다.

### 서브에이전트를 부모 구간에 매다는 이유

서브에이전트는 상태 전환을 하지 않습니다. `superpowers:using-superpowers`가 서브에이전트에게
skill 호출을 건너뛰라고 지시하므로(`<SUBAGENT-STOP>`), 서브에이전트는 `moa-transition start`를
부르지 않습니다. 따라서 서브에이전트 구간은 스스로 `state`를 가질 수 없고, 그 시점에 열려 있던
부모 `interval`에 매다는 것이 유일하게 정확한 귀속입니다.

`interval_id`가 없는 시점에 서브에이전트가 시작하면(활성 구간 없음) 행을 만들지 않고
`session` 단위 카운터로만 셉니다. 이것이 곧 "계측되지 않은 시간에 일어난 작업"의 지표입니다.

`agent_id`는 서브에이전트에게 발급된 thread ID와 같으므로 그대로 기본키로 씁니다.
별도 식별자를 만들지 않습니다.

### 서브에이전트 hook payload

| 이벤트 | 키 |
| --- | --- |
| `SubagentStart` | 식별자 `agent_id` · 유형 `agent_type` · 필수 `session_id` `turn_id` `cwd` `transcript_path` `model` `permission_mode` `hook_event_name` |
| `SubagentStop` | 위 전부에 더해 `agent_transcript_path` · `last_assistant_message` · `stop_hook_active` |

근거는 Codex `rust-v0.149.1` 의 생성된 입력 스키마
`codex-rs/hooks/schema/generated/subagent-start.command.input.schema.json` 과
`subagent-stop.command.input.schema.json`, 그리고
`codex-rs/core/tests/suite/subagent_notifications.rs` 입니다. 그 테스트는 hook 의 stdin 을
JSONL 로 기록한 뒤 `agent_id` 가 생성된 thread ID 와 같고 `agent_type` 이 요청한 role 과
같은지 검증합니다.

**이 세션에서 실제 payload 원문을 받아 본 것은 아닙니다.** 현재 전역 hook 은 payload 를
Orca endpoint 로 전달만 하고 파일로 남기지 않아 원문을 확보할 수 없었습니다. 위 키 목록은
스키마와 상류 테스트에서 읽은 것이고, 구현 첫 단계에서 실제 payload 로 확정합니다.
Claude 2.1.241 바이너리에도 같은 키 문자열이 있어 두 런타임이 대칭일 가능성이 높지만,
문자열 존재는 payload 모양의 증명이 아닙니다.

### `enrichment` 값

| 값 | 뜻 |
| --- | --- |
| `ok` | 이 런타임에서 얻을 수 있는 부가 값을 모두 채웠다 |
| `partial` | 일부만 얻었다. 토큰은 나왔지만 `model`을 못 읽은 경우다 |
| `none` | 이 런타임에 그 값이 원래 없다. Codex의 `interval_skill`이 여기 해당한다 |
| `failed` | 얻을 수 있어야 했는데 추출이 실패했다. transcript 파일이 없거나 파싱이 깨진 경우다 |

`none`과 `failed`를 나누는 것이 이 열의 핵심입니다.


부가 값이 조용히 null이 되면 "Codex라서 없음"과 "추출이 깨져서 없음"을 구분할 수 없고,
그러면 모든 집계가 의심스러워집니다. `enrichment` 한 열이 그것을 나눕니다.
같은 이유로 `session.ended_at is null`은 SessionEnd hook 실패의 증거로 씁니다.

## 전송

`~/.orca/agent-hooks/codex-hook.sh`의 형태를 그대로 따릅니다. 다른 점은 대상이 localhost가
아니라 원격이라는 것뿐이므로 타임아웃을 늘리고 spool을 둡니다.

다음은 구조를 보이는 스케치입니다. 실제 구현은 `scripts/transition.sh`에 들어갑니다.

```sh
# $store/spool.jsonl — 한 줄이 {"table":"interval","row":{...}}
spool_append() { printf '%s\n' "$1" >>"$store/spool.jsonl"; }

# spool 을 table 별로 묶어 한 번씩 보낸다. 성공한 table 의 줄만 제거한다.
push_table() {
  table="$1"   # session | interval | interval_skill | interval_subagent
  [ -n "${MOA_SUPABASE_URL:-}" ] && [ -n "${MOA_SUPABASE_KEY:-}" ] || return 0
  curl -sS -X POST "$MOA_SUPABASE_URL/rest/v1/$table" \
    --connect-timeout 1 --max-time 2 \
    -H "apikey: $MOA_SUPABASE_KEY" \
    -H "Authorization: Bearer $MOA_SUPABASE_KEY" \
    -H "Content-Type: application/json" \
    -H "Prefer: resolution=merge-duplicates" \
    --data-binary @- >/dev/null 2>&1 || return 0
}
```

- 순서는 **spool에 적고 → 보내고 → 성공한 줄 제거**입니다. 반대로 하면 전송 성공 뒤
  프로세스가 죽었을 때 행이 사라집니다.
- `interval_id`, `session_id`, `agent_id`가 기본키이고 `resolution=merge-duplicates`이므로
  같은 행을 여러 번 보내도 안전합니다.
- 같은 기본키의 로컬 행은 전송 직전에 하나로 합칩니다. 특히 `session` 시작·종료 행을
  한 요청에 중복으로 보내지 않고, 종료 행도 시작 시 기록한 actor·repo·runtime을 보존합니다.
- 충돌 병합이 실제로 동작하도록 네 테이블에 anon `SELECT`·`UPDATE` 정책을 둡니다.
  세 명이 쓰는 내부 도구이므로 읽기 차단보다 적재 성공을 우선합니다.
- **hook 안에서는 보내지 않습니다.** `SessionEnd`와 `SubagentStop`은 spool에 적기만 합니다.
  전송 시점은 아래 `### 예산과 전송 시점`에 있습니다.
- `moa-transition flush`를 별도 명령으로 둡니다. spool이 밀렸을 때 손으로 밀어 넣는 용도입니다.

### 예산과 전송 시점

Codex 는 `SessionEnd` command hook 에만 상한을 겁니다. 런타임 기본이 1초이고 **최대 3초이며,
그보다 큰 설정값은 3초로 clamp 됩니다**(`codex-rs/hooks/src/events/session_end.rs`).
다른 command hook 의 기본은 600초입니다(`codex-rs/hooks/src/engine/discovery.rs`).
`~/.codex/hooks.json` 은 그쪽 이벤트마다 10초를 명시하고 있습니다.

즉 `hooks/codex-hooks.json` 의 `timeout: 3` 은 우리가 고른 값이 아니라 **올릴 수 없는
천장**입니다. 그래서 `session_end` 는 3초를 유지하고 새로 등록하는 서브에이전트 hook 은
10초를 씁니다.

실측한 로컬 작업은 다음과 같습니다.

| 작업 | 측정값 |
| --- | --- |
| transcript 전체 `jq` 스캔 (7.0MB, HeyMoa 최대) | 0.07초 |
| transcript 전체 `jq` 스캔 (51.2MB, 전체 최대) | 0.72초 |

`active.json`을 읽는 `jq` 호출 10여 회를 더해도 로컬 작업은 0.5초 안쪽입니다. 여기에
원격 전송을 얹으면 Supabase가 식어 있을 때 3초 천장을 넘고, 그러면 구간을 닫는 일 자체가
잘립니다. 그래서 **`SessionEnd`에서는 전송하지 않습니다.**

| 시점 | 하는 일 | 예산 |
| --- | --- | --- |
| `SessionEnd` / `session_end` | 구간을 닫고 spool 에 적기만 한다 | 3초 천장 (Codex) |
| `SubagentStop` / `subagent_stop` | spool 에 적기만 한다 | 상한 없음 |
| `SessionStart` / `session_start` | 밀린 spool 을 보낸다 | Claude 5초 · Codex 상한 없음 |
| `moa-transition start` | 밀린 spool 을 보낸다 | hook 이 아니라 예산 없음 |

전송을 `moa-transition start`에 두는 것이 핵심입니다. 상태 전환은 세션마다 여러 번
일어나므로 적재가 세션 종료까지 밀리지 않고, hook 예산에서 완전히 벗어납니다.

## 자격증명

`$HOME/.heymoa/credentials`에 `chmod 600`으로 둡니다. Orca가 `ORCA_AGENT_HOOK_ENDPOINT`로
설정 파일 경로를 바꿀 수 있게 한 것과 같이 `MOA_SUPABASE_ENDPOINT`로 경로를 덮어쓸 수 있게
합니다.

```sh
MOA_SUPABASE_URL=https://<project>.supabase.co
MOA_SUPABASE_KEY=<anon key>
MOA_ACTOR=<git user.email 과 다를 때만>
```

anon key에 네 테이블 `INSERT`만 허용하는 RLS 정책을 겁니다. `service_role` 키를 배포하지
않으려는 선택이고, 실수로 지우는 것을 막는 정도의 값입니다.

## hook 등록

| 이벤트 | Claude | Codex | 하는 일 |
| --- | --- | --- | --- |
| `SessionStart` / `session_start` | 등록됨 | 등록됨 | 런처 등록, 이전 구간 닫기, `session` 행 열기 |
| `SessionEnd` / `session_end` | 등록됨 | 등록됨 | 구간 닫기, `session` 닫기, spool 적재 |
| `SubagentStart` / `subagent_start` | **새로 등록** | **새로 등록** | `interval_subagent` 행 열기 |
| `SubagentStop` / `subagent_stop` | **새로 등록** | **새로 등록** | 행 닫기, spool 적재 |

Codex `session_end`의 `timeout: 3`은 올릴 수 없는 천장입니다. 나머지 Codex hook은 상한이
없으므로 서브에이전트 hook은 다른 전역 hook과 같은 10초를 씁니다. Claude는 5초를 유지합니다.

payload 키는 양쪽이 같습니다 — `agent_id`, `agent_type`, `session_id`, `turn_id`, `cwd`,
`transcript_path`, `model`, `permission_mode`, `hook_event_name`. `SubagentStop`에는
`agent_transcript_path`, `last_assistant_message`, `stop_hook_active`가 더 붙습니다.
서브에이전트의 토큰은 `agent_transcript_path`를 `usage_for`로 훑어 계산합니다.

## state 어휘

state 이름을 검증으로 막지 않습니다. 개발 레포가 `AGENTS.md`에서 자기 상태를 정의하는
기존 규칙과 충돌하기 때문입니다. 대신 moa flow의 상태를 skill 옆에 고정합니다.

- 각 moa skill의 `SKILL.md` frontmatter에 `state:` 한 줄을 넣습니다. 별도 목록 파일을 두면
  반드시 skill과 따로 놉니다.
- `skills/transitioning-workflow-state/references/rules.md`에 한 줄을 더합니다 —
  skill이 `state`를 선언했으면 그대로 쓰고, 개발 레포 `AGENTS.md`가 정의한 상태는 자유입니다.
- 선언된 어휘 밖의 state 비율을 view로 남깁니다. 어휘가 흔들리면 데이터가 먼저 알려줍니다.

## 실패 모드

| 실패 | 종료 코드 | 감지 | 영향 | 복구 |
| --- | --- | --- | --- | --- |
| Supabase 응답 없음·5xx·프로젝트 일시정지 | 0 | spool 줄 수가 줄지 않음 | 적재 지연만. 구간은 로컬에 남음 | 다음 `SessionEnd` 또는 `moa-transition flush` |
| 자격증명 없음 | 0 | `session` 행이 원격에 없음 | 그 사람 계측이 안 올라감 | `credentials` 배포 |
| transcript 파싱 실패 | 0 | `enrichment='failed'` | 토큰·model이 빔. state·시간은 정상 | 없음. 구간은 유효 |
| `SessionEnd` hook 미실행 | - | `session.ended_at is null` | 마지막 구간이 안 닫힘 | 다음 `SessionStart`의 `close_active`가 닫음 |
| `SubagentStop` 미도달 | - | `interval_subagent.ended_at is null` | 그 서브에이전트 소요 미상 | 없음 |
| 활성 구간 없이 서브에이전트 시작 | - | `interval_subagent.interval_id=''` | 귀속 불가 | 상태 전환 누락의 지표로 사용 |
| 같은 디렉터리 다중 에이전트 | - | 지금은 감지 못 함 | 구간이 서로 덮임 | `MOA_WORKFLOW_KEY` 주입으로 구조적으로 제거 |

## 무엇을 포기했나

| 대안 | 왜 안 골랐나 |
| --- | --- |
| hook에서 곧바로 전송하고 spool을 두지 않는다 | 네트워크가 아니라 Supabase 지연·일시정지가 문제다. 실패가 긴 세션에 몰려 집계가 기운다 |
| `active.json`까지 원격에 둔다 | 목적 셋이 전부 사후 집계라 실시간 화면이 필요 없다. 상태 전환이 외부 서비스에 묶인다 |
| transcript를 정본으로 삼는다 | Codex에 skill 귀속 정보가 없어 행 절반이 빈다 |
| state 어휘를 등록된 이름만 받도록 막는다 | 개발 레포가 `AGENTS.md`로 자기 상태를 정의하는 기존 규칙과 충돌한다 |
| `interval_friction` 테이블을 따로 둔다 | 자연키가 없어 재전송마다 행이 불어난다. 카운터 두 개로 접으면 그 문제가 사라진다 |
| skill별 토큰·시간을 따로 센다 | 대부분 구간에서 state와 skill이 1:1이라 `interval`과 중복 계측이다 |
| `PreToolUse`/`PostToolUse`를 등록한다 | 양쪽 런타임에 있지만 이번 목적에 안 쓰이고 쓰기 빈도가 수십 배로 뛴다 |
| 백그라운드 flush 데몬을 둔다 | 세션이 도는 동안 네트워크는 늘 살아 있다. 인라인 전송으로 충분하고 프로세스가 하나 준다 |

## 확인한 사실

| 사실 | 어떻게 확인했나 |
| --- | --- |
| Claude에 `SubagentStart`·`SubagentStop`이 있다 | `strings` on `~/.local/share/claude/versions/2.1.241` |
| Codex에 `subagent_start`·`subagent_stop`·`session_end`가 있다 | `~/.codex/config.toml`의 `[hooks.state]` 등록 목록 |
| Codex transcript에 skill 귀속 정보가 없다 | rollout `.jsonl`에 `attributionSkill` grep 0건. 도구 호출은 `exec` 하나로만 나감 |
| Codex transcript에 repo 정보가 더 낫다 | `session_meta.payload.git.{branch,commit_hash,repository_url}` |
| `CLAUDE_CODE_SESSION_ID`가 Bash에 노출된다 | 현재 세션 `env` |
| `CODEX_SESSION_ID`·`CODEX_THREAD_ID`가 `exec` 에 노출된다 | Codex 세션에서 `env` 직접 실행 (2026-08-24) |
| 서브에이전트 hook payload 키 | Codex `rust-v0.149.1` 의 생성된 입력 스키마 `subagent-start`·`subagent-stop`, 그리고 `core/tests/suite/subagent_notifications.rs`. **실제 payload 원문은 확보하지 못했다** — 전역 hook 이 Orca endpoint 로 전달만 하고 저장하지 않는다. Claude 2.1.241 바이너리에 같은 키 문자열이 있으나 그것은 payload 모양의 증명이 아니다 |
| Codex `SessionEnd` 는 기본 1초·최대 3초로 clamp 된다 | `codex-rs/hooks/src/events/session_end.rs` |
| 다른 Codex command hook 의 기본은 600초 | `codex-rs/hooks/src/engine/discovery.rs`. `~/.codex/hooks.json` 은 이벤트마다 10초를 명시 |
| `XDG_SESSION_ID` 를 저장 키로 쓰지 않는다 | OS 로그인 세션이라 한 로그인 아래 모든 에이전트가 같은 값을 받는다 |
| `run_key()`가 이미 `MOA_WORKFLOW_KEY`를 읽는다 | `scripts/transition.sh:16-21` |
| transcript 스캔 비용 | 7.0MB 0.07초 · 51.2MB 0.72초 |
| Orca가 hook에서 쓰는 타임아웃 | `~/.orca/agent-hooks/codex-hook.sh` — `--connect-timeout 0.5 --max-time 1.5`, 실패는 삼킴 |
| HeyMoa 어디에도 Supabase를 쓰는 곳이 없다 | 8개 레포 grep. `supabase` CLI 미설치, `psql`·`curl`은 있음 |

## 완료 판단 기준

- 서로 다른 두 사람의 세션이 같은 `interval` 테이블에 `actor`로 구분되어 쌓인다
- 같은 디렉터리에서 동시에 도는 두 에이전트의 구간이 섞이지 않는다
- Supabase를 멈춘 상태로 세션을 진행해도 상태 전환과 종료가 정상 동작하고, 재개 후
  밀린 구간이 중복 없이 올라간다
- 같은 spool을 두 번 밀어도 행 수가 늘지 않는다
- Codex 세션의 행에서 `interval_skill`이 비고 `enrichment`가 그 이유를 구분한다
- 서브에이전트를 쓴 구간에서 `interval_subagent` 행이 부모 `interval_id`로 조회된다
- state별 소요, `(repo, scope)` 리드타임, skill별 turns가 SQL 한 줄로 나온다

## 열린 질문

- Claude의 `SubagentStart`/`SubagentStop` payload는 바이너리에 같은 키가 있는 것까지만
  확인했습니다. 실제 payload 원문으로 확정하는 것은 구현 첫 단계입니다
- Supabase 리전과 무료 티어 일시정지 정책. 일시정지가 잦으면 spool이 길어집니다
