# 계측 신뢰성 복구 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 원격 Supabase에 올라간 workflow 계측을 state별로 집계·평가할 수 있게, 세션 식별·측정 실패 표현·전송 신뢰성·state 어휘를 고칩니다.

**Architecture:** `scripts/transition.sh`가 상태 구간을 열고 닫으며 `scripts/telemetry.sh`가 적재와 전송을 맡는 현재 구조를 유지합니다. 세션 식별을 환경변수 대신 hook payload로 옮기고, 측정·전송 실패를 0이나 침묵 대신 명시적인 값과 로그로 표현합니다. state 어휘는 `registry/states.json` 사전으로 정규화하되 거부하지 않습니다.

**Tech Stack:** bash 4+, `jq`, `openssl`, `curl`, Supabase PostgREST, `scripts/selfcheck.sh`(이 레포의 테스트 하네스)

**Spec:** `docs/specs/2026-08-31-telemetry-reliability.md`

## Global Constraints

- `scripts/telemetry.sh`의 함수는 **어떤 경우에도 0이 아닌 값으로 끝나지 않습니다.** 계측 실패가 에이전트의 본 작업을 막으면 안 됩니다. (파일 상단 주석의 계약)
- hook은 timeout 5초 안에 끝나야 합니다 (`hooks/claude-hooks.json`, `hooks/codex-hooks.json`). **hook 경로에서 행 단위 재시도를 하지 않습니다.**
- `MOA_SUPABASE_URL`·`MOA_SUPABASE_KEY`는 어떤 로그에도 남기지 않습니다.
- 세션 저장 경로에는 사용자 절대경로 대신 `$HOME` 기준 경로만 씁니다 (`portable_path`). 기존 selfcheck가 이를 검사합니다.
- `MOA_WORKFLOW_KEY`는 언제나 최우선 override로 남습니다. 기존 selfcheck 다수가 이 값에 의존합니다.
- 테스트는 `bash scripts/selfcheck.sh`로 전부 돌립니다. 새 검사는 기존 `head_ "..."` 섹션 스타일을 따르고 `ok`/`bad` 헬퍼를 씁니다.
- 커밋 메시지는 한국어 존댓말 요약 한 줄로 시작합니다 (`rules/writing-style.md`, 기존 git log 관례).

## File Structure

| 파일 | 책임 | 변경 |
|---|---|---|
| `scripts/telemetry.sh` | 적재·전송·transcript 추출 | 수정 (Task 1, 5, 6) |
| `scripts/transition.sh` | 세션·구간 수명주기, CLI | 수정 (Task 2, 3, 4, 5, 6, 7, 8) |
| `registry/states.json` | state canonical 사전과 alias | **신규** (Task 7) |
| `db/schema.sql` | 최신 스키마 정의 | 수정 (Task 9) |
| `db/migrations/002-schema-v3.sql` | 기존 프로젝트용 멱등 마이그레이션 | **신규** (Task 9) |
| `docs/supabase-telemetry.md` | 운영 문서 | 수정 (Task 1, 9) |
| `scripts/selfcheck.sh` | 회귀 검사 | 수정 (모든 Task) |

---

### Task 1: 전송 상태를 확인하고 실패를 분류한다

`push_table()`이 HTTP 상태를 안 봐서 거절된 배치도 `sent.jsonl`로 넘어가 영구 유실됩니다.

**Files:**
- Modify: `scripts/telemetry.sh:174-197` (`push_table`, `push_spool`)
- Modify: `scripts/transition.sh:345-348` (`flush` 케이스)
- Modify: `docs/supabase-telemetry.md` (실패와 재전송 절)
- Test: `scripts/selfcheck.sh` (`head_ "전송이 실패하면 spool 이 그대로 남는다"` 아래)

**Interfaces:**
- Produces: `push_spool [rows]` — 인자 `rows`를 주면 배치 실패 시 행 단위로 재시도합니다. 인자가 없으면 배치만 시도합니다 (hook 경로).
- Produces: `$store/push.log` — `시각\t테이블\t행수\tHTTP코드` TSV
- Produces: `$store/rejected.jsonl` — `{table,row,rejected_at,http_code,response}`

- [ ] **Step 1: 실패 분류 검사를 selfcheck에 먼저 쓴다**

`scripts/selfcheck.sh`의 `head_ "전송이 실패하면 spool 이 그대로 남는다"` 블록 **바로 뒤**, `head_ "전송 실패에도 상태 전환이 된다"` **앞**에 넣습니다.

```bash
head_ "HTTP 상태에 따라 spool 을 다르게 처리한다"
# curl 은 HTTP 400 에도 exit 0 으로 끝납니다. 상태 코드를 안 보면 거절된 배치가
# sent.jsonl 로 넘어가 영구 유실됩니다. 이 검사가 그 회귀를 잡습니다.
stub_bin="$mt/stubbin"; mkdir -p "$stub_bin"
make_curl_stub() {
  cat >"$stub_bin/curl" <<STUB
#!/usr/bin/env bash
# -o <file> 로 지정된 본문 파일에 응답을 쓰고 -w 형식 대신 코드를 그대로 냅니다.
out=""
while [ \$# -gt 0 ]; do
  case "\$1" in -o) out="\$2"; shift ;; esac
  shift
done
cat >/dev/null
[ -z "\$out" ] || printf 'stub body' >"\$out"
printf '%s' "$1"
STUB
  chmod 755 "$stub_bin/curl"
}

run_push() {
  local d="$1"
  PATH="$stub_bin:$PATH" MOA_WORKFLOW_DIR="$d" MOA_WORKFLOW_KEY=stub \
    MOA_SUPABASE_URL="https://stub.invalid" MOA_SUPABASE_KEY=dummy \
    "$S/transition.sh" flush >/dev/null 2>&1
}

seed_spool() {
  mkdir -p "$1"
  printf '%s\n' \
    '{"table":"interval","row":{"interval_id":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","state":"x","scope":"y"}}' \
    >"$1/spool.jsonl"
}

d400="$mt/http400"; seed_spool "$d400"; make_curl_stub 400; run_push "$d400"
[ -s "$d400/rejected.jsonl" ] \
  && ok "4xx 는 rejected.jsonl 로 간다" || bad "4xx 행이 rejected.jsonl 에 없습니다"
[ ! -s "$d400/sent.jsonl" ] \
  && ok "4xx 는 sent.jsonl 로 가지 않는다" || bad "거절된 행이 sent.jsonl 로 넘어갔습니다"
[ ! -s "$d400/spool.jsonl" ] \
  && ok "4xx 는 spool 에서 빠진다" || bad "영구 실패가 spool 에 남아 계속 재시도됩니다"
jq -e '.http_code == "400" and (.table == "interval")' "$d400/rejected.jsonl" >/dev/null 2>&1 \
  && ok "거절 기록에 테이블과 HTTP 코드가 있다" || bad "거절 기록이 비었습니다"

d500="$mt/http500"; seed_spool "$d500"; make_curl_stub 500; run_push "$d500"
[ -s "$d500/spool.jsonl" ] \
  && ok "5xx 는 spool 에 남아 재시도된다" || bad "일시 실패인데 spool 이 비었습니다"
[ ! -s "$d500/sent.jsonl" ] \
  && ok "5xx 는 sent.jsonl 로 가지 않는다" || bad "실패한 행이 sent.jsonl 로 넘어갔습니다"

d201="$mt/http201"; seed_spool "$d201"; make_curl_stub 201; run_push "$d201"
[ -s "$d201/sent.jsonl" ] \
  && ok "2xx 만 sent.jsonl 로 간다" || bad "성공한 행이 sent.jsonl 에 없습니다"
[ ! -s "$d201/spool.jsonl" ] \
  && ok "2xx 는 spool 에서 빠진다" || bad "성공했는데 spool 에 남았습니다"

[ -s "$d400/push.log" ] && awk -F'\t' '$2=="interval" && $4=="400"' "$d400/push.log" | grep -q . \
  && ok "전송 로그에 테이블과 HTTP 코드가 남는다" || bad "push.log 가 없거나 코드가 없습니다"
if grep -q 'dummy' "$d400/push.log" 2>/dev/null; then
  bad "push.log 에 자격증명이 남습니다"
else
  ok "push.log 는 자격증명을 남기지 않음"
fi
rm -rf "$stub_bin"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A20 'HTTP 상태에 따라'`
Expected: `❌ 4xx 행이 rejected.jsonl 에 없습니다` 등 다수 실패

- [ ] **Step 3: `push_table`을 상태 확인 버전으로 바꾼다**

`scripts/telemetry.sh`에서 기존 `push_table()`과 `push_spool()`을 **통째로 아래로 교체**합니다.

```sh
push_log() {
  printf '%s\t%s\t%s\t%s\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" "$3" >>"$store/push.log" 2>/dev/null
  return 0
}

# 표준입력의 JSON 배열을 보내고 HTTP 상태 코드만 표준출력에 냅니다. 본문은 $2 에 씁니다.
# curl 은 HTTP 400 에도 exit 0 으로 끝나므로 코드를 직접 봐야 합니다.
post_rows() {
  local table="$1" body_file="$2" code
  code="$(curl -sS -o "$body_file" -w '%{http_code}' \
    -X POST "$MOA_SUPABASE_URL/rest/v1/$table" \
    --connect-timeout 1 --max-time 5 \
    -H "apikey: $MOA_SUPABASE_KEY" \
    -H "Authorization: Bearer $MOA_SUPABASE_KEY" \
    -H "Content-Type: application/json" \
    -H "Prefer: resolution=merge-duplicates" \
    --data-binary @- 2>/dev/null)"
  printf '%s' "${code:-000}"
  return 0
}

# 배치가 거절되면 한 행 때문에 배치 전체를 잃지 않도록 행 단위로 다시 보냅니다.
# hook 경로에서는 호출하지 않습니다 — hook timeout 이 5초입니다.
push_rows_individually() {
  local table="$1" rows="$2" n i row code body keep sent rej tmp
  n="$(printf '%s' "$rows" | jq 'length' 2>/dev/null)" || return 0
  [ -n "$n" ] && [ "$n" -gt 0 ] 2>/dev/null || return 0
  keep="$(mktemp "$store/.keep.XXXXXX")" || return 0
  sent="$(mktemp "$store/.newsent.XXXXXX")" || { rm -f "$keep"; return 0; }
  rej="$(mktemp "$store/.newrej.XXXXXX")" || { rm -f "$keep" "$sent"; return 0; }
  i=0
  while [ "$i" -lt "$n" ]; do
    row="$(printf '%s' "$rows" | jq -c ".[$i]" 2>/dev/null)"
    if [ -z "$row" ]; then i=$(( i + 1 )); continue; fi
    body="$(mktemp "$store/.body.XXXXXX")" || break
    code="$(printf '[%s]' "$row" | post_rows "$table" "$body")"
    push_log "$table" 1 "$code"
    case "$code" in
      2??) jq -nc --arg t "$table" --argjson r "$row" \
             '{table:$t,row:$r}' >>"$sent" 2>/dev/null ;;
      4??) jq -nc --arg t "$table" --argjson r "$row" --arg code "$code" \
             --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
             --arg body "$(head -c 500 "$body" 2>/dev/null)" \
             '{table:$t,row:$r,rejected_at:$at,http_code:$code,response:$body}' \
             >>"$rej" 2>/dev/null ;;
      *)   jq -nc --arg t "$table" --argjson r "$row" \
             '{table:$t,row:$r}' >>"$keep" 2>/dev/null ;;
    esac
    rm -f "$body"
    i=$(( i + 1 ))
  done
  cat "$sent" >>"$sent_file" 2>/dev/null
  cat "$rej" >>"$store/rejected.jsonl" 2>/dev/null
  tmp="$(mktemp "$store/.spool.XXXXXX")" || { rm -f "$keep" "$sent" "$rej"; return 0; }
  { jq -c --arg t "$table" 'select(.table != $t)' "$spool_file" 2>/dev/null
    cat "$keep" 2>/dev/null; } >"$tmp" 2>/dev/null
  mv "$tmp" "$spool_file" 2>/dev/null || rm -f "$tmp"
  rm -f "$keep" "$sent" "$rej"
  return 0
}

# retry_rows 가 "rows" 면 배치 실패 시 행 단위로 재시도합니다.
push_table() {
  local table="$1" retry_rows="${2:-}" rows count body code
  rows="$(spool_rows "$table")"
  [ "$rows" != "[]" ] || return 0
  count="$(printf '%s' "$rows" | jq 'length' 2>/dev/null)" || count=0
  body="$(mktemp "$store/.body.XXXXXX")" || return 0
  code="$(printf '%s' "$rows" | post_rows "$table" "$body")"
  rm -f "$body"
  push_log "$table" "$count" "$code"
  case "$code" in
    2??) spool_drop "$table"; return 0 ;;
  esac
  [ "$retry_rows" = rows ] || return 0
  push_rows_individually "$table" "$rows"
  return 0
}

push_spool() {
  local retry_rows="${1:-}" t
  load_credentials
  [ -n "${MOA_SUPABASE_URL:-}" ] && [ -n "${MOA_SUPABASE_KEY:-}" ] || return 0
  [ -s "$spool_file" ] || return 0
  for t in session interval interval_skill interval_subagent; do
    push_table "$t" "$retry_rows"
  done
  return 0
}
```

- [ ] **Step 4: `flush`가 행 단위 재시도를 켜고 로그를 요약한다**

`scripts/transition.sh`의 `flush)` 케이스를 교체합니다.

```sh
flush)
  push_spool rows
  printf 'spool: %s\n' "$([ -r "$spool_file" ] && wc -l <"$spool_file" || printf 0)"
  printf 'rejected: %s\n' "$([ -r "$store/rejected.jsonl" ] && wc -l <"$store/rejected.jsonl" || printf 0)"
  if [ -r "$store/push.log" ]; then
    printf '최근 전송\n'
    tail -10 "$store/push.log" | awk -F'\t' '{printf "  %s  %-18s %4s행  HTTP %s\n", $1, $2, $3, $4}'
  fi
  ;;
```

- [ ] **Step 5: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.` — 특히 기존 `전송 실패는 sent.jsonl 을 만들지 않는다`와 새 6개 검사가 모두 ✅

- [ ] **Step 6: 문서를 코드에 맞춘다**

`docs/supabase-telemetry.md`의 `## 실패와 재전송` 절에서 기존 두 번째 불릿(`성공한 테이블의 줄만 sent.jsonl로 옮깁니다…`)을 아래로 교체합니다.

```markdown
- HTTP 2xx 를 받은 테이블의 줄만 `sent.jsonl`로 옮깁니다.
- 4xx(영구 실패)는 `rejected.jsonl`로 옮기고 응답 본문 앞 500자를 함께 남깁니다. 다시 보내지
  않습니다. 원인을 고친 뒤 그 파일의 `row`만 `spool.jsonl`로 되돌려 재전송합니다.
- 5xx와 네트워크 실패는 `spool.jsonl`에 남겨 다음 `SessionStart`, 상태 전환, `flush`에서
  재시도합니다.
- 전송 시도는 `push.log`에 `시각·테이블·행수·HTTP 코드`로 남습니다. 자격증명은 남기지 않습니다.
- `moa-transition flush`는 배치가 거절되면 **행 단위로 다시 보냅니다.** 한 행이 잘못돼 배치
  전체를 잃지 않게 합니다. hook 경로에서는 5초 timeout 때문에 배치만 시도합니다.
```

- [ ] **Step 7: 커밋**

```bash
git add scripts/telemetry.sh scripts/transition.sh scripts/selfcheck.sh docs/supabase-telemetry.md
git commit -m "fix: 전송 HTTP 상태를 확인해 조용한 유실을 없앱니다

curl 은 HTTP 400 에도 exit 0 으로 끝나 거절된 배치가 sent.jsonl 로 넘어가
영구 유실됐습니다. 2xx 만 sent 로 옮기고 4xx 는 rejected.jsonl 로, 5xx 는
spool 에 남깁니다. flush 는 배치가 거절되면 행 단위로 재시도합니다."
```

---

### Task 2: 세션 디렉터리 해석을 함수로 분리한다

`dir`·`session`·`active`가 스크립트 상단에서 한 번 고정돼 payload를 못 씁니다. Task 3의 전제입니다.

**Files:**
- Modify: `scripts/transition.sh:24-42` (`run_key`, `dir`/`session`/`active` 정의)
- Test: `scripts/selfcheck.sh` (`head_ "에이전트별 저장 키"`)

**Interfaces:**
- Produces: `cwd_hash()` → `cwd-<숫자>`
- Produces: `set_dir <key>` → 전역 `dir`, `session`, `active`를 설정
- Produces: `start_key()` → `<키>\t<출처>` (출처: `hook` | `index` | `orphan`)
- Consumes(Task 3): `hook_key <payload_session_id>` → `<키>`

- [ ] **Step 1: 환경변수 없이도 키가 갈리는지 보는 검사를 추가한다**

`scripts/selfcheck.sh`의 `head_ "에이전트별 저장 키"` 블록에서 `rm -rf "$kt"` **바로 앞**에 넣습니다.

```bash
# Codex 는 CODEX_SESSION_ID 를 프로세스 환경에 넣지 않습니다. 셋 다 비면 예전에는
# 모든 세션이 cwd 해시 하나를 공유해 서로의 session.json 을 덮어썼습니다.
key_bare="$(key_of)"
case "$key_bare" in
  *cwd-*) ok "환경변수가 전부 없으면 cwd 키로 떨어진다" ;;
  *) bad "환경변수가 없을 때 키가 cwd 기반이 아닙니다: $key_bare" ;;
esac
```

- [ ] **Step 2: 검사를 돌려 현재 통과함을 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A10 '에이전트별 저장 키'`
Expected: 모두 ✅ — 이 검사는 리팩터링이 기존 동작을 깨지 않는지 보는 안전망입니다.

- [ ] **Step 3: `run_key`를 세 함수로 나눈다**

`scripts/transition.sh`에서 `run_key()` 정의와 그 아래 세 줄을 교체합니다.

기존:
```sh
run_key() {
  local raw
  raw="${MOA_WORKFLOW_KEY:-}"
  [ -n "$raw" ] || raw="${CLAUDE_CODE_SESSION_ID:-}"
  [ -n "$raw" ] || raw="${CODEX_SESSION_ID:-}"
  [ -n "$raw" ] || raw="cwd-$(printf '%s' "${PWD:-unknown}" | cksum | awk '{print $1}')"
  printf '%s' "$raw" | tr -c 'A-Za-z0-9._-' '_'
}

dir="$store/$(run_key)"
session="$dir/session.json"
active="$dir/active.json"
```

새로:
```sh
index_dir="$store/index"

cwd_hash() {
  printf 'cwd-%s' "$(printf '%s' "${PWD:-unknown}" | cksum | awk '{print $1}')"
}

index_file() { printf '%s/%s' "$index_dir" "$(cwd_hash)"; }

sanitize_key() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }

set_dir() {
  dir="$store/$(sanitize_key "$1")"
  session="$dir/session.json"
  active="$dir/active.json"
}

# hook 은 payload 의 session_id 를 권위 있는 값으로 씁니다. Codex 가 CODEX_SESSION_ID 를
# 환경에 넣지 않아, 환경변수만 보면 한 머신의 모든 Codex 세션이 cwd 해시 하나를 공유합니다.
hook_key() {
  local payload_id="${1:-}"
  if [ -n "${MOA_WORKFLOW_KEY:-}" ]; then printf '%s' "$MOA_WORKFLOW_KEY"; return 0; fi
  if [ -n "$payload_id" ] && [ "$payload_id" != "-" ]; then printf '%s' "$payload_id"; return 0; fi
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then printf '%s' "$CLAUDE_CODE_SESSION_ID"; return 0; fi
  if [ -n "${CODEX_SESSION_ID:-}" ]; then printf '%s' "$CODEX_SESSION_ID"; return 0; fi
  cwd_hash
}

# payload 가 없는 CLI 경로입니다. hook 이 남긴 index 를 마지막 단서로 씁니다.
start_key() {
  local k
  if [ -n "${MOA_WORKFLOW_KEY:-}" ]; then printf '%s\thook' "$MOA_WORKFLOW_KEY"; return 0; fi
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then printf '%s\thook' "$CLAUDE_CODE_SESSION_ID"; return 0; fi
  if [ -n "${CODEX_SESSION_ID:-}" ]; then printf '%s\thook' "$CODEX_SESSION_ID"; return 0; fi
  k="$(cat "$(index_file)" 2>/dev/null)"
  if [ -n "$k" ]; then printf '%s\tindex' "$k"; return 0; fi
  printf '%s\torphan' "$(cwd_hash)"
}

IFS=$'\t' read -r session_key session_source < <(start_key)
set_dir "$session_key"
```

- [ ] **Step 4: 전체 검사를 돌린다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.` — 순수 리팩터링이라 기존 검사가 전부 유지돼야 합니다.

- [ ] **Step 5: 커밋**

```bash
git add scripts/transition.sh scripts/selfcheck.sh
git commit -m "refactor: 세션 디렉터리 해석을 함수로 분리합니다

run_key 를 hook_key 와 start_key 로 나눠 hook 이 payload 를 쓸 수 있게
자리를 만듭니다. 동작은 그대로입니다."
```

---

### Task 3: hook이 payload의 session_id로 디렉터리를 정하고 index를 남긴다

**Files:**
- Modify: `scripts/transition.sh` (`hook-start`, `hook-end`, `hook-subagent-start`, `hook-subagent-stop` 케이스)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Consumes: `hook_key`, `set_dir`, `index_file` (Task 2)
- Produces: `$store/index/<cwd-해시>` 파일 — 내용은 세션 키 한 줄
- Produces: `session.json`에 `startedAtEpoch` 필드 추가 (Task 4의 staleness 판정이 씁니다)

- [ ] **Step 1: 검사를 먼저 쓴다**

`scripts/selfcheck.sh`의 `head_ "옛 스키마 상태 파일"` 블록 **바로 앞**에 넣습니다.

```bash
head_ "세션 디렉터리는 payload 의 session_id 를 따른다"
# Codex 는 CODEX_SESSION_ID 를 주지 않습니다. 환경변수만 보면 한 머신의 모든 Codex
# 세션이 cwd 해시 디렉터리 하나를 공유하며 서로의 session.json 을 덮어썼습니다.
pt="$mt/payload"; mkdir -p "$pt/workflow"
hook_bare() {
  jq -nc --arg id "$1" --arg path "$2" --arg cwd "$3" \
    '{hook_event_name:"SessionStart",session_id:$id,transcript_path:$path,cwd:$cwd}' \
  | env -u MOA_WORKFLOW_KEY -u CLAUDE_CODE_SESSION_ID -u CODEX_SESSION_ID \
      HOME="$test_home" MOA_WORKFLOW_DIR="$pt/workflow" MOA_LAUNCHER_DIR="$pt/bin" \
      "$S/transition.sh" hook-start codex >/dev/null 2>&1
}
hook_bare 01a0aaaa-0000-7000-8000-000000000001 "-" "$claude_cwd"
hook_bare 01a0bbbb-0000-7000-8000-000000000002 "-" "$claude_cwd"
[ -r "$pt/workflow/01a0aaaa-0000-7000-8000-000000000001/session.json" ] \
  && [ -r "$pt/workflow/01a0bbbb-0000-7000-8000-000000000002/session.json" ] \
  && ok "환경변수 없이도 Codex 세션마다 디렉터리가 갈린다" \
  || bad "Codex 세션이 디렉터리를 공유합니다"
if ls -d "$pt/workflow"/cwd-* >/dev/null 2>&1; then
  bad "payload 가 있는데 cwd 해시 디렉터리를 만들었습니다"
else
  ok "payload 가 있으면 cwd 해시 디렉터리를 만들지 않음"
fi
# hook 은 selfcheck 와 같은 PWD 에서 돌므로 여기서 같은 방식으로 키를 만듭니다.
idx_key="cwd-$(printf '%s' "$PWD" | cksum | awk '{print $1}')"
[ "$(cat "$pt/workflow/index/$idx_key" 2>/dev/null)" \
  = 01a0bbbb-0000-7000-8000-000000000002 ] \
  && ok "hook 이 cwd 별 index 에 최신 session_id 를 남긴다" \
  || bad "cwd 별 index 가 없거나 최신이 아닙니다"
jq -e '.startedAtEpoch | type == "number"' \
  "$pt/workflow/01a0bbbb-0000-7000-8000-000000000002/session.json" >/dev/null 2>&1 \
  && ok "session 에 startedAtEpoch 가 있다" || bad "session 에 startedAtEpoch 가 없습니다"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A12 '세션 디렉터리는 payload'`
Expected: `❌ Codex 세션이 디렉터리를 공유합니다`

- [ ] **Step 3: `hook-start`가 payload로 디렉터리를 정한다**

`scripts/transition.sh`의 `hook-start)` 케이스에서 `cwd="$(portable_path "$cwd")"` **바로 다음 줄**에 넣습니다.

```sh
  set_dir "$(hook_key "$session_id")"
  mkdir -p "$index_dir" 2>/dev/null \
    && printf '%s\n' "$(hook_key "$session_id")" >"$index_file" 2>/dev/null
```

- [ ] **Step 4: `session.json`에 `startedAtEpoch`를 넣는다**

같은 케이스의 `jq -n --arg runtime "$runtime" …` 호출을 교체합니다.

```sh
  jq -n --arg runtime "$runtime" --arg sessionId "$session_id" \
    --arg transcriptPath "$transcript" --arg cwd "$cwd" --arg at "$started_at" \
    --argjson epoch "$(date +%s)" \
    --argjson telemetry "$session_row" \
    '{version:1,runtime:$runtime,sessionId:$sessionId,transcriptPath:$transcriptPath,
      cwd:$cwd,startedAt:$at,startedAtEpoch:$epoch,telemetry:$telemetry}' \
    | atomic_json "$session"
```

- [ ] **Step 5: 나머지 hook 세 개도 payload를 따르게 한다**

`hook-end)` 케이스의 `payload="$(cat)" || exit 0` **다음 줄**에 넣습니다.

```sh
  set_dir "$(hook_key "$(printf '%s' "$payload" | jq -r '.session_id // "-"' 2>/dev/null)")"
```

`hook-subagent-start)`와 `hook-subagent-stop)` 케이스에도 각각 `payload="$(cat)" || exit 0` 다음 줄에 같은 한 줄을 넣습니다.

- [ ] **Step 6: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.`

- [ ] **Step 7: 커밋**

```bash
git add scripts/transition.sh scripts/selfcheck.sh
git commit -m "fix: hook 이 payload 의 session_id 로 세션을 식별합니다

Codex 는 CODEX_SESSION_ID 를 환경에 넣지 않아 한 머신의 모든 Codex 세션이
cwd 해시 디렉터리 하나를 공유하며 서로의 session.json 을 덮어썼습니다.
그 결과 interval 이 남의 옛 session_id 에 귀속되고 남의 transcript 를
읽었습니다. hook 은 이제 payload 를 쓰고 cwd 별 index 를 남깁니다."
```

---

### Task 4: `start`가 index로 세션을 찾고 오래된 세션에는 붙지 않는다

**Files:**
- Modify: `scripts/transition.sh` (`start` 케이스, `close_active`)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Consumes: `start_key`가 채운 전역 `session_key`, `session_source` (Task 2)
- Produces: `active.json`에 `sessionSource` 필드
- Produces: `interval` 행에 `session_source` 컬럼, `session_id`는 orphan일 때 `null`
- 환경변수: `MOA_SESSION_MAX_AGE` (기본 `43200` = 12h)

- [ ] **Step 1: 검사를 먼저 쓴다**

Task 3에서 추가한 `head_ "세션 디렉터리는 payload 의 session_id 를 따른다"` 블록 **끝**에 이어 붙입니다.

```bash
head_ "start 가 index 로 세션을 찾고 오래된 세션은 버린다"
start_bare() {
  ( cd "$claude_cwd" && env -u MOA_WORKFLOW_KEY -u CLAUDE_CODE_SESSION_ID -u CODEX_SESSION_ID \
      HOME="$test_home" MOA_WORKFLOW_DIR="$1" \
      "$S/transition.sh" start --state "$2" --scope IDX >/dev/null 2>&1 )
}
it="$mt/index-test"; mkdir -p "$it/index"
cwd_key="$(cd "$claude_cwd" && printf 'cwd-%s' "$(printf '%s' "$PWD" | cksum | awk '{print $1}')")"
mkdir -p "$it/sess-fresh"
jq -nc --argjson epoch "$(date +%s)" \
  '{version:1,runtime:"codex",sessionId:"sess-fresh",transcriptPath:"-",cwd:"-",
    startedAt:"2026-08-31T00:00:00Z",startedAtEpoch:$epoch}' >"$it/sess-fresh/session.json"
printf 'sess-fresh\n' >"$it/index/$cwd_key"
start_bare "$it" implementing
start_bare "$it" testing
jq -e 'select(.table == "interval") | .row
  | select(.state == "implementing")
  | .session_id == "sess-fresh" and .session_source == "index"' \
  "$it/spool.jsonl" >/dev/null 2>&1 \
  && ok "index 로 최근 세션을 찾아 붙는다" || bad "index 로 세션을 못 찾았습니다"

ot="$mt/orphan-test"; mkdir -p "$ot/index" "$ot/sess-old"
jq -nc --argjson epoch "$(( $(date +%s) - 200000 ))" \
  '{version:1,runtime:"codex",sessionId:"sess-old",transcriptPath:"-",cwd:"-",
    startedAt:"2026-08-24T00:00:00Z",startedAtEpoch:$epoch}' >"$ot/sess-old/session.json"
printf 'sess-old\n' >"$ot/index/$cwd_key"
start_bare "$ot" implementing
start_bare "$ot" testing
jq -e 'select(.table == "interval") | .row
  | select(.state == "implementing")
  | .session_id == null and .session_source == "orphan"' \
  "$ot/spool.jsonl" >/dev/null 2>&1 \
  && ok "12시간 넘은 세션에는 붙지 않고 orphan 으로 남긴다" \
  || bad "오래된 남의 세션에 구간이 잘못 귀속됩니다"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A6 'start 가 index 로'`
Expected: `❌ index 로 세션을 못 찾았습니다`

- [ ] **Step 3: staleness 판정을 넣는다**

`scripts/transition.sh`에서 `valid_state()` 정의 **바로 뒤**에 넣습니다.

```sh
# index 로 찾은 세션이 남의 것일 수 있습니다. 너무 오래된 세션에는 붙지 않습니다.
# hook 이나 명시적 키로 찾은 세션에는 이 가드를 적용하지 않습니다.
resolve_session_source() {
  local source="$1" epoch age
  [ "$source" = index ] || { printf '%s' "$source"; return 0; }
  epoch="$(jq -r '.startedAtEpoch // empty' "$session" 2>/dev/null)"
  [ -n "$epoch" ] || { printf 'orphan'; return 0; }
  age=$(( $(date +%s) - epoch ))
  if [ "$age" -gt "${MOA_SESSION_MAX_AGE:-43200}" ]; then
    printf 'orphan'
  else
    printf 'index'
  fi
  return 0
}
```

- [ ] **Step 4: `start`가 출처를 판정해 active에 기록한다**

`start)` 케이스에서 아래 블록을
```sh
  runtime=unknown; session_id=-; transcript=-; cwd=-
  if [ -r "$session" ]; then
    runtime="$(jq -r '.runtime // "unknown"' "$session")"
    session_id="$(jq -r '.sessionId // "-"' "$session")"
    transcript="$(jq -r '.transcriptPath // "-"' "$session")"
    cwd="$(jq -r '.cwd // "-"' "$session")"
  fi
```
아래로 교체합니다.
```sh
  runtime=unknown; session_id=-; transcript=-; cwd=-
  resolved_source="$(resolve_session_source "$session_source")"
  if [ "$resolved_source" != orphan ] && [ -r "$session" ]; then
    runtime="$(jq -r '.runtime // "unknown"' "$session")"
    session_id="$(jq -r '.sessionId // "-"' "$session")"
    transcript="$(jq -r '.transcriptPath // "-"' "$session")"
    cwd="$(jq -r '.cwd // "-"' "$session")"
  fi
```

그리고 같은 케이스에서 `active.json`을 쓰는 `jq -n` 호출에 `--arg sessionSource "$resolved_source"`를 추가하고 객체에 `sessionSource:$sessionSource,`를 `seq:$seq,` 뒤에 넣습니다.

- [ ] **Step 5: `close_active`가 `session_source`를 싣고 orphan은 session_id를 null로 보낸다**

`close_active()`에서 `seq="$(jq -r '.seq // 0' "$active")"` **다음 줄**에 넣습니다.
```sh
  src="$(jq -r '.sessionSource // "hook"' "$active")"
```

같은 함수의 `spool_append interval "$(jq -nc …)"` 호출에서 `--arg session_id "$session_id"` 뒤에 `--arg session_source "$src"`를 추가하고, 객체 본문의 `session_id:$session_id,`를 아래로 바꿉니다.
```
      session_id:(if $session_id == "-" or $session_source == "orphan" then null else $session_id end),
      session_source:$session_source,
```

- [ ] **Step 6: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.`

- [ ] **Step 7: 커밋**

```bash
git add scripts/transition.sh scripts/selfcheck.sh
git commit -m "fix: start 가 index 로 세션을 찾고 오래된 세션은 버립니다

payload 가 없는 CLI 경로는 hook 이 남긴 cwd 별 index 로 세션을 찾습니다.
12시간이 넘은 세션은 남의 것으로 보고 붙지 않으며 그 구간은 session_id 를
null 로, session_source 를 orphan 으로 남깁니다."
```

---

### Task 5: 측정 실패를 0이 아니라 NULL로 기록한다

**Files:**
- Modify: `scripts/transition.sh` (`usage_for`, `start` 케이스, `close_active`)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Produces: `usage_for` 종료 코드 — `0` 성공, `3` transcript 경로 없음, `4` 읽을 수 없음
- Produces: `active.json`에 `baselineSource` 필드
- Produces: `interval.usage_source` — `ok` | `unreadable` | `no-transcript` | `codex-total`
- Produces: `usage_source`가 `ok`·`codex-total`이 아니면 `input`·`output`·`cached`·`cache_write`가 `null`

- [ ] **Step 1: 검사를 먼저 쓴다**

Task 4의 블록 **끝**에 이어 붙입니다.

```bash
head_ "측정 실패는 0 이 아니라 NULL 이다"
ut="$mt/usage-test"; mkdir -p "$ut"
jq -nc '{hook_event_name:"SessionStart",session_id:"nousage",transcript_path:"-"}' \
  | MOA_WORKFLOW_DIR="$ut" MOA_WORKFLOW_KEY=nousage MOA_LAUNCHER_DIR="$mt/bin" \
    "$S/transition.sh" hook-start claude >/dev/null 2>&1
MOA_WORKFLOW_DIR="$ut" MOA_WORKFLOW_KEY=nousage \
  "$S/transition.sh" start --state implementing --scope U-1 >/dev/null 2>&1
MOA_WORKFLOW_DIR="$ut" MOA_WORKFLOW_KEY=nousage \
  "$S/transition.sh" start --state testing --scope U-1 >/dev/null 2>&1
jq -e 'select(.table == "interval") | .row
  | select(.state == "implementing")
  | .input == null and .output == null and .cached == null and .cache_write == null
    and .usage_source == "no-transcript"' \
  "$ut/spool.jsonl" >/dev/null 2>&1 \
  && ok "transcript 가 없으면 토큰이 NULL 이고 usage_source 가 no-transcript 다" \
  || bad "못 잰 토큰이 0 으로 기록됩니다"

gt="$mt/usage-gone"; mkdir -p "$gt"
jq -nc --arg p "$mt/does-not-exist.jsonl" \
  '{hook_event_name:"SessionStart",session_id:"gone",transcript_path:$p}' \
  | MOA_WORKFLOW_DIR="$gt" MOA_WORKFLOW_KEY=gone MOA_LAUNCHER_DIR="$mt/bin" \
    "$S/transition.sh" hook-start claude >/dev/null 2>&1
MOA_WORKFLOW_DIR="$gt" MOA_WORKFLOW_KEY=gone \
  "$S/transition.sh" start --state implementing --scope U-2 >/dev/null 2>&1
MOA_WORKFLOW_DIR="$gt" MOA_WORKFLOW_KEY=gone \
  "$S/transition.sh" start --state testing --scope U-2 >/dev/null 2>&1
jq -e 'select(.table == "interval") | .row
  | select(.state == "implementing") | .usage_source == "unreadable"' \
  "$gt/spool.jsonl" >/dev/null 2>&1 \
  && ok "transcript 를 못 읽으면 usage_source 가 unreadable 이다" \
  || bad "읽기 실패가 구분되지 않습니다"

jq -e 'select(.table == "interval") | .row
  | select(.session_id == "claude" and .state == "writing-a-prd")
  | .usage_source == "ok" and .input == 15' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "정상 측정은 usage_source 가 ok 다" || bad "정상 측정 표시가 없습니다"
jq -e 'select(.table == "interval") | .row
  | select(.session_id == "codex" and .state == "implementation")
  | .usage_source == "codex-total"' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "Codex 는 usage_source 가 codex-total 이다" || bad "Codex 측정 출처가 없습니다"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A8 '측정 실패는 0 이'`
Expected: `❌ 못 잰 토큰이 0 으로 기록됩니다`

- [ ] **Step 3: `usage_for`가 실패를 종료 코드로 알린다**

`scripts/transition.sh`의 `usage_for()`에서 아래 줄을
```sh
  [ "$main" != "-" ] && [ -r "$main" ] || { printf '0\t0\t0\t0\n'; return; }
```
아래로 교체합니다.
```sh
  if [ "$main" = "-" ]; then printf '0\t0\t0\t0\n'; return 3; fi
  if [ ! -r "$main" ]; then printf '0\t0\t0\t0\n'; return 4; fi
```

그리고 함수 맨 끝(`| awk -F'\t' … END {print a+0,b+0,c+0,d+0}'` 줄) **다음 줄**에 `return 0`을 넣습니다. codex 분기의 `tail -1` **다음 줄**에도 `return 0`을 넣습니다.

- [ ] **Step 4: 출처를 문자열로 바꾸는 헬퍼를 넣는다**

`usage_for()` 정의 **바로 뒤**에 넣습니다.

```sh
usage_source_of() {
  local runtime="$1" rc="$2"
  case "$rc" in
    0) [ "$runtime" = codex ] && printf 'codex-total' || printf 'ok' ;;
    3) printf 'no-transcript' ;;
    *) printf 'unreadable' ;;
  esac
  return 0
}
```

- [ ] **Step 5: `start`가 baseline 출처를 기록한다**

`start)` 케이스에서
```sh
  usage="$(usage_for "$runtime" "$transcript")"; [ -n "$usage" ] || usage=$'0\t0\t0\t0'
```
를 아래로 교체합니다.
```sh
  usage="$(usage_for "$runtime" "$transcript")"; usage_rc=$?
  [ -n "$usage" ] || usage=$'0\t0\t0\t0'
  baseline_source="$(usage_source_of "$runtime" "$usage_rc")"
```

같은 케이스의 `active.json` `jq -n` 호출에 `--arg baselineSource "$baseline_source"`를 추가하고 객체에 `baselineSource:$baselineSource,`를 `sessionSource:$sessionSource,` 뒤에 넣습니다.

- [ ] **Step 6: `close_active`가 토큰을 NULL로 보낸다**

`close_active()`에서
```sh
  current="$(usage_for "$runtime" "$transcript")"
  [ -n "$current" ] || current=$'0\t0\t0\t0'
```
를 아래로 교체합니다.
```sh
  current="$(usage_for "$runtime" "$transcript")"; usage_rc=$?
  [ -n "$current" ] || current=$'0\t0\t0\t0'
  usage_source="$(usage_source_of "$runtime" "$usage_rc")"
  baseline_source="$(jq -r '.baselineSource // "ok"' "$active")"
  # 시작이나 끝 중 하나라도 못 쟀으면 차이가 의미 없습니다.
  case "$baseline_source" in ok|codex-total) ;; *) usage_source="$baseline_source" ;; esac
```

그다음, 토큰 네 값이 채워진 **뒤**여야 하므로 아래 블록은 `read -r input output cached cache_write < <( … )` 호출이 끝나는 `      }')` 줄 **다음 줄**에 넣습니다.

```sh
  case "$usage_source" in
    ok|codex-total) tokens="$(jq -nc --argjson i "${input:-0}" --argjson o "${output:-0}" \
        --argjson c "${cached:-0}" --argjson w "${cache_write:-0}" \
        '{input:$i,output:$o,cached:$c,cache_write:$w}')" ;;
    *) tokens='{"input":null,"output":null,"cached":null,"cache_write":null}' ;;
  esac
```

그리고 `spool_append interval` 호출에서 네 토큰 인자(`--argjson input`·`--argjson output`·`--argjson cached`·`--argjson cache_write`)를 지우고 `--argjson tokens "$tokens"`와 `--arg usage_source "$usage_source"`를 추가합니다. 객체 본문에서
```
      seconds:$seconds,input:$input,output:$output,cached:$cached,cache_write:$cache_write,
```
를 아래로 바꿉니다.
```
      seconds:$seconds,usage_source:$usage_source,
```
그리고 객체 전체의 닫는 `}` 앞이 아니라 **객체 뒤**에 `+ $tokens`를 붙입니다. 즉 jq 필터의 마지막이 `… hook_errors:$hook_errors} + $tokens'`가 됩니다.

- [ ] **Step 7: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.` — 기존 `다음 상태 전환이 이전 Claude 구간을 저장`(`input == 15`)도 계속 통과해야 합니다.

- [ ] **Step 8: 커밋**

```bash
git add scripts/transition.sh scripts/selfcheck.sh
git commit -m "fix: 못 잰 토큰을 0 대신 NULL 로 기록합니다

usage_for 가 transcript 를 못 읽으면 조용히 0 을 써서 안 쓴 것과 못 잰 것이
구분되지 않았습니다. 229건 중 78건이 이 경우였습니다. 종료 코드로 실패를
알리고 usage_source 로 출처를 남깁니다."
```

---

### Task 6: 실작업 시간을 재고 방치된 구간을 stale로 표시한다

**Files:**
- Modify: `scripts/telemetry.sh` (새 함수 `active_seconds_for`)
- Modify: `scripts/transition.sh` (`close_active`)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Produces: `active_seconds_for <runtime> <transcript> <from> <to>` → 초 정수 또는 빈 문자열(종료 코드 1)
- Produces: `interval.active_seconds` (못 재면 `null`)
- Produces: `interval.outcome`에 `stale` 추가
- 환경변수: `MOA_STALE_SECONDS` (기본 `14400` = 4h)

- [ ] **Step 1: 검사를 먼저 쓴다**

`scripts/selfcheck.sh`의 `head_ "부가 추출"` 블록 **끝**(`codex_out` 검사 뒤)에 이어 붙입니다.

```bash
head_ "실작업 시간과 방치 구간"
as="$(MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"
  active_seconds_for claude "'"$et"'/tx.jsonl" 2026-08-24T00:00:00Z 2026-08-24T00:00:10Z')"
[ "$as" = 3 ] \
  && ok "창 안 첫 turn 과 마지막 turn 의 차이를 잰다" \
  || bad "active_seconds 가 3 이 아닙니다: '$as'"
as_missing="$(MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"
  active_seconds_for claude "'"$et"'/none.jsonl" 2026-08-24T00:00:00Z 2026-08-24T00:00:10Z')"
[ -z "$as_missing" ] \
  && ok "transcript 가 없으면 실작업 시간은 비어 있다" \
  || bad "없는 transcript 에서 값을 냈습니다: '$as_missing'"

st="$mt/stale-test"; mkdir -p "$st"
jq -nc '{hook_event_name:"SessionStart",session_id:"stale",transcript_path:"-"}' \
  | MOA_WORKFLOW_DIR="$st" MOA_WORKFLOW_KEY=stale MOA_LAUNCHER_DIR="$mt/bin" \
    "$S/transition.sh" hook-start claude >/dev/null 2>&1
MOA_WORKFLOW_DIR="$st" MOA_WORKFLOW_KEY=stale \
  "$S/transition.sh" start --state implementing --scope S-1 >/dev/null 2>&1
# 시작 시각을 과거로 돌려 벽시계만 긴 구간을 만듭니다.
jq --argjson e "$(( $(date +%s) - 90000 ))" '.startedAtEpoch = $e' \
  "$st/stale/active.json" >"$st/stale/active.tmp" && mv "$st/stale/active.tmp" "$st/stale/active.json"
MOA_WORKFLOW_DIR="$st" MOA_WORKFLOW_KEY=stale \
  "$S/transition.sh" start --state testing --scope S-1 >/dev/null 2>&1
jq -e 'select(.table == "interval") | .row
  | select(.state == "implementing") | .outcome == "stale" and .active_seconds == null' \
  "$st/spool.jsonl" >/dev/null 2>&1 \
  && ok "벽시계만 길고 실작업이 없으면 stale 이다" \
  || bad "방치된 구간이 stale 로 표시되지 않습니다"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A6 '실작업 시간과 방치'`
Expected: `❌ active_seconds 가 3 이 아닙니다: ''`

- [ ] **Step 3: `active_seconds_for`를 만든다**

`scripts/telemetry.sh`의 `skill_rows()` 정의 **바로 앞**에 넣습니다.

```sh
# 구간 안에서 turn 이 실제로 찍힌 첫 시각과 마지막 시각의 차이입니다. 벽시계 seconds 는
# 상태를 안 닫고 세션이 끝나면 며칠까지 늘어나므로 평가에 쓸 수 없습니다.
# date 파싱은 플랫폼마다 달라 jq 의 fromdateiso8601 을 씁니다.
active_seconds_for() {
  local runtime="$1" tx="$2" from="$3" to="$4" v
  tx="$(resolve_path "$tx")"
  [ "$runtime" = claude ] || return 1
  [ "$tx" != "-" ] && [ -r "$tx" ] || return 1
  v="$(jq -rs --arg f "${from:0:19}" --arg t "${to:0:19}" '
    [ .[] | (.timestamp // "")[0:19] | select(. != "" and . >= $f and . <= $t) ]
    | if length < 2 then empty
      else ((max + "Z" | fromdateiso8601) - (min + "Z" | fromdateiso8601))
      end' "$tx" 2>/dev/null)"
  [ -n "$v" ] || return 1
  printf '%s' "$v"
  return 0
}
```

- [ ] **Step 4: `close_active`가 실작업 시간과 stale을 싣는다**

`close_active()`의 `seconds=$(( $(date +%s) - started_epoch ))` **다음 줄**에 넣습니다.

```sh
  active_sec="$(active_seconds_for "$runtime" "$transcript" "$started" "$ended")" || active_sec=""
  if [ -n "$active_sec" ]; then
    active_json="$active_sec"
  else
    active_json=null
  fi
  # 벽시계는 긴데 실작업이 그 절반도 안 되면 상태를 안 닫고 방치한 구간입니다.
  if [ "$seconds" -gt "${MOA_STALE_SECONDS:-14400}" ] 2>/dev/null; then
    if [ -z "$active_sec" ] || [ "$active_sec" -lt $(( seconds / 2 )) ] 2>/dev/null; then
      outcome=stale
    fi
  fi
```

`spool_append interval` 호출에 `--argjson active_seconds "$active_json"`을 추가하고 객체의 `seconds:$seconds,` 뒤에 `active_seconds:$active_seconds,`를 넣습니다.

- [ ] **Step 5: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.`

- [ ] **Step 6: 커밋**

```bash
git add scripts/telemetry.sh scripts/transition.sh scripts/selfcheck.sh
git commit -m "feat: 실작업 시간을 재고 방치된 구간을 stale 로 표시합니다

벽시계 seconds 는 상태를 안 닫으면 며칠까지 늘어납니다. 실제로 160시간짜리
구간이 있었습니다. transcript 의 첫 turn 과 마지막 turn 차이를
active_seconds 로 따로 재고, 벽시계만 긴 구간은 outcome 을 stale 로 남깁니다."
```

---

### Task 7: state 사전으로 canonical 이름을 붙인다

**Files:**
- Create: `registry/states.json`
- Modify: `scripts/transition.sh` (`canonical_state`, `start` 케이스, `close_active`)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Produces: `canonical_state <raw>` → canonical 이름 또는 빈 문자열
- Produces: `active.json`에 `stateCanonical` 필드
- Produces: `interval.state_canonical` (미등록이면 `null`), `interval.state`는 입력 원본 보존

- [ ] **Step 1: 사전을 만든다**

Create `registry/states.json`:

```json
{
  "canonical": [
    "clarifying-decisions",
    "writing-a-prd",
    "writing-project-docs",
    "drafting-project-issues",
    "opening-a-project",
    "picking-up-an-issue",
    "decomposing-issues",
    "writing-a-spec",
    "writing-a-plan",
    "implementing",
    "testing",
    "reviewing",
    "writing-a-pr",
    "finalizing-an-issue",
    "verifying",
    "debugging"
  ],
  "alias": {
    "decide": "clarifying-decisions",
    "brainstorming": "clarifying-decisions",
    "prd": "writing-a-prd",
    "project-docs": "writing-project-docs",
    "draft-issues": "drafting-project-issues",
    "project": "opening-a-project",
    "issue": "picking-up-an-issue",
    "split": "decomposing-issues",
    "spec": "writing-a-spec",
    "plan": "writing-a-plan",
    "planning": "writing-a-plan",
    "writing-plans": "writing-a-plan",
    "implement": "implementing",
    "implementation": "implementing",
    "implementing-an-issue": "implementing",
    "test": "testing",
    "integration-test": "testing",
    "integration": "testing",
    "review": "reviewing",
    "code-review": "reviewing",
    "pr": "writing-a-pr",
    "pr-flow": "writing-a-pr",
    "delivery": "writing-a-pr",
    "finalize": "finalizing-an-issue",
    "merge": "finalizing-an-issue",
    "verification": "verifying",
    "verification-before-completion": "verifying",
    "systematic-debugging": "debugging",
    "documentation": "writing-project-docs"
  }
}
```

- [ ] **Step 2: 검사를 쓴다**

Task 6의 블록 **끝**에 이어 붙입니다.

```bash
head_ "state 어휘"
ct="$mt/canon"; mkdir -p "$ct"
jq -nc '{hook_event_name:"SessionStart",session_id:"canon",transcript_path:"-"}' \
  | MOA_WORKFLOW_DIR="$ct" MOA_WORKFLOW_KEY=canon MOA_LAUNCHER_DIR="$mt/bin" \
    "$S/transition.sh" hook-start claude >/dev/null 2>&1
for s in implement made-up-state; do
  MOA_WORKFLOW_DIR="$ct" MOA_WORKFLOW_KEY=canon \
    "$S/transition.sh" start --state "$s" --scope C-1 >/dev/null 2>&1
done
MOA_WORKFLOW_DIR="$ct" MOA_WORKFLOW_KEY=canon \
  "$S/transition.sh" start --state testing --scope C-1 >/dev/null 2>&1
jq -e 'select(.table == "interval") | .row
  | select(.state == "implement")
  | .state_canonical == "implementing"' "$ct/spool.jsonl" >/dev/null 2>&1 \
  && ok "alias 를 canonical 로 바꾸고 원본 state 를 보존한다" \
  || bad "alias 가 canonical 로 매핑되지 않습니다"
jq -e 'select(.table == "interval") | .row
  | select(.state == "made-up-state") | .state_canonical == null' \
  "$ct/spool.jsonl" >/dev/null 2>&1 \
  && ok "사전에 없는 이름은 state_canonical 이 null 이다" \
  || bad "미등록 이름 처리가 잘못됐습니다"
MOA_WORKFLOW_DIR="$ct" MOA_WORKFLOW_KEY=canon \
  "$S/transition.sh" start --state another-unknown --scope C-1 >/dev/null 2>&1
[ $? = 0 ] \
  && ok "사전에 없어도 상태 전환을 막지 않는다" \
  || bad "미등록 이름이 상태 전환을 막습니다"
MOA_WORKFLOW_DIR="$ct" MOA_WORKFLOW_KEY=canon \
  "$S/transition.sh" start --state yet-another --scope C-1 2>&1 >/dev/null \
  | grep -q . \
  && ok "사전에 없으면 stderr 로 알린다" || bad "미등록 이름에 안내가 없습니다"
jq -e '(.canonical | length) > 0 and (.alias | type == "object")' \
  "$here/registry/states.json" >/dev/null 2>&1 \
  && ok "state 사전이 읽힌다" || bad "registry/states.json 이 깨졌습니다"
jq -e '[.alias[]] - .canonical | length == 0' "$here/registry/states.json" >/dev/null 2>&1 \
  && ok "모든 alias 가 canonical 을 가리킨다" || bad "canonical 에 없는 alias 대상이 있습니다"
```

- [ ] **Step 3: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A8 'state 어휘'`
Expected: `❌ alias 가 canonical 로 매핑되지 않습니다`

- [ ] **Step 4: `canonical_state`를 만든다**

`scripts/transition.sh`의 `valid_state()` 정의 **바로 앞**에 넣습니다.

```sh
# 사전에 있으면 canonical 이름을, 없으면 빈 문자열을 냅니다. 거부하지 않습니다.
# 하네스는 관문이 아니라 안내입니다 — 미등록 이름은 원본을 그대로 싣고 리포트에 드러납니다.
canonical_state() {
  local raw="$1" reg="$here/registry/states.json"
  [ -r "$reg" ] || return 0
  jq -r --arg s "$raw" '
    if (.canonical | index($s)) then $s
    elif (.alias | has($s)) then .alias[$s]
    else empty end' "$reg" 2>/dev/null
  return 0
}
```

- [ ] **Step 5: `start`가 canonical을 붙이고 안내한다**

`start)` 케이스의 `valid_state "$state" || die 2 …` **다음 줄**에 넣습니다.

```sh
  state_canonical="$(canonical_state "$state")"
  [ -n "$state_canonical" ] || printf '%s\n' \
    "안내: '$state' 는 registry/states.json 에 없습니다. 집계에서 빠집니다." >&2
```

같은 케이스의 `active.json` `jq -n` 호출에 `--arg stateCanonical "$state_canonical"`을 추가하고 객체에 `stateCanonical:$stateCanonical,`을 `state:$state,` 뒤에 넣습니다.

- [ ] **Step 6: `close_active`가 canonical을 싣는다**

`close_active()`의 `state="$(jq -r '.state' "$active")"` **다음 줄**에 넣습니다.
```sh
  state_canonical="$(jq -r '.stateCanonical // ""' "$active")"
```

`spool_append interval` 호출에 `--arg state_canonical "$state_canonical"`을 추가하고 객체의 `state:$state,`를 아래로 바꿉니다.
```
      state:$state,state_canonical:(if $state_canonical == "" then null else $state_canonical end),
```

- [ ] **Step 7: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.`

- [ ] **Step 8: 커밋**

```bash
git add registry/states.json scripts/transition.sh scripts/selfcheck.sh
git commit -m "feat: state 사전으로 canonical 이름을 붙입니다

229건이 42종 이름으로 흩어져 상태별 집계가 불가능했습니다. implementation
implement implementing 이 따로 세어졌습니다. 사전과 alias 로 canonical 을
붙이되 미등록 이름을 거부하지 않고 원본을 보존합니다."
```

---

### Task 8: actor·repo·branch를 정리한다

**Files:**
- Modify: `scripts/transition.sh` (`hook-start` 케이스의 `session_row`)
- Modify: `docs/setup.md` (`MOA_ACTOR` 안내)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Produces: `session.repo`·`session.branch`가 빈 문자열 대신 `null`

- [ ] **Step 1: 검사를 쓴다**

Task 7의 블록 **끝**에 이어 붙입니다.

```bash
head_ "빈 작업 위치는 NULL 이다"
nt="$mt/nullrepo"; mkdir -p "$nt"
jq -nc '{hook_event_name:"SessionStart",session_id:"nullrepo",transcript_path:"-",cwd:"/"}' \
  | ( cd / && MOA_WORKFLOW_DIR="$nt" MOA_WORKFLOW_KEY=nullrepo MOA_LAUNCHER_DIR="$mt/bin" \
      "$S/transition.sh" hook-start claude >/dev/null 2>&1 )
jq -e 'select(.table == "session") | .row
  | (.repo == null or (.repo | type == "string" and . != ""))
    and (.branch == null or (.branch | type == "string" and . != ""))' \
  "$nt/spool.jsonl" >/dev/null 2>&1 \
  && ok "repo·branch 는 값이 있거나 NULL 이다" \
  || bad "repo·branch 에 빈 문자열이 실립니다"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A3 '빈 작업 위치는 NULL'`
Expected: `❌ repo·branch 에 빈 문자열이 실립니다`

- [ ] **Step 3: 빈 문자열을 NULL로 바꾼다**

`hook-start)` 케이스의 `session_row="$(jq -nc …)"` 호출에서 객체 본문의
```
      workflow_key:$workflow_key,actor:$actor,repo:$repo,branch:$branch,
```
를 아래로 바꿉니다.
```
      workflow_key:$workflow_key,actor:$actor,
      repo:(if $repo == "" then null else $repo end),
      branch:(if $branch == "" then null else $branch end),
```

- [ ] **Step 4: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.` — 기존 `session 행이 repo·branch 로 작업 위치를 남긴다`도 유지돼야 합니다. 그 검사는 `type == "string"`을 보므로 실제 레포에서 돌 때는 값이 채워집니다.

- [ ] **Step 5: `MOA_ACTOR` 안내를 강화한다**

`docs/setup.md`에서 `MOA_ACTOR`를 설명하는 표 행 또는 문단 뒤에 아래를 추가합니다.

```markdown
`MOA_ACTOR`는 **모든 팀원이 설정하기를 권합니다.** 비어 있으면 Git email 로 떨어지는데, 같은
사람이 머신마다 다른 Git email 을 쓰면 계측에서 두 사람으로 집계됩니다. 팀에서 합의한 표시
이름 하나로 통일합니다.
```

- [ ] **Step 6: 커밋**

```bash
git add scripts/transition.sh scripts/selfcheck.sh docs/setup.md
git commit -m "fix: 빈 repo·branch 를 NULL 로 보냅니다

빈 문자열은 값이 있는 것처럼 보여 집계를 오염시킵니다. MOA_ACTOR 를
설정하지 않으면 같은 사람이 두 사람으로 세어지는 것도 문서에 적습니다."
```

---

### Task 9: 스키마를 v3로 올리고 마이그레이션과 문서를 맞춘다

**Files:**
- Modify: `db/schema.sql`
- Create: `db/migrations/002-schema-v3.sql`
- Modify: `scripts/transition.sh` (`close_active`의 `schema_version`)
- Modify: `docs/supabase-telemetry.md` (컬럼 표와 확인 쿼리)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Consumes: Task 4·5·6·7이 만든 `session_source`, `usage_source`, `active_seconds`, `state_canonical`
- Produces: `interval.schema_version = 3`

- [ ] **Step 1: 검사를 쓴다**

Task 8의 블록 **끝**에 이어 붙입니다.

```bash
head_ "스키마 v3"
for col in state_canonical usage_source active_seconds session_source; do
  grep -q "^  $col " "$here/db/schema.sql" \
    && ok "schema.sql 에 $col 이 있다" || bad "schema.sql 에 $col 이 없습니다"
  grep -q "add column if not exists $col" "$here/db/migrations/002-schema-v3.sql" \
    && ok "마이그레이션에 $col 이 있다" || bad "마이그레이션에 $col 이 없습니다"
done
grep -q 'if not exists' "$here/db/migrations/002-schema-v3.sql" \
  && ok "마이그레이션이 멱등하다" || bad "마이그레이션이 멱등하지 않습니다"
jq -e 'select(.table == "interval") | .row | .schema_version == 3' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "새 구간은 schema_version 3 이다" || bad "schema_version 이 3 이 아닙니다"
jq -e 'select(.table == "interval") | .row
  | select(.session_id == "old") | .schema_version == 2' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "이관된 옛 행은 schema_version 2 로 남는다" \
  || bad "이관 행의 schema_version 이 바뀌었습니다"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A12 '스키마 v3'`
Expected: `❌ schema.sql 에 state_canonical 이 없습니다`

- [ ] **Step 3: `db/schema.sql`의 `interval` 정의를 갱신한다**

`create table if not exists interval (` 블록에서 `state text,` **다음 줄**에 `  state_canonical  text,`를, `seconds          int,` **다음 줄**에 `  active_seconds   int,`를, `enrichment       text,` **다음 줄**에 아래 두 줄을 넣습니다.

```sql
  usage_source     text,
  session_source   text,
```

- [ ] **Step 4: 마이그레이션을 만든다**

Create `db/migrations/002-schema-v3.sql`:

```sql
-- schema_version 3. 이미 db/schema.sql 을 적용한 프로젝트에서 실행합니다.
-- 모든 문장은 멱등합니다. 여러 번 실행해도 안전합니다.

alter table interval add column if not exists state_canonical text;
alter table interval add column if not exists active_seconds  int;
alter table interval add column if not exists usage_source    text;
alter table interval add column if not exists session_source  text;

-- 기존 229건은 백필하지 않습니다. schema_version >= 3 부터 평가에 씁니다.
```

- [ ] **Step 5: `schema_version`을 3으로 올린다**

`scripts/transition.sh`의 `close_active()`에서 `--argjson schema_version 2`를 `--argjson schema_version 3`으로 바꿉니다. `migrate_measurements_once()`의 `--argjson schema_version 2`는 **그대로 둡니다** — 이관된 행은 실제로 v2입니다.

- [ ] **Step 6: 운영 문서를 갱신한다**

`docs/supabase-telemetry.md`의 `## 1. 스키마와 RLS를 적용합니다` 절 표 아래에 넣습니다.

```markdown
이미 이전 버전을 적용한 프로젝트는 [`db/migrations/002-schema-v3.sql`](../db/migrations/002-schema-v3.sql)을
SQL Editor에서 실행합니다. 모든 문장이 멱등해 여러 번 실행해도 안전합니다.
```

같은 문서 `## 5. 연결과 적재를 확인합니다`의 두 번째 SQL 쿼리를 교체합니다.

```sql
select state, state_canonical, scope, seconds, active_seconds,
       input, output, cached, usage_source, session_source, outcome, started_at
from interval
where schema_version >= 3 and outcome is distinct from 'stale'
order by started_at desc
limit 50;
```

그리고 같은 절 끝에 상태별 집계 예시를 추가합니다.

```sql
-- 상태별 시간과 토큰. 못 잰 구간과 방치된 구간을 제외합니다.
select state_canonical,
       count(*)                as intervals,
       sum(active_seconds)     as active_seconds,
       sum(input + output)     as tokens,
       sum(cached)             as cached
from interval
where schema_version >= 3
  and state_canonical is not null
  and usage_source in ('ok', 'codex-total')
  and outcome is distinct from 'stale'
group by state_canonical
order by tokens desc nulls last;
```

- [ ] **Step 7: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh`
Expected: `전부 통과했습니다.`

- [ ] **Step 8: 실제 계측이 끝까지 도는지 확인한다**

```bash
$HOME/.heymoa/bin/moa-transition start --state verifying --scope HARNESS-SMOKE
$HOME/.heymoa/bin/moa-transition start --state testing --scope HARNESS-SMOKE
$HOME/.heymoa/bin/moa-transition flush
```
Expected: `spool: 0`, `rejected: 0`, 그리고 `최근 전송`에 `HTTP 20x` 줄. Supabase에 v3 컬럼을 적용하기 전이면 `HTTP 400`과 `rejected: N`이 나옵니다 — 그때는 Step 4의 마이그레이션을 먼저 실행합니다.

- [ ] **Step 9: 커밋**

```bash
git add db/schema.sql db/migrations/002-schema-v3.sql scripts/transition.sh \
  docs/supabase-telemetry.md scripts/selfcheck.sh
git commit -m "feat: 스키마를 v3 로 올리고 상태별 집계 쿼리를 문서에 넣습니다

state_canonical active_seconds usage_source session_source 를 더하고
기존 프로젝트용 멱등 마이그레이션을 분리합니다. 기존 229건은 백필하지 않고
schema_version >= 3 부터 평가합니다."
```

---

## 완료 확인

전부 끝나면 아래가 성립해야 합니다.

- `bash scripts/selfcheck.sh` → `전부 통과했습니다.`
- `moa-transition flush` → `spool: 0`, `rejected: 0`, `push.log`에 `HTTP 201`
- Supabase에서 `select state_canonical, count(*) from interval where schema_version >= 3 group by 1` 이 중복 없는 이름 목록을 낸다
- Codex 세션에서 상태를 두 번 전환한 뒤 `select * from session where runtime = 'codex'` 이 행을 낸다
