# 팀 공통 Supabase 계측 설정

이 문서는 `heymoa-harness`가 Claude Code와 Codex의 workflow 계측을 팀 공통 Supabase에
저장하도록 설정하고 운영하는 방법을 설명합니다. 소수의 신뢰하는 내부 팀이 함께 사용하는 현재
운영 모델을 기준으로 합니다.

## 준비물

- 팀 공통 Supabase 프로젝트
- 프로젝트 SQL Editor를 사용할 권한
- Legacy API Keys의 `anon` JWT 키
- 설치된 `moa-setup`과 `moa-transition` launcher

`service_role` 또는 `sb_secret_...` 키는 RLS를 우회하므로 팀원에게 배포하지 않습니다.

## 1. 스키마와 RLS를 적용합니다

Supabase 프로젝트의 SQL Editor에서 [`db/schema.sql`](../db/schema.sql)을 전체 실행합니다.
스크립트는 다음 네 테이블을 만들고 각 테이블의 RLS를 활성화합니다.

| 테이블 | primary key | 용도 |
|---|---|---|
| `session` | `session_id` | 에이전트 세션과 작업 위치 |
| `interval` | `interval_id` | workflow 상태별 시간·토큰·결과 |
| `interval_skill` | `(interval_id, skill)` | Claude skill attribution |
| `interval_subagent` | `agent_id` | 부모 상태에 연결된 서브에이전트 구간 |

RLS는 반드시 활성화해야 합니다. 스키마에는 하네스가 anon 키로 upsert할 수 있도록 네 테이블의
`insert`, `select`, `update` policy가 포함되어 있습니다. RLS만 켜고 policy를 적용하지 않으면
전송이 차단됩니다. `delete` policy는 만들지 않습니다.

외래키는 의도적으로 두지 않습니다. spool은 테이블별로 전송되므로 부모 interval보다 skill이나
subagent 행이 먼저 도착해도 적재할 수 있어야 합니다.

현재 policy는 신뢰하는 소수 내부 팀의 활용성을 우선해 anon 역할의 읽기·쓰기를 허용합니다.
외부 공개 프로젝트나 신뢰하지 않는 클라이언트에 같은 policy를 복사하지 않습니다.

이미 이전 버전을 적용한 프로젝트는 [`db/migrations/002-schema-v3.sql`](../db/migrations/002-schema-v3.sql)을
SQL Editor에서 실행합니다. 모든 문장이 멱등해 여러 번 실행해도 안전합니다. 이 마이그레이션은
하네스를 올리기 직전이나 직후에 적용합니다. 적용 전까지는 PostgREST가 새 컬럼을 몰라 전송이
거절되고 행이 `spool.jsonl`에 그대로 쌓입니다. 행을 잃지는 않으며, 마이그레이션을 적용한
다음 전송에서 그대로 복구됩니다.

## 2. API 키를 준비합니다

현재 전송 스크립트는 `apikey`와 `Authorization: Bearer`에 같은 값을 보냅니다. 따라서
`MOA_SUPABASE_KEY`에는 **Legacy API Keys의 `anon` JWT 키**를 사용해야 합니다.

- 사용: Legacy `anon` JWT
- 사용하지 않음: `sb_publishable_...`
- 배포 금지: `service_role`, `sb_secret_...`

`sb_publishable_...` 키는 JWT가 아니므로 현재 구현에서 `Invalid JWT`가 날 수 있습니다.
Supabase의 [API key 문서](https://supabase.com/docs/guides/getting-started/api-keys)도 publishable
키와 JWT 기반 legacy 키를 구분합니다.

## 3. 설치 위자드로 credentials를 저장합니다

권장 방식은 설치 위자드에서 env 파일 경로를 입력하거나 `paste`를 선택하는 것입니다.

```bash
$HOME/.heymoa/bin/moa-setup
```

위자드는 다음 변수 이름을 인식해 `~/.heymoa/credentials`로 정규화합니다.

| 저장할 값 | 인식하는 env 이름 |
|---|---|
| 프로젝트 URL | `MOA_SUPABASE_URL`, `SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_URL` |
| anon 키 | `MOA_SUPABASE_KEY`, `SUPABASE_ANON_KEY`, `NEXT_PUBLIC_SUPABASE_ANON_KEY` |
| 팀원 식별자 | `MOA_ACTOR`; 없으면 Git email, 그것도 없으면 `unknown` |

Supabase 키만 교체할 때는 새 값만 담은 env 파일을 전달합니다. URL과 actor를 생략하면 기존 값을
유지하며, plugin·launcher·workflow·spool은 건드리지 않습니다.

```dotenv
SUPABASE_ANON_KEY=<rotated-legacy-anon-jwt>
```

```bash
$HOME/.heymoa/bin/moa-setup --env-file /secure/path/to/key-update.env --yes
```

설정을 표시하거나 연결 상태를 검사할 수 있습니다. `--show`는 키를 마스킹합니다.

```bash
$HOME/.heymoa/bin/moa-setup --show
$HOME/.heymoa/bin/moa-setup --check
```

## 4. 수동으로 credentials를 만들 때

위자드를 사용할 수 없을 때만 `~/.heymoa/credentials`에 따옴표 없이 다음 값을 적습니다.

```dotenv
MOA_SUPABASE_URL=https://<project-ref>.supabase.co
MOA_SUPABASE_KEY=<legacy-anon-jwt>
MOA_ACTOR=<팀에서 합의한 표시 이름 또는 이메일>
```

```bash
chmod 600 "$HOME/.heymoa/credentials"
```

같은 이름의 환경 변수를 직접 주입하면 credentials 파일보다 우선합니다. 다른 위치의 credentials
파일을 사용할 때는 `MOA_SUPABASE_ENDPOINT`에 절대경로를 지정합니다.

## 5. 연결과 적재를 확인합니다

먼저 저장된 경로, launcher와 네 테이블 접근을 한 번에 검사합니다.

```bash
$HOME/.heymoa/bin/moa-setup --check
```

그다음 상태를 두 번 전환해 첫 interval을 닫고 spool을 전송합니다.

```bash
$HOME/.heymoa/bin/moa-transition start --state smoke-start --scope HARNESS-SMOKE
$HOME/.heymoa/bin/moa-transition start --state smoke-end --scope HARNESS-SMOKE
$HOME/.heymoa/bin/moa-transition flush
```

`spool: 0`이면 로컬 대기 행이 모두 처리됐다는 뜻입니다. Supabase SQL Editor에서는 다음 쿼리로
최근 적재 결과를 확인합니다.

```sql
select actor, runtime, repo, branch, started_at, ended_at
from session
order by ingested_at desc
limit 20;

select state, state_canonical, scope, seconds, active_seconds,
       input, output, cached, usage_source, session_source, outcome, started_at
from interval
where schema_version >= 3 and outcome is distinct from 'stale'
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

상태별 시간과 토큰을 집계할 때는 `usage_source`가 `ok` 또는 `codex-total`인 행만, 즉 실제로
측정에 성공한 행만 더합니다. `unreadable`·`no-transcript`는 값이 비어 있어 합계를 왜곡합니다.

```sql
-- 상태별 시간과 토큰. 못 잰 구간과 방치된 구간을 제외합니다.
select state_canonical,
       count(*)                                           as intervals,
       count(*) filter (where active_seconds is not null) as measured_intervals,
       sum(active_seconds)                                as active_seconds,
       sum(input + output)                                as tokens,
       sum(cached)                                        as cached
from interval
where schema_version >= 3
  and state_canonical is not null
  and usage_source in ('ok', 'codex-total')
  and outcome is distinct from 'stale'
group by state_canonical
order by tokens desc nulls last;
```

`sum(active_seconds)`는 `measured_intervals`가 세는 행만 더한 값입니다. `intervals`와
`measured_intervals`의 차이가 크면 그 상태의 시간 수치는 대표성이 없으니 그대로 비교하지
않습니다.

## 실패와 재전송

- 자격증명이 없거나 Supabase가 응답하지 않으면 행은 `spool.jsonl`에 남고 본 작업은 계속됩니다.
- HTTP 2xx 를 받은 테이블의 줄만 `sent.jsonl`로 옮깁니다.
- `moa-transition flush`가 행 단위로 재시도하는 과정에서 4xx(영구 실패)로 거절된 행은
  `rejected.jsonl`로 옮기고 응답 본문 앞 500자를 함께 남깁니다. 다시 보내지 않습니다. 원인을
  고친 뒤 그 파일의 `row`만 `spool.jsonl`로 되돌려 재전송합니다.
- 다만 응답이 스키마 캐시 문제(`PGRST204`, `schema cache`, `Could not find the`)를 가리키면
  격리하지 않고 `spool.jsonl`에 남깁니다. 컬럼이 없는 것은 잘못된 행이 아니라 마이그레이션을
  아직 안 적용한 배포 순서 문제이며, 적용하면 그대로 복구됩니다.
- hook 경로(`SessionStart`·`SessionEnd`·상태 전환)는 5초 예산 때문에 배치 전송만 시도합니다.
  배치가 4xx 로 거절되면 행을 격리하지 않고 `spool.jsonl` 에 남깁니다. Supabase 스키마나 RLS
  가 아직 안 맞아서 나는 4xx 는 고친 뒤 다음 전송에서 그대로 복구되기 때문입니다. 영구적으로
  잘못된 행을 격리하려면 `moa-transition flush` 를 한 번 실행합니다.
- 5xx와 네트워크 실패는 `spool.jsonl`에 남겨 다음 `SessionStart`, 상태 전환, `flush`에서
  재시도합니다.
- 전송 시도는 `push.log`에 `시각·테이블·행수·HTTP 코드`로 남습니다. 자격증명은 남기지 않습니다.
- `moa-transition flush`는 배치가 거절되면 **행 단위로 다시 보냅니다.** 한 행이 잘못돼 배치
  전체를 잃지 않게 합니다. hook 경로에서는 5초 timeout 때문에 배치만 시도합니다.
- 요청은 primary key 기준 upsert이므로 같은 spool을 다시 보내도 행 수가 계속 늘지 않습니다.
- `sent.jsonl`은 metrics를 위해 유지됩니다. 삭제하면 이미 보낸 로컬 구간이 `/moa:metrics`에서
  보이지 않습니다.
- 과거 `measurements.tsv`가 있으면 첫 SessionStart에 JSONL interval로 이관하고 원본을
  `measurements.tsv.migrated`로 바꿉니다.

현재 shell 전송은 Supabase 실패가 에이전트의 본 작업까지 중단하지 않도록 HTTP 본문을 출력하지
않습니다. 원격 원인을 분석할 때 credentials를 출력하지 말고 Supabase API logs와 로컬 spool의
`table`·`row` 구조를 확인합니다.

## `flush` 뒤에도 spool이 줄지 않을 때

다음 항목을 순서대로 확인합니다.

1. `$HOME/.heymoa/credentials`가 `KEY=value` 형식이며 따옴표나 불필요한 공백이 없는지 봅니다.
2. `MOA_SUPABASE_URL`이 `/rest/v1`이 없는 프로젝트 루트 URL인지 봅니다.
3. 키가 `sb_publishable_...`가 아니라 legacy anon JWT인지 확인합니다.
4. [`db/schema.sql`](../db/schema.sql)의 네 테이블과 RLS 및 insert/select/update policy가 모두
   적용됐는지 확인합니다.
5. Supabase API logs에서 `Invalid JWT`, RLS, 테이블 없음 오류를 확인합니다.
6. 원인을 고친 뒤 `moa-transition flush`를 다시 실행합니다.

spool 파일을 수동으로 지우지 않습니다. 해결되지 않으면 secret을 제외한 `moa-setup --show`
결과와 spool의 `table` 이름, Supabase API 오류 유형만 공유합니다.
