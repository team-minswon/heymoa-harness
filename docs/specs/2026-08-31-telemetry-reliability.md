# 계측 신뢰성 복구 (schema_version 3)

작성일: 2026-08-31

## 왜 고치는가

원격 Supabase에 행은 올라가고 있으나 **상태별로 관측하고 평가할 수 없는 상태**입니다.
2026-08-31 기준 실측:

| 항목 | 실측 |
|---|---|
| `interval` 행 | 229 |
| state 이름 종류 | 42 (`implementation`/`implement`/`implementing`/`implementing-an-issue` 등 중복) |
| 토큰이 전부 0인 구간 | 78 / 229 (34%) |
| `session` 테이블에 없는 `session_id` 참조 | 43 (그중 32건이 Codex `01a0…`) |
| `session_id`가 `-`인 구간 | 56 |
| `model`/`effort`가 있는 구간 | 12 / 229 |
| 벽시계 2시간 초과 구간 | 22 (최장 578,951초 = 160시간) |
| `runtime=codex`인 `session` 행 | 0 |

## 근본 원인

### 1. 세션 식별이 환경변수에만 의존한다

`scripts/transition.sh`의 `run_key()`는 다음 순서로만 세션을 식별합니다.

```
MOA_WORKFLOW_KEY → CLAUDE_CODE_SESSION_ID → CODEX_SESSION_ID → cwd-<해시>
```

Codex는 `CODEX_SESSION_ID`를 프로세스 환경에 넣지 않습니다. 따라서 **한 머신의 모든 Codex
세션이 `cwd-<해시>` 디렉터리 하나를 공유**하고 서로의 `session.json`을 덮어씁니다.

실제로 관측된 상태입니다.

```
cwd-3382965254/session.json
  sessionId:      01a03347-…              (08-24 세션)
  transcriptPath: …2026-08-31T13-58-10-01a0562e-… (08-31 세션)
  startedAt:      2026-08-24T10:19:22Z
```

`sessionId`와 `transcriptPath`가 서로 다른 세션의 값입니다. 이 하나가 아래를 전부 설명합니다.

- Codex interval이 **엉뚱한 옛 session_id에 귀속**된다 (조인이 되면 틀린 답을 낸다)
- 남의 세션 transcript를 읽거나 못 읽어 **토큰 0 · enrichment 실패**가 난다
- 08-24에 연 상태가 08-31까지 안 닫혀 **160시간짜리 구간**이 생긴다

격리 재현으로 확인한 사실: `hook-start`는 Codex payload를 받으면 `session` 행을 정상적으로
spool에 적재합니다. 즉 hook 자체는 동작하며, 문제는 **디렉터리 키가 payload를 무시하는 것**입니다.

### 2. 측정 실패가 0으로 기록된다

`usage_for()`는 transcript를 못 읽으면 조용히 `0 0 0 0`을 반환합니다. "토큰을 안 썼다"와
"못 쟀다"가 데이터에서 구분되지 않습니다.

### 3. 전송 실패가 조용한 영구 유실이 된다

`scripts/telemetry.sh`의 `push_table()`은 curl의 HTTP 상태를 확인하지 않습니다.

```sh
printf '%s' "$rows" | curl -sS -X POST "$MOA_SUPABASE_URL/rest/v1/$table" ... || return 0
spool_drop "$table"
```

`curl -sS`는 HTTP 400·500에도 exit 0으로 끝납니다. 따라서 거절된 배치도 성공으로 간주되어
`sent.jsonl`로 옮겨지고 재시도되지 않습니다. 전송은 배치 단위라 **한 행이 거절되면 그 배치
전체가 사라집니다**. `docs/supabase-telemetry.md`는 "성공한 테이블의 줄만 옮긴다"고 설명하고
있어 문서와 코드가 어긋납니다.

Codex `session` 행 32건의 행방은 현재 알 방법이 없습니다. 이 결함을 고치면 전송 로그로
드러납니다.

### 4. state 이름에 사전이 없다

`valid_state()`는 정규식만 검사합니다. 229건이 42종 이름으로 흩어져 `GROUP BY state`가
의미를 갖지 못합니다.

### 5. actor가 둘, repo·branch가 빈 문자열

`MOA_ACTOR` 도입 전후로 같은 사람이 `lmh2157@outlook.kr`과 `SwallowLee`로 갈립니다.
`repo`·`branch`가 빈 문자열인 세션이 5건 있습니다.

## 설계

### A. 세션 정체성

- 세션 디렉터리 이름은 **항상 hook payload의 `session_id`**로 정합니다. 디렉터리 이름에서
  `cwd-<해시>` 폴백을 제거합니다.
- `hook-start`가 `$store/index/<cwd-해시>`에 자신의 `session_id`를 적습니다.
- payload가 없는 `moa-transition start`는 다음 순서로 세션을 찾습니다.

  1. `MOA_WORKFLOW_KEY`
  2. `CLAUDE_CODE_SESSION_ID` 또는 `CODEX_SESSION_ID`
  3. `$store/index/<cwd-해시>`

- **staleness 가드**: 찾아낸 세션의 `startedAt`이 `MOA_SESSION_MAX_AGE`(기본 12h)보다
  오래됐으면 붙지 않습니다. 이때 interval은 `session_id = null`,
  `session_source = "orphan"`으로 기록합니다.
- `session_source`는 `hook`(2번까지로 찾음), `index`(3번으로 찾음), `orphan` 중 하나입니다.

**감수하는 한계**: 같은 cwd에서 두 세션이 동시에 돌면 나중 것이 index를 이깁니다. 워크트리를
쓰면 cwd가 갈리므로 실무에서는 대부분 분리됩니다. 이 이상은 Codex가 세션 id를 환경변수로
내보내야 풀립니다.

### B. 측정 실패를 값으로 표현

- `usage_for()`가 성공·실패를 exit code로 반환합니다.
- 실패하면 `input`·`output`·`cached`·`cache_write`를 **NULL**로 보냅니다. 0을 쓰지 않습니다.
- `interval.usage_source`를 추가합니다: `ok` | `unreadable` | `no-transcript` | `codex-total`.

### C. 벽시계와 실작업 시간 분리

- `seconds`(벽시계)는 그대로 둡니다.
- `interval.active_seconds`를 추가합니다. 구간 안에서 transcript에 turn이 찍힌 첫 timestamp와
  마지막 timestamp의 차입니다. transcript를 못 읽으면 NULL입니다.
- `outcome`에 `stale`을 추가합니다. `seconds`가 `MOA_STALE_SECONDS`(기본 4h)를 넘고 마지막
  turn 이후 유휴였던 구간에 붙입니다. 조회에서 제외할 수 있습니다.

### D. state 어휘

`registry/states.json`에 canonical 사전과 alias 맵을 둡니다. canonical은 무엇을 하는지
드러나는 동사구로 통일합니다.

```
clarifying-decisions     writing-a-prd          writing-project-docs
drafting-project-issues  opening-a-project      picking-up-an-issue
decomposing-issues       writing-a-spec         writing-a-plan
implementing             testing                reviewing
writing-a-pr             finalizing-an-issue    verifying
debugging
```

alias 예시입니다.

| alias | canonical |
|---|---|
| `prd` | `writing-a-prd` |
| `implement`, `implementation`, `implementing-an-issue` | `implementing` |
| `test`, `integration-test` | `testing` |
| `review`, `code-review` | `reviewing` |
| `plan`, `planning`, `writing-plans` | `writing-a-plan` |
| `spec` | `writing-a-spec` |
| `project-docs` | `writing-project-docs` |
| `draft-issues` | `drafting-project-issues` |
| `project` | `opening-a-project` |
| `decide` | `clarifying-decisions` |

- `interval.state_canonical`을 추가합니다. `state`는 입력 원본을 그대로 보존합니다.
- 사전에 없으면 `state_canonical`은 NULL입니다.
- **transition은 미등록 이름을 거부하지 않습니다.** stderr에 안내 한 줄만 냅니다. 집계는
  canonical로 하고, 미등록 이름은 리포트에 드러나 사전을 키웁니다. 하네스가 작업을 막지
  않는다는 이 레포의 원칙을 따릅니다.

### E. 전송 신뢰성

- `curl -w '%{http_code}'`로 상태를 받아 **2xx일 때만** `spool_drop`을 실행합니다.
- 배치가 실패하면 **행 단위로 재시도**합니다. 한 행 때문에 배치 전체를 잃지 않습니다.
- 4xx(영구 실패)는 `rejected.jsonl`로 옮기고 응답 본문을 함께 남깁니다. 5xx와 네트워크
  실패는 spool에 남겨 다음 기회에 재시도합니다.
- `$store/push.log`에 `시각 table 행수 http_code`를 한 줄씩 남깁니다. 자격증명은 남기지
  않습니다.
- `moa-transition flush`가 이 로그를 요약해 출력합니다.

### F. actor · repo · branch

- `actor` 결정 순서를 `MOA_ACTOR` → git email → `unknown`으로 고정하고, 설치 위자드에서
  `MOA_ACTOR`를 사실상 필수로 안내합니다.
- `repo`·`branch`가 비면 빈 문자열 대신 NULL을 보냅니다.
- 과거의 두 identity는 백필하지 않습니다. `schema_version >= 3`부터 보므로 자연 해소됩니다.

### G. 스키마와 마이그레이션

- `db/schema.sql`을 최신 정의로 갱신합니다.
- 이미 적용한 팀원을 위해 `db/migrations/002-schema-v3.sql`을 따로 둡니다. 모든 문장은
  `add column if not exists`로 멱등하게 씁니다.
- 추가 컬럼: `interval.state_canonical`, `interval.usage_source`,
  `interval.active_seconds`, `interval.session_source`.
- `schema_version`은 3으로 올립니다.

### H. 검증

`scripts/selfcheck.sh`에 검사를 추가합니다. 이 레포의 관례대로 실제 발생한 오류를 재현하는
검사를 함께 넣습니다.

1. Codex payload로 `hook-start` → 세션 디렉터리 이름이 payload의 `session_id`인가
2. 환경변수 없이 `start` → index로 같은 세션을 찾는가, stale이면 orphan으로 떨어지는가
3. transcript 없음 → 토큰이 NULL이고 `usage_source`가 `unreadable`인가
4. `implement` 입력 → `state_canonical`이 `implementing`이고 `state`는 `implement`로 남는가
5. HTTP 400 스텁 → 행이 `rejected.jsonl`로 가고 `sent.jsonl`에는 안 들어가는가
6. HTTP 500 스텁 → spool에 남아 재시도되는가

## 작업 순서

E → A → B·C → D → F·G 순으로 진행합니다. E를 먼저 해야 이후 수정이 실제로 원격에 닿는지
확인할 수 있습니다. H의 검사는 각 단계와 함께 추가합니다.

## 하지 않는 것

- 반복 실수 리포트. 별도 설계가 필요하며 이번 범위에서 제외합니다.
- 원격에 쌓인 229건의 백필과 삭제. `schema_version >= 3`부터 새로 봅니다.
- `denials`·`hook_errors` 확장. 현재의 카운트만 유지합니다.

## 열린 항목

- Codex `session` 행 32건이 원격에 없는 정확한 원인. E의 전송 로그가 생기면 며칠 안에
  드러납니다. 그때 원인에 맞는 검사를 `selfcheck.sh`에 추가합니다.
