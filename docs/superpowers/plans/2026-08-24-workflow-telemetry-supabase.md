# workflow 계측 Supabase 적재 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 세 사람의 Claude·Codex 세션이 만드는 workflow 상태 구간을 팀 공통 Supabase 한 곳에 모읍니다.

**Architecture:** 로컬이 정본입니다. `moa-transition`이 상태 구간을 닫을 때 JSON 한 줄을 `spool.jsonl`에 적고, hook 바깥(`moa-transition start`, `SessionStart`)에서 PostgREST upsert로 밀어 올린 뒤 성공한 줄만 지웁니다. transcript에서 뽑는 값은 전부 부가이며 실패해도 구간은 남습니다.

**Tech Stack:** bash 4+, `jq`, `openssl`, `curl`, Supabase(PostgREST). `supabase` CLI는 쓰지 않습니다.

**Spec:** `docs/superpowers/specs/2026-08-24-workflow-telemetry-supabase-design.md`

## 시작 전 확인

`scripts/transition.sh`와 `scripts/selfcheck.sh`에 **커밋되지 않은 변경이 이미 있습니다**(각 +54, +36줄). 이 계획은 그 워킹트리 상태를 기준으로 씁니다. 작업 전에 `git status --short scripts/`로 확인하고, 다른 세션이 같은 파일을 고치는 중이면 그 세션이 커밋한 뒤에 시작합니다.

## Global Constraints

- 의존성은 `bash`, `jq`, `openssl`, `curl`만 씁니다. 새 런타임을 추가하지 않습니다.
- **hook 안에서 네트워크를 쓰지 않습니다.** Codex `SessionEnd`는 기본 1초·최대 3초이고 초과 설정은 3초로 잘립니다. 전송은 `moa-transition start`와 `SessionStart`에서만 합니다.
- 전송 실패는 모두 `return 0`입니다. `transition.sh`는 어떤 경우에도 세션을 막지 않습니다.
- 기본키는 `interval_id`, `session_id`, `agent_id`이고 upsert 헤더는 `Prefer: resolution=merge-duplicates`입니다.
- 한 배치의 같은 기본키는 전송 전에 한 행으로 합치고, session 종료 행은 시작 메타데이터를 함께 보냅니다.
- upsert 충돌 갱신을 위해 네 테이블의 anon `SELECT`·`UPDATE` 정책을 둡니다.
- 전송 타임아웃은 `--connect-timeout 1 --max-time 2`입니다.
- 로컬 경로는 `portable_path()`로 `$HOME`을 치환해 저장합니다. 기존 동작을 유지합니다.
- 검증은 `bash scripts/selfcheck.sh`입니다. 종료 코드 0이 통과, 1이 실패입니다.
- 커밋 메시지는 한국어 한 줄이며 `feat:`·`fix:`·`docs:` 접두사를 씁니다.

## File Structure

| 파일 | 책임 |
| --- | --- |
| `scripts/telemetry.sh` (신규) | spool 적재, 자격증명 로드, PostgREST 전송, transcript 부가 추출. `transition.sh`가 source 합니다 |
| `scripts/transition.sh` (수정) | 상태 전이와 hook 진입점. 계측 세부는 `telemetry.sh`에 위임합니다 |
| `db/schema.sql` (신규) | Supabase 테이블 넷과 RLS 정책 |
| `hooks/claude-hooks.json` (수정) | `SubagentStart`·`SubagentStop` 등록 |
| `hooks/codex-hooks.json` (수정) | `SubagentStart`·`SubagentStop` 등록 |
| `scripts/selfcheck.sh` (수정) | 각 Task의 검사 |
| `skills/*/SKILL.md` (수정 11개) | frontmatter `state:` 선언 |

`transition.sh`가 이미 11.6K입니다. 새 코드를 그 안에 더 넣지 않고 `telemetry.sh`로 가릅니다. 이 레포는 관심사마다 스크립트를 나누는 구조입니다(`docs-read.sh`, `docs-commit.sh`, `repo-context.sh`).

`telemetry.sh`는 `register_launcher()`의 심볼릭 링크 목록에 넣지 않습니다. 사용자 진입점이 아니라 내부 모듈입니다.

---

### Task 1: 에이전트별 저장 키

같은 디렉터리에서 도는 두 에이전트가 같은 `active.json`을 덮어쓰는 버그를 없앱니다. 이 Task 하나만으로도 값이 있습니다.

**Files:**
- Modify: `scripts/transition.sh:16-21` (`run_key()`)
- Test: `scripts/selfcheck.sh` (`head_ "계측"` 절 앞에 추가)

**Interfaces:**
- Consumes: 없음
- Produces: `run_key()` — env 우선순위 `MOA_WORKFLOW_KEY` → `CLAUDE_CODE_SESSION_ID` → `CODEX_SESSION_ID` → cwd. 이후 Task는 이 키가 만든 `$dir`를 그대로 씁니다

**터미널 환경 변수를 쓰지 않습니다.** `d64a963` 이 `TMUX_PANE`·`WEZTERM_PANE` 결합을 의도적으로 제거했고 `scripts/selfcheck.sh` 의 `workflow 경로는 터미널 환경과 무관` 검사가 그것을 잠그고 있습니다. 그 검사는 그대로 통과해야 합니다.

- [ ] **Step 1: 실패하는 검사를 쓴다**

`scripts/selfcheck.sh`에서 `head_ "계측"` 줄 바로 앞에 넣습니다. `$mt`는 그 절에서 만들지만 이 검사가 먼저 오므로 여기서 만듭니다.

```bash
head_ "에이전트별 저장 키"
kt="$(mktemp -d)"
# 이 검사는 hermetic 해야 합니다. selfcheck 는 보통 살아 있는 Claude 세션 안에서
# 돌고, 그 셸에는 CLAUDE_CODE_SESSION_ID 가 이미 있습니다. 그것을 지우지 않으면
# 우선순위에서 앞서므로 Codex 계층 검사가 항상 같은 키를 받아 거짓 실패합니다.
key_of() {
  env -u MOA_WORKFLOW_KEY -u CLAUDE_CODE_SESSION_ID -u CODEX_SESSION_ID \
    "$@" MOA_WORKFLOW_DIR="$kt/workflow" "$S/transition.sh" status | head -1
}
a="$(key_of CLAUDE_CODE_SESSION_ID=sess-aaa)"
b="$(key_of CLAUDE_CODE_SESSION_ID=sess-bbb)"
[ "$a" != "$b" ] \
  && ok "같은 cwd 라도 Claude 세션이 다르면 저장 키가 갈린다" \
  || bad "같은 cwd 의 두 Claude 세션이 같은 저장 키를 씁니다"
c="$(key_of CODEX_SESSION_ID=sess-ccc)"
d="$(key_of CODEX_SESSION_ID=sess-ddd)"
[ "$c" != "$d" ] \
  && ok "같은 cwd 라도 Codex 세션이 다르면 저장 키가 갈린다" \
  || bad "같은 cwd 의 두 Codex 세션이 같은 저장 키를 씁니다"
e="$(key_of MOA_WORKFLOW_KEY=injected CLAUDE_CODE_SESSION_ID=sess-aaa)"
case "$e" in
  *injected*) ok "MOA_WORKFLOW_KEY 가 세션 env 보다 우선한다" ;;
  *) bad "MOA_WORKFLOW_KEY 주입이 무시됩니다" ;;
esac
rm -rf "$kt"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A4 "에이전트별 저장 키"`
Expected: `❌ 같은 cwd 의 두 Claude 세션이 같은 저장 키를 씁니다` 가 나오고 `bash scripts/selfcheck.sh; echo $?` 가 `1`

- [ ] **Step 3: `run_key()` 를 고친다**

`scripts/transition.sh`의 기존 `run_key()` 전체를 다음으로 바꿉니다.

```bash
run_key() {
  local raw
  raw="${MOA_WORKFLOW_KEY:-}"
  [ -n "$raw" ] || raw="${CLAUDE_CODE_SESSION_ID:-}"
  [ -n "$raw" ] || raw="${CODEX_SESSION_ID:-}"
  [ -n "$raw" ] || raw="cwd-$(printf '%s' "${PWD:-unknown}" | cksum | awk '{print $1}')"
  printf '%s' "$raw" | tr -c 'A-Za-z0-9._-' '_'
}
```

- [ ] **Step 4: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A4 "에이전트별 저장 키"`
Expected: `✅` 세 줄

Run: `bash scripts/selfcheck.sh >/dev/null 2>&1; echo $?`
Expected: `0`

**두 명령 모두 env 를 손대지 않은 평범한 셸에서 돌려야 합니다.** 살아 있는 Claude 세션 안에서 그대로 돌려 0 이 나와야 통과입니다. `env -u ...` 를 앞에 붙여야만 통과한다면 검사가 hermetic 하지 않은 것입니다.

- [ ] **Step 5: 커밋**

```bash
git add scripts/transition.sh scripts/selfcheck.sh
git commit -m "fix: 에이전트마다 workflow 저장 키를 가릅니다"
```

---

### Task 2: spool 도입과 완전한 행 만들기

`measurements.tsv` 대신 `spool.jsonl`에 JSON 한 줄씩 적습니다. TSV 헤더 변환 사다리를 없애고, `db/schema.sql`의 모든 열을 채운 행을 만듭니다. **Task 3이 전송에 성공하면 그 행은 spool 에서 지워지므로, 여기서 빠진 필드는 영영 비어 있게 됩니다.**

**Files:**
- Create: `scripts/telemetry.sh`
- Modify: `scripts/transition.sh` (`close_active()` 끝부분, `metrics` 서브커맨드, 파일 상단 source)
- Test: `scripts/selfcheck.sh` (`head_ "계측"` 절)

**Interfaces:**
- Consumes: Task 1의 `run_key()`가 만든 `$dir`
- Produces:
  - `spool_file` — `$store/spool.jsonl` 경로를 담은 전역 변수
  - `spool_append <table> <json-object>` — `{"table":"<table>","row":{...}}` 한 줄을 append. 항상 0을 반환
  - `spool_rows <table>` — 해당 table 의 `row` 객체만 JSON 배열로 출력
  - `close_active <outcome>` — 인자로 받은 outcome 을 행에 싣는다. `transitioned` · `session-ended` · `legacy`

- [ ] **Step 1: 실패하는 검사를 쓴다**

`scripts/selfcheck.sh`의 `head_ "계측"` 절 끝, `rm -rf "$mt"` 앞에 넣습니다.

```bash
head_ "spool 적재"
sp="$mt/workflow/spool.jsonl"
[ -s "$sp" ] \
  && ok "구간을 닫으면 spool 에 적힌다" \
  || bad "spool 파일이 비었습니다: $sp"
jq -e 'select(.table == "interval") | .row.interval_id | type == "string"' "$sp" >/dev/null 2>&1 \
  && ok "spool 행이 interval_id 를 갖는다" \
  || bad "spool 행에 interval_id 가 없습니다"
jq -e 'select(.table == "session") | .row.session_id | type == "string"' "$sp" >/dev/null 2>&1 \
  && ok "spool 에 session 행이 있다" \
  || bad "spool 에 session 행이 없습니다"
[ "$(wc -l <"$sp")" = "$(jq -s 'length' "$sp")" ] \
  && ok "spool 이 한 줄에 한 객체다" \
  || bad "spool 이 JSONL 형식이 아닙니다"
jq -e 'select(.table == "session") | (.row.actor | type == "string") and (.row.harness_rev | type == "string")' \
  "$sp" >/dev/null 2>&1 \
  && ok "session 행에 actor 와 harness_rev 가 있다" \
  || bad "session 행이 비었습니다"
jq -e 'select(.table == "session") | .row.ended_at | type == "string"' "$sp" >/dev/null 2>&1 \
  && ok "hook-end 가 session 을 닫는다" \
  || bad "session 이 닫히지 않았습니다"
jq -e 'select(.table == "interval") | .row.outcome | . == "transitioned" or . == "session-ended"' \
  "$sp" >/dev/null 2>&1 \
  && ok "구간에 outcome 이 실린다" || bad "outcome 이 없습니다"
jq -e 'select(.table == "interval") | .row.seq | type == "number"' "$sp" >/dev/null 2>&1 \
  && ok "구간에 seq 가 실린다" || bad "seq 가 없습니다"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A4 "spool 적재"`
Expected: `❌ spool 파일이 비었습니다`

- [ ] **Step 3: `scripts/telemetry.sh` 를 만든다**

```bash
#!/usr/bin/env bash
# workflow 계측의 적재와 전송만 맡습니다. transition.sh 가 source 합니다.
# 이 파일의 함수는 어떤 경우에도 0 이 아닌 값으로 끝나지 않습니다.

spool_file="$store/spool.jsonl"
sent_file="$store/sent.jsonl"

# 경로 헬퍼는 계측 저장 경로 전용이라 이 모듈에 둡니다. transition.sh 가 source 하므로
# 기존 호출부는 그대로 동작합니다. transition.sh 에 있던 두 정의는 지웁니다.
portable_path() {
  case "$1" in
    "$HOME") printf '%s' '$HOME' ;;
    "$HOME"/*) printf '%s/%s' '$HOME' "${1#"$HOME"/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

resolve_path() {
  case "$1" in
    '$HOME') printf '%s' "$HOME" ;;
    '$HOME/'*) printf '%s/%s' "$HOME" "${1#\$HOME/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

spool_append() {
  local table="$1" row="$2" tmp
  mkdir -p "$store" 2>/dev/null || return 0
  tmp="$(jq -nc --arg t "$table" --argjson r "$row" '{table:$t,row:$r}' 2>/dev/null)" || return 0
  printf '%s\n' "$tmp" >>"$spool_file" 2>/dev/null || return 0
  return 0
}

spool_rows() {
  local table="$1"
  [ -r "$spool_file" ] || { printf '[]'; return 0; }
  jq -sc --arg t "$table" '
    def primary_key:
      if $t == "session" then .session_id
      elif $t == "interval" then .interval_id
      elif $t == "interval_skill" then (.interval_id + "\u0000" + .skill)
      elif $t == "interval_subagent" then .agent_id
      else null
      end;
    reduce (.[] | select(.table == $t) | .row) as $row
      ({order:[], rows:{}};
        ($row | primary_key) as $key
        | if $key == null then .
          else
            if (.rows | has($key)) then . else .order += [$key] end
            | .rows[$key] = ((.rows[$key] // {}) * $row)
          end)
    | [.order[] as $key | .rows[$key]]
  ' "$spool_file" 2>/dev/null \
    || printf '[]'
  return 0
}

# 보낸 행은 지우지 않고 sent.jsonl 로 옮깁니다. 지우면 전송에 성공한 순간
# metrics 가 빈 결과를 냅니다.
spool_drop() {
  local table="$1" tmp
  [ -r "$spool_file" ] || return 0
  jq -c --arg t "$table" 'select(.table == $t)' "$spool_file" >>"$sent_file" 2>/dev/null
  tmp="$(mktemp "$store/.spool.XXXXXX")" || return 0
  jq -c --arg t "$table" 'select(.table != $t)' "$spool_file" >"$tmp" 2>/dev/null \
    || { rm -f "$tmp"; return 0; }
  mv "$tmp" "$spool_file" 2>/dev/null || rm -f "$tmp"
  return 0
}
```

- [ ] **Step 4: `transition.sh` 가 `telemetry.sh` 를 쓰게 한다**

`scripts/transition.sh`에서 `measurements=` 를 정의하는 줄 바로 아래에 넣습니다.

```bash
# shellcheck source=./telemetry.sh
. "$here/scripts/telemetry.sh"
```

그리고 `transition.sh` 에 있던 `portable_path()` 와 `resolve_path()` 정의 **둘을 지웁니다.** `telemetry.sh` 로 옮겼고 source 가 먼저 일어나므로 호출부는 그대로 동작합니다. 지우지 않으면 같은 이름이 두 번 정의됩니다.

`close_active()` 안에서 `measurements` 에 `printf` 로 append 하던 블록(`ensure_measurements` 호출과 그 다음 `printf ... >>"$measurements"`)을 다음으로 바꿉니다.

```bash
  spool_append interval "$(jq -nc \
    --arg interval_id "$interval_id" --arg session_id "$session_id" \
    --arg state "$state" --arg scope "$scope" \
    --arg started_at "$started" --arg ended_at "$ended" \
    --argjson seconds "$seconds" --argjson schema_version 2 \
    --argjson input "$input" --argjson output "$output" \
    --argjson cached "$cached" --argjson cache_write "$cache_write" \
    '{interval_id:$interval_id,session_id:$session_id,schema_version:$schema_version,
      state:$state,scope:$scope,started_at:$started_at,ended_at:$ended_at,
      seconds:$seconds,input:$input,output:$output,cached:$cached,cache_write:$cache_write}')"
```

`hook-start` 에서 `session` 파일을 쓴 직후에 넣습니다.

```bash
  spool_append session "$(jq -nc \
    --arg session_id "$session_id" --arg runtime "$runtime" \
    --arg started_at "$(now)" --arg workflow_key "$(run_key)" \
    --arg actor "$(git config user.email 2>/dev/null || printf 'unknown')" \
    '{session_id:$session_id,runtime:$runtime,started_at:$started_at,
      workflow_key:$workflow_key,actor:$actor}')"
```

`metrics` 서브커맨드를 다음으로 바꿉니다.

```bash
metrics)
  [ -r "$spool_file" ] || [ -r "$sent_file" ] \
    || die 5 "저장된 상태 계측이 없습니다: $spool_file"
  cat "$sent_file" "$spool_file" 2>/dev/null \
    | jq -r 'select(.table == "interval") | .row
        | [.state, .scope, .seconds, .input, .output, .started_at] | @tsv' \
    | sort -k6 | column -t -s$'\t'
  ;;
```

- [ ] **Step 5: `session` 행을 완전하게 만든다**

Step 4에서 넣은 `spool_append session` 호출을 다음으로 바꿉니다. `repo_context()` 는 `repo-context.sh` 를 한 번만 부르고 결과를 캐시합니다.

```bash
repo_ctx_cached=""
repo_ctx() {
  [ -n "$repo_ctx_cached" ] || repo_ctx_cached="$("$here/scripts/repo-context.sh" 2>/dev/null || printf '')"
  printf '%s' "$repo_ctx_cached" | awk -F= -v k="$1" '$1==k {print $2; exit}'
}

actor_of() {
  [ -n "${MOA_ACTOR:-}" ] && { printf '%s' "$MOA_ACTOR"; return 0; }
  git config user.email 2>/dev/null || printf 'unknown'
}

spool_append session "$(jq -nc \
  --arg session_id "$session_id" --arg runtime "$runtime" \
  --arg started_at "$(now)" --arg workflow_key "$(run_key)" \
  --arg actor "$(actor_of)" \
  --arg repo "$(repo_ctx MOA_REPO)" --arg branch "$(repo_ctx MOA_BRANCH)" \
  --arg harness_rev "$(git -C "$here" rev-parse --short HEAD 2>/dev/null || printf '-')" \
  --arg runtime_version "$(printf '%s' "$payload" | jq -r '.version // "-"' 2>/dev/null)" \
  '{session_id:$session_id,runtime:$runtime,started_at:$started_at,
    workflow_key:$workflow_key,actor:$actor,repo:$repo,branch:$branch,
    harness_rev:$harness_rev,runtime_version:$runtime_version}')"
```

`load_credentials` 는 Task 3에서 들어오며 `MOA_ACTOR` 를 설정합니다. **`hook-start` 는 `session` 행을 만들기 전에 `load_credentials` 를 먼저 불러야 합니다.** Task 3의 `push_spool` 이 그것을 부르지만 그 시점은 이 행을 만든 뒤라, 순서를 잡지 않으면 자격증명 파일의 `MOA_ACTOR` 가 늘 무시되고 `git config user.email` 로만 떨어집니다. Task 3에서 `load_credentials` 가 생기면 `hook-start` 첫머리에 한 줄을 넣습니다. Task 2 시점에는 그 함수가 없으므로 `command -v load_credentials >/dev/null 2>&1 && load_credentials` 로 방어합니다.

- [ ] **Step 6: `hook-end` 가 `session` 행을 닫는다**

`hook-end` 서브커맨드의 `close_active` 호출 뒤에 넣습니다. 같은 `session_id` 로 upsert 되므로 `ended_at` 만 담은 행이면 됩니다.

```bash
  spool_append session "$(jq -nc \
    --arg session_id "$(jq -r '.sessionId // "-"' "$session" 2>/dev/null)" \
    --arg ended_at "$(now)" '{session_id:$session_id,ended_at:$ended_at}')"
```

`session.ended_at` 이 `null` 로 남은 행은 `SessionEnd` hook 이 돌지 않았다는 증거입니다.

- [ ] **Step 7: `seq` 와 `outcome` 을 싣는다**

`close_active()` 의 시그니처를 바꿉니다. 첫 줄에 넣습니다.

```bash
close_active() {
  local outcome="${1:-session-ended}"
```

호출 지점 셋을 각각 고칩니다.

| 위치 | 바꿀 것 |
| --- | --- |
| `start` 서브커맨드 안 | `close_active transitioned` |
| `hook-start` 안 | `close_active session-ended` |
| `hook-end` 안 | `close_active session-ended` |
| 옛 스키마 분기 | 그 자리에서 `closedReason` 을 `legacy` 로 두고 spool 에 적지 않습니다. 지금 동작 그대로입니다 |

`seq` 는 `$session` 파일에 셉니다. `start` 서브커맨드에서 `interval_id` 를 만든 직후에 넣습니다.

```bash
  seq_no=0
  if [ -r "$session" ]; then
    seq_no="$(jq -r '.seq // 0' "$session")"
    seq_no=$(( seq_no + 1 ))
    jq --argjson n "$seq_no" '.seq = $n' "$session" | atomic_json "$session"
  fi
```

그리고 `active.json` 을 쓰는 `jq -n` 에 `--argjson seq "$seq_no"` 와 `seq:$seq,` 를 더합니다. `close_active()` 는 `seq="$(jq -r '.seq // 0' "$active")"` 로 읽어 spool 행에 `--argjson seq "$seq"` 로 싣습니다.

- [ ] **Step 8: 기존 `measurements.tsv` 를 1회 이관한다**

`ensure_measurements()` 를 지우고 그 자리에 넣습니다. `hook-start` 에서 한 번 부릅니다.

```bash
migrate_measurements_once() {
  local tsv="$store/measurements.tsv"
  [ -r "$tsv" ] || return 0
  awk -F'\t' 'NR > 1 && NF >= 12 {print}' "$tsv" 2>/dev/null | while IFS=$'\t' read -r \
      iid rt sid st sc sa ea sec inp outp cch cw _rest; do
    [ -n "$iid" ] && [ "$iid" != "-" ] || iid="$(openssl rand -hex 16)"
    spool_append interval "$(jq -nc \
      --arg interval_id "$iid" --arg session_id "$sid" --arg state "$st" --arg scope "$sc" \
      --arg started_at "$sa" --arg ended_at "$ea" \
      --argjson seconds "${sec:-0}" --argjson schema_version 2 \
      --argjson input "${inp:-0}" --argjson output "${outp:-0}" \
      --argjson cached "${cch:-0}" --argjson cache_write "${cw:-0}" \
      '{interval_id:$interval_id,session_id:$session_id,schema_version:$schema_version,
        state:$state,scope:$scope,started_at:$started_at,ended_at:$ended_at,
        seconds:$seconds,input:$input,output:$output,cached:$cached,cache_write:$cache_write}')"
  done
  mv "$tsv" "$tsv.migrated" 2>/dev/null || true
  return 0
}
```

- [ ] **Step 9: `measurements.tsv` 에 걸린 기존 단언 여덟을 옮긴다**

`scripts/selfcheck.sh` 의 기존 검사 여덟이 `$mt/workflow/measurements.tsv` 를 `awk -F'\t'` 로 읽습니다. 이 Task 가 그 파일을 없애므로 **여덟 개가 전부 깨집니다.** 지우지 말고 같은 행위를 `spool.jsonl` 에 대해 단언하도록 옮깁니다. 이 검사들은 실제로 났던 오류를 재현하는 것이라 검증력을 잃으면 안 됩니다.

TSV 열 번호 대응: `1 interval_id · 2 runtime · 3 session · 4 state · 5 scope · 6 started_at · 7 ended_at · 8 seconds · 9 input · 10 output · 11 cached · 12 cache_write · 13 cwd`.

| 기존 `ok` 문구 | 옮긴 뒤 무엇을 단언하나 |
| --- | --- |
| 다음 상태 전환이 이전 Claude 구간을 저장 | spool 의 `interval` 행에 `session_id=="claude"`, `state=="writing-a-prd"`, `scope=="PRO-TEST"`, `input==15`, `output==3`, `cached==3`, `cache_write==4`, `interval_id` 가 32자리 hex |
| Claude 세션 종료가 마지막 구간을 저장 | 같은 형태로 `state=="writing-project-docs"`, `input==2`, `output==1`, `cached==0`, `cache_write==0` |
| 기존 계측을 보존하고 interval ID·worktree 경로 열을 추가 | `migrate_measurements_once` 가 옛 TSV 행(`session=="old"`)을 spool 로 옮기고 원본을 `measurements.tsv.migrated` 로 남긴다 |
| 현재 12열 계측을 interval ID 형식으로 변환 | 12열 TSV(`session=="current"`)도 같은 경로로 이관된다 |
| 상태 전이마다 다른 interval ID 생성 | `session_id=="claude"` 인 `interval` 행이 둘이고 `interval_id` 가 서로 다르다 |
| Codex 상태 계측 한 행 저장 | `session_id=="codex"`, `state=="implementation"`, `scope=="APP-TEST"`, `input==15`, `output==5`, `cached==5`, `cache_write==1` |
| 저장된 상태 계측 조회 | `transition.sh metrics` 출력에 `implementation` 이 있다 (변경 없음 — `metrics` 가 spool 과 sent 를 읽도록 이미 고쳤다) |
| 옛 상태 파일이 계측을 오염시키지 않음 | spool 에 `session_id=="legacy"` 인 `interval` 행이 **없다** |

예시 — 첫 항목의 옮긴 형태입니다. 나머지도 같은 모양으로 씁니다.

```bash
jq -e '
  select(.table == "interval") | .row
  | select(.session_id == "claude" and .state == "writing-a-prd" and .scope == "PRO-TEST")
  | select(.input == 15 and .output == 3 and .cached == 3 and .cache_write == 4)
  | select(.interval_id | test("^[0-9a-f]{32}$"))'   "$mt/workflow/spool.jsonl" >/dev/null 2>&1   && ok "다음 상태 전환이 이전 Claude 구간을 저장" || bad "Claude 상태 전환이 어긋납니다"
```

**`cwd` 를 검사하던 두 곳은 `cwd` 로 단언하지 않습니다.** 이 계획의 `interval` 행에는 `cwd` 열이 없습니다 — 스펙이 사람마다 클론 경로가 달라 집계 키가 못 된다는 이유로 `repo`·`branch` 로 대체했습니다. 대신 `session` 행에 `repo` 와 `branch` 가 실렸는지를 단언하는 검사 하나를 새로 둡니다. 경로 이식성은 기존의 별도 검사 `세션에는 사용자 홈 기준 경로만 저장` 이 계속 지킵니다.

```bash
jq -e 'select(.table == "session") | .row
  | (.repo | type == "string") and (.branch | type == "string")' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "session 행이 repo·branch 로 작업 위치를 남긴다" \
  || bad "session 행에 repo·branch 가 없습니다"
```

- [ ] **Step 10: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A8 "spool 적재"`
Expected: 그 절의 검사가 모두 `✅`. 정확한 줄 수는 단언하지 않습니다 — `jq -e` 의 마지막 값 의미 때문에 검사를 이벤트 시점별로 나눠야 할 수 있고, 그러면 한 덩어리로 붙어 나오지 않습니다.

Run: `bash scripts/selfcheck.sh >/dev/null 2>&1; echo $?`
Expected: `0`

기존 계측 이관은 **실제 store 의 사본**에서 확인합니다. `migrate_measurements_once` 는 `hook-start` 에서만 돌고 `metrics` 는 그것을 유발하지 않습니다. 그리고 실제 store 에 대고 돌리면 사용자의 `measurements.tsv` 가 `.migrated` 로 바뀌므로, 아직 Task 3 의 전송이 없는 시점에 그렇게 하면 안 됩니다.

```bash
cp -r "$HOME/.heymoa/workflow" /tmp/moa-migrate-check
jq -nc '{hook_event_name:"SessionStart",session_id:"check",transcript_path:"-"}' \
  | MOA_WORKFLOW_DIR=/tmp/moa-migrate-check MOA_WORKFLOW_KEY=check \
    bash scripts/transition.sh hook-start claude >/dev/null
MOA_WORKFLOW_DIR=/tmp/moa-migrate-check MOA_WORKFLOW_KEY=check \
  bash scripts/transition.sh metrics | head -3
ls /tmp/moa-migrate-check/measurements.tsv.migrated
rm -rf /tmp/moa-migrate-check
```

Expected: 상태 이름과 scope 가 있는 행이 나오고 `measurements.tsv.migrated` 가 사본 안에 생겨 있습니다. 사용자의 실제 `$HOME/.heymoa/workflow/measurements.tsv` 는 그대로입니다.

- [ ] **Step 11: 커밋**

```bash
git add scripts/telemetry.sh scripts/transition.sh scripts/selfcheck.sh
git commit -m "feat: 계측을 spool JSONL 로 적재하고 telemetry.sh 로 가릅니다"
```

---

### Task 3: Supabase 스키마와 전송

**Files:**
- Create: `db/schema.sql`
- Modify: `scripts/telemetry.sh` (자격증명 로드와 전송)
- Modify: `scripts/transition.sh` (`start` 와 `hook-start` 에서 전송, `flush` 서브커맨드)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Consumes: Task 2의 `spool_rows`, `spool_drop`
- Produces:
  - `load_credentials` — `$MOA_SUPABASE_ENDPOINT` 또는 `$HOME/.heymoa/credentials` 를 읽어 `MOA_SUPABASE_URL`·`MOA_SUPABASE_KEY` 를 설정. 없으면 조용히 0
  - `push_spool` — 네 table 을 순서대로 upsert 하고 성공한 table 만 spool 에서 제거. 항상 0

- [ ] **Step 1: `db/schema.sql` 을 쓴다**

`docs/superpowers/specs/2026-08-24-workflow-telemetry-supabase-design.md` 의 `## 스키마` 절과 열 이름이 정확히 같아야 합니다.

```sql
create table if not exists session (
  session_id       text primary key,
  workflow_key     text,
  actor            text,
  repo             text,
  branch           text,
  runtime          text,
  runtime_version  text,
  harness_rev      text,
  started_at       timestamptz,
  ended_at         timestamptz,
  ingested_at      timestamptz default now()
);

create table if not exists interval (
  interval_id      text primary key,
  session_id       text,
  schema_version   int,
  seq              int,
  state            text,
  scope            text,
  started_at       timestamptz,
  ended_at         timestamptz,
  seconds          int,
  outcome          text,
  model            text,
  effort           text,
  input            bigint,
  output           bigint,
  cached           bigint,
  cache_write      bigint,
  denials          int default 0,
  hook_errors      int default 0,
  enrichment       text,
  ingested_at      timestamptz default now()
);

create table if not exists interval_skill (
  interval_id      text,
  skill            text,
  plugin           text,
  turns            int,
  primary key (interval_id, skill)
);

create table if not exists interval_subagent (
  agent_id         text primary key,
  interval_id      text,
  turn_id          text,
  agent_type       text,
  started_at       timestamptz,
  ended_at         timestamptz,
  seconds          int,
  input            bigint,
  output           bigint,
  cached           bigint,
  cache_write      bigint,
  ingested_at      timestamptz default now()
);

alter table session enable row level security;
alter table interval enable row level security;
alter table interval_skill enable row level security;
alter table interval_subagent enable row level security;

create policy anon_insert_session on session for insert to anon with check (true);
create policy anon_insert_interval on interval for insert to anon with check (true);
create policy anon_insert_interval_skill on interval_skill for insert to anon with check (true);
create policy anon_insert_interval_subagent on interval_subagent for insert to anon with check (true);

create policy anon_select_session on session for select to anon using (true);
create policy anon_select_interval on interval for select to anon using (true);
create policy anon_select_interval_skill on interval_skill for select to anon using (true);
create policy anon_select_interval_subagent on interval_subagent for select to anon using (true);

create policy anon_update_session on session for update to anon using (true) with check (true);
create policy anon_update_interval on interval for update to anon using (true) with check (true);
create policy anon_update_interval_skill on interval_skill for update to anon using (true) with check (true);
create policy anon_update_interval_subagent on interval_subagent for update to anon using (true) with check (true);
```

외래키를 걸지 않습니다. spool 이 table 단위로 나뉘어 올라가므로 `interval` 보다 `interval_skill` 이 먼저 도착할 수 있습니다.

- [ ] **Step 2: 실패하는 검사를 쓴다**

`scripts/selfcheck.sh` 의 `head_ "spool 적재"` 절 다음에 넣습니다.

```bash
head_ "자격증명이 없으면 전송을 건너뛴다"
before="$(wc -l <"$mt/workflow/spool.jsonl" 2>/dev/null || printf 0)"
MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=push \
  MOA_SUPABASE_ENDPOINT="$mt/no-such-credentials" \
  "$S/transition.sh" flush >/dev/null 2>&1
rc=$?
after="$(wc -l <"$mt/workflow/spool.jsonl" 2>/dev/null || printf 0)"
[ "$rc" = 0 ] \
  && ok "자격증명이 없어도 flush 가 0 으로 끝난다" \
  || bad "자격증명이 없을 때 flush 가 $rc 로 죽습니다"
[ "$before" = "$after" ] \
  && ok "전송하지 못한 spool 이 그대로 남는다" \
  || bad "전송 실패인데 spool 이 줄었습니다"

head_ "전송이 실패하면 spool 이 그대로 남는다"
# 자격증명이 없으면 push_spool 이 조기 반환하므로 실패 경로를 지나가지 않는다.
# 자격증명은 있고 대상만 죽어 있어야 실제 실패 경로가 돈다. 이 검사가 없으면
# "실패해도 spool 을 지운다"는 회귀를 새 검사가 스스로 잡지 못한다.
fail_dir="$mt/pushfail"; mkdir -p "$fail_dir"
printf '%s\n' '{"table":"interval","row":{"interval_id":"deadbeefdeadbeefdeadbeefdeadbeef","state":"x","scope":"y"}}' \
  >"$fail_dir/spool.jsonl"
before_fail="$(wc -l <"$fail_dir/spool.jsonl")"
MOA_WORKFLOW_DIR="$fail_dir" MOA_WORKFLOW_KEY=pushfail \
  MOA_SUPABASE_URL="http://127.0.0.1:1" MOA_SUPABASE_KEY=dummy \
  "$S/transition.sh" flush >/dev/null 2>&1
rc_fail=$?
after_fail="$(wc -l <"$fail_dir/spool.jsonl")"
[ "$rc_fail" = 0 ] \
  && ok "대상이 죽어 있어도 flush 가 0 으로 끝난다" \
  || bad "전송 실패에 flush 가 $rc_fail 로 죽습니다"
[ "$before_fail" = "$after_fail" ] \
  && ok "전송이 실패하면 spool 행이 남는다" \
  || bad "전송에 실패했는데 spool 행이 사라졌습니다"
[ ! -e "$fail_dir/sent.jsonl" ] \
  && ok "전송 실패는 sent.jsonl 을 만들지 않는다" \
  || bad "실패한 행이 sent.jsonl 로 넘어갔습니다"

head_ "전송 실패에도 상태 전환이 된다"
MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=push \
  MOA_SUPABASE_URL="http://127.0.0.1:1" MOA_SUPABASE_KEY=dummy \
  "$S/transition.sh" start --state writing-a-plan --scope APP-1 >/dev/null 2>&1 \
  && ok "전송 대상이 죽어 있어도 start 가 성공한다" \
  || bad "전송 실패가 상태 전환을 막습니다"
```

- [ ] **Step 3: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A3 "자격증명이 없으면"`
Expected: `❌ 자격증명이 없을 때 flush 가 2 로 죽습니다` (`flush` 서브커맨드가 아직 없어 `die 2`)

- [ ] **Step 4: `telemetry.sh` 에 전송을 넣는다**

```bash
load_credentials() {
  local cred="${MOA_SUPABASE_ENDPOINT:-$HOME/.heymoa/credentials}"
  [ -n "${MOA_SUPABASE_URL:-}" ] && [ -n "${MOA_SUPABASE_KEY:-}" ] && return 0
  [ -r "$cred" ] || return 0
  while IFS='=' read -r k v; do
    case "$k" in
      MOA_SUPABASE_URL) MOA_SUPABASE_URL="$v" ;;
      MOA_SUPABASE_KEY) MOA_SUPABASE_KEY="$v" ;;
      MOA_ACTOR) MOA_ACTOR="$v" ;;
    esac
  done <"$cred" 2>/dev/null
  return 0
}

push_table() {
  local table="$1" rows
  rows="$(spool_rows "$table")"
  [ "$rows" != "[]" ] || return 0
  printf '%s' "$rows" | curl -sS -X POST "$MOA_SUPABASE_URL/rest/v1/$table" \
    --connect-timeout 1 --max-time 2 \
    -H "apikey: $MOA_SUPABASE_KEY" \
    -H "Authorization: Bearer $MOA_SUPABASE_KEY" \
    -H "Content-Type: application/json" \
    -H "Prefer: resolution=merge-duplicates" \
    --data-binary @- >/dev/null 2>&1 || return 0
  spool_drop "$table"
  return 0
}

push_spool() {
  load_credentials
  [ -n "${MOA_SUPABASE_URL:-}" ] && [ -n "${MOA_SUPABASE_KEY:-}" ] || return 0
  [ -s "$spool_file" ] || return 0
  local t
  for t in session interval interval_skill interval_subagent; do
    push_table "$t"
  done
  return 0
}
```

- [ ] **Step 5: `transition.sh` 에서 부른다**

`start` 서브커맨드의 `printf '시작: %s · %s\n'` 줄 바로 앞에 넣습니다.

```bash
  push_spool
```

`hook-start` 의 `jq -n --arg context "$context"` 줄 바로 앞에도 같은 한 줄을 넣습니다.

`case "$mode" in` 목록에 `flush` 를 더합니다.

```bash
flush)
  push_spool
  printf 'spool: %s\n' "$([ -r "$spool_file" ] && wc -l <"$spool_file" || printf 0)"
  ;;
```

마지막 `*) die 2 "사용법: ..."` 문구를 바꿉니다.

```bash
*) die 2 "사용법: transition.sh start|hook-start|hook-end|status|metrics|flush" ;;
```

- [ ] **Step 6: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A3 -E "자격증명이 없으면|전송 실패에도"`
Expected: `✅` 세 줄

Run: `bash scripts/selfcheck.sh >/dev/null 2>&1; echo $?`
Expected: `0`

- [ ] **Step 7: 커밋**

```bash
git add db/schema.sql scripts/telemetry.sh scripts/transition.sh scripts/selfcheck.sh
git commit -m "feat: spool 을 Supabase 로 upsert 하고 flush 명령을 넣습니다"
```

---

### Task 4: 서브에이전트 구간

**Files:**
- Modify: `hooks/claude-hooks.json`
- Modify: `hooks/codex-hooks.json`
- Modify: `scripts/transition.sh` (`hook-subagent-start`, `hook-subagent-stop`)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Consumes: Task 2의 `spool_append`, Task 1의 `run_key()`
- Produces: `$dir/subagents/<agent_id>.json` — 열린 서브에이전트 상태 파일

payload 키는 양쪽 런타임이 같습니다 — `agent_id`, `agent_type`, `session_id`, `turn_id`, `cwd`, `transcript_path`, `model`, `permission_mode`, `hook_event_name`. `SubagentStop` 에는 `agent_transcript_path`, `last_assistant_message`, `stop_hook_active` 가 더 붙습니다.

- [ ] **Step 1: 실패하는 검사를 쓴다**

```bash
head_ "서브에이전트 구간"
sub_dir="$mt/workflow/sub"
MOA_WORKFLOW_DIR="$sub_dir" MOA_WORKFLOW_KEY=sub \
  "$S/transition.sh" start --state writing-a-plan --scope APP-9 >/dev/null 2>&1
jq -nc '{hook_event_name:"SubagentStart",agent_id:"ag-1",agent_type:"Explore",
         session_id:"s-1",turn_id:"t-1",transcript_path:"-"}' \
  | MOA_WORKFLOW_DIR="$sub_dir" MOA_WORKFLOW_KEY=sub \
    "$S/transition.sh" hook-subagent-start claude >/dev/null 2>&1
jq -nc '{hook_event_name:"SubagentStop",agent_id:"ag-1",agent_type:"Explore",
         session_id:"s-1",turn_id:"t-1",transcript_path:"-",agent_transcript_path:"-"}' \
  | MOA_WORKFLOW_DIR="$sub_dir" MOA_WORKFLOW_KEY=sub \
    "$S/transition.sh" hook-subagent-stop claude >/dev/null 2>&1
jq -e 'select(.table == "interval_subagent") | .row.agent_id == "ag-1"' \
  "$sub_dir/spool.jsonl" >/dev/null 2>&1 \
  && ok "서브에이전트 구간이 spool 에 적힌다" \
  || bad "서브에이전트 구간이 적히지 않았습니다"
jq -e 'select(.table == "interval_subagent") | .row.interval_id | type == "string"' \
  "$sub_dir/spool.jsonl" >/dev/null 2>&1 \
  && ok "서브에이전트가 부모 interval 에 매달린다" \
  || bad "서브에이전트에 부모 interval_id 가 없습니다"
jq -e 'select(.table == "interval_subagent") | .row.agent_type == "Explore"' \
  "$sub_dir/spool.jsonl" >/dev/null 2>&1 \
  && ok "agent_type 이 남는다" || bad "agent_type 이 없습니다"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A4 "서브에이전트 구간"`
Expected: `❌ 서브에이전트 구간이 적히지 않았습니다`

- [ ] **Step 3: `transition.sh` 에 두 진입점을 넣는다**

`case "$mode" in` 안, `hook-end)` 다음에 넣습니다.

```bash
hook-subagent-start)
  payload="$(cat)" || exit 0
  agent_id="$(printf '%s' "$payload" | jq -r '.agent_id // "-"' 2>/dev/null)"
  [ "$agent_id" != "-" ] || exit 0
  mkdir -p "$dir/subagents" 2>/dev/null || exit 0
  printf '%s' "$payload" | jq -c \
    --arg at "$(now)" --argjson epoch "$(date +%s)" \
    --arg intervalId "$(jq -r '.intervalId // ""' "$active" 2>/dev/null)" \
    '{agent_id:.agent_id,agent_type:(.agent_type // "-"),turn_id:(.turn_id // "-"),
      interval_id:$intervalId,started_at:$at,started_epoch:$epoch}' \
    >"$dir/subagents/$agent_id.json" 2>/dev/null || exit 0
  exit 0
  ;;

hook-subagent-stop)
  runtime="${1:-unknown}"
  payload="$(cat)" || exit 0
  agent_id="$(printf '%s' "$payload" | jq -r '.agent_id // "-"' 2>/dev/null)"
  open_file="$dir/subagents/$agent_id.json"
  [ -r "$open_file" ] || exit 0
  agent_tx="$(printf '%s' "$payload" | jq -r '.agent_transcript_path // "-"' 2>/dev/null)"
  usage="$(usage_for "$runtime" "$(portable_path "$agent_tx")")"
  [ -n "$usage" ] || usage=$'0\t0\t0\t0'
  IFS=$'\t' read -r sub_in sub_out sub_cached sub_cw <<<"$usage"
  started_epoch="$(jq -r '.started_epoch // 0' "$open_file")"
  spool_append interval_subagent "$(jq -nc \
    --arg agent_id "$agent_id" \
    --arg interval_id "$(jq -r '.interval_id // ""' "$open_file")" \
    --arg turn_id "$(jq -r '.turn_id // "-"' "$open_file")" \
    --arg agent_type "$(jq -r '.agent_type // "-"' "$open_file")" \
    --arg started_at "$(jq -r '.started_at' "$open_file")" \
    --arg ended_at "$(now)" \
    --argjson seconds "$(( $(date +%s) - started_epoch ))" \
    --argjson input "${sub_in:-0}" --argjson output "${sub_out:-0}" \
    --argjson cached "${sub_cached:-0}" --argjson cache_write "${sub_cw:-0}" \
    '{agent_id:$agent_id,interval_id:$interval_id,turn_id:$turn_id,agent_type:$agent_type,
      started_at:$started_at,ended_at:$ended_at,seconds:$seconds,
      input:$input,output:$output,cached:$cached,cache_write:$cache_write}')"
  rm -f "$open_file" 2>/dev/null
  exit 0
  ;;
```

`interval_id` 가 빈 문자열이면 활성 구간이 없었다는 뜻입니다. 행은 그대로 적되 `interval_id` 가 빈 채로 남고, 이것이 "계측되지 않은 시간에 일어난 작업"의 지표가 됩니다.

- [ ] **Step 4: hook 을 등록한다**

`hooks/claude-hooks.json` 의 `hooks` 객체에 두 항목을 더합니다.

```json
    "SubagentStart": [
      {
        "matcher": ".*",
        "hooks": [
          {
            "type": "command",
            "command": "${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh hook-subagent-start claude",
            "timeout": 5
          }
        ]
      }
    ],
    "SubagentStop": [
      {
        "matcher": ".*",
        "hooks": [
          {
            "type": "command",
            "command": "${CLAUDE_PLUGIN_ROOT}/scripts/transition.sh hook-subagent-stop claude",
            "timeout": 5
          }
        ]
      }
    ]
```

`hooks/codex-hooks.json` 에도 같은 두 항목을 더하되 `matcher` 없이, 명령은 `"\"${PLUGIN_ROOT}/scripts/transition.sh\" hook-subagent-start codex"` 형태로, `timeout` 은 `10` 으로 씁니다. Codex 는 `SessionEnd` 에만 상한이 있고 나머지는 상한이 없습니다.

- [ ] **Step 5: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A4 "서브에이전트 구간"`
Expected: `✅` 세 줄

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A3 "JSON 문법"`
Expected: `hooks/claude-hooks.json` 과 `hooks/codex-hooks.json` 이 `✅`

- [ ] **Step 6: 커밋**

```bash
git add hooks/claude-hooks.json hooks/codex-hooks.json scripts/transition.sh scripts/selfcheck.sh
git commit -m "feat: 서브에이전트 구간을 부모 상태 구간에 매답니다"
```

---

### Task 5: transcript 부가 추출과 `enrichment`

**Files:**
- Modify: `scripts/telemetry.sh` (추출 함수)
- Modify: `scripts/transition.sh` (`close_active()` 의 spool 행에 부가 필드 추가)
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Consumes: Task 2의 `spool_append`
- Produces:
  - `enrich_interval <runtime> <transcript> <started_at> <ended_at>` — `model`·`effort`·`denials`·`hook_errors`·`enrichment` 를 탭으로 구분해 한 줄 출력. 실패해도 `-\t-\t0\t0\tfailed` 를 출력하고 0 으로 끝남
  - `skill_rows <runtime> <transcript> <started_at> <ended_at> <interval_id>` — Claude 면 `interval_skill` 행을 spool 에 적고, Codex 면 아무것도 하지 않음

- [ ] **Step 1: 실패하는 검사를 쓴다**

```bash
head_ "부가 추출"
et="$mt/enrich"; mkdir -p "$et"
cat >"$et/tx.jsonl" <<'FIXTURE'
{"type":"summary","summary":"타임스탬프 없는 메타 레코드. 창에 들어오면 안 된다"}
{"timestamp":"2026-08-24T00:00:00.500Z","attributionSkill":"moa:writing-a-plan","attributionPlugin":"moa","effort":"high","message":{"model":"claude-opus-5","usage":{"input_tokens":1,"output_tokens":2,"cache_read_input_tokens":3,"cache_creation_input_tokens":4}}}
{"timestamp":"2026-08-24T00:00:02.100Z","attributionSkill":"moa:writing-a-plan","attributionPlugin":"moa","effort":"high","message":{"model":"claude-opus-5","usage":{"input_tokens":1,"output_tokens":2,"cache_read_input_tokens":3,"cache_creation_input_tokens":4}}}
{"timestamp":"2026-08-24T00:00:03.900Z","toolDenialKind":"user-rejected"}
{"timestamp":"2026-08-24T00:00:59.000Z","attributionSkill":"moa:should-not-appear","attributionPlugin":"moa","effort":"low","message":{"model":"other-model","usage":{"input_tokens":9,"output_tokens":9,"cache_read_input_tokens":9,"cache_creation_input_tokens":9}}}
FIXTURE
out="$(MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"
  enrich_interval claude "'"$et"'/tx.jsonl" 2026-08-24T00:00:00Z 2026-08-24T00:00:10Z')"
printf '%s' "$out" | awk -F'\t' '$1=="claude-opus-5" && $2=="high" && $3==1 && $5=="ok" {exit 0} {exit 1}' \
  && ok "model·effort·denials 를 뽑고 enrichment 가 ok 다" \
  || bad "부가 추출 결과가 다릅니다: $out"

# 창 경계. 시작 시각과 같은 초에 있는 밀리초 줄이 들어와야 하고, 창 밖의 줄은
# 빠져야 한다. 이 둘이 없으면 시각 비교가 1초 밀려도 검사가 통과한다.
MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"
  skill_rows claude "'"$et"'/tx.jsonl" 2026-08-24T00:00:00Z 2026-08-24T00:00:10Z iv-1'
jq -e 'select(.table == "interval_skill") | .row
  | .skill == "moa:writing-a-plan" and .turns == 2' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "시작 경계와 같은 초의 밀리초 줄이 창에 들어온다" \
  || bad "창이 1초 밀렸습니다 — 경계 줄을 놓쳤습니다"
jq -e 'select(.table == "interval_skill") | .row | .skill == "moa:should-not-appear"' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && bad "창 밖의 줄이 들어왔습니다" \
  || ok "창 밖의 줄은 빠진다"
miss="$(MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"
  enrich_interval claude "'"$et"'/none.jsonl" 2026-08-24T00:00:00Z 2026-08-24T00:00:10Z')"
printf '%s' "$miss" | awk -F'\t' '$5=="failed" {exit 0} {exit 1}' \
  && ok "transcript 가 없으면 enrichment 가 failed 다" \
  || bad "없는 transcript 에서 failed 로 표시되지 않았습니다: $miss"
codex_out="$(MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"
  enrich_interval codex "'"$et"'/tx.jsonl" 2026-08-24T00:00:00Z 2026-08-24T00:00:10Z')"
printf '%s' "$codex_out" | awk -F'\t' '$5=="none" || $5=="partial" {exit 0} {exit 1}' \
  && ok "Codex 는 none 또는 partial 로 구분된다" \
  || bad "Codex 판정이 잘못됐습니다: $codex_out"
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A4 "부가 추출"`
Expected: `❌ 부가 추출 결과가 다릅니다:` (함수가 없어 빈 출력)

- [ ] **Step 3: `telemetry.sh` 에 추출을 넣는다**

**시각 비교를 초 단위로 맞춥니다.** transcript 의 `timestamp` 에는 밀리초가 있고(`2026-08-24T02:26:58.664Z`) `transition.sh` 의 `now()` 에는 없습니다(`2026-08-24T04:10:00Z`). 그대로 문자열 비교하면 `"...58.664Z" >= "...58Z"` 가 **거짓**이고 `<=` 는 **참**이라, 시작 경계와 같은 초의 줄은 빠지고 종료 경계와 같은 초의 줄은 들어옵니다. 창이 통째로 1초 밀립니다. 구간의 첫 턴이 잘리는데 새로 진입한 skill 의 `attributionSkill` 이 처음 나타나는 자리가 거기라, 짧은 구간에서는 skill 이 통째로 사라집니다.

그래서 양쪽을 19자로 잘라 비교합니다. `timestamp` 가 없는 줄(요약·메타 레코드)은 `// ""` 로 빈 문자열이 되어 어떤 날짜보다 작으므로 자연히 빠집니다. `// "null"` 이 되면 `"n" > "2"` 라 오히려 전부 포함되니 `tostring` 을 쓰면 안 됩니다.

```bash
enrich_interval() {
  local runtime="$1" tx="$2" from="$3" to="$4"
  local model effort denials hook_errors
  tx="$(resolve_path "$tx")"
  if [ "$tx" = "-" ] || [ ! -r "$tx" ]; then
    printf -- '-\t-\t0\t0\tfailed\n'; return 0
  fi
  if [ "$runtime" = codex ]; then
    model="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
      'select(.type=="turn_context")
       | select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
       | .payload.model // empty' "$tx" 2>/dev/null | tail -1)"
    effort="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
      'select(.type=="turn_context")
       | select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
       | .payload.effort // empty' "$tx" 2>/dev/null | tail -1)"
    printf '%s\t%s\t0\t0\tnone\n' "${model:--}" "${effort:--}"
    return 0
  fi
  model="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | .message.model // empty' "$tx" 2>/dev/null | tail -1)"
  effort="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | .effort // empty' "$tx" 2>/dev/null | tail -1)"
  denials="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | select(.toolDenialKind) | 1' "$tx" 2>/dev/null | wc -l | tr -d ' ')"
  hook_errors="$(jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | select((.hookErrors // 0) != 0) | 1' "$tx" 2>/dev/null | wc -l | tr -d ' ')"
  if [ -n "$model" ] && [ -n "$effort" ]; then
    printf '%s\t%s\t%s\t%s\tok\n' "$model" "$effort" "${denials:-0}" "${hook_errors:-0}"
  else
    printf '%s\t%s\t%s\t%s\tpartial\n' "${model:--}" "${effort:--}" "${denials:-0}" "${hook_errors:-0}"
  fi
  return 0
}

skill_rows() {
  local runtime="$1" tx="$2" from="$3" to="$4" iid="$5"
  [ "$runtime" = claude ] || return 0
  tx="$(resolve_path "$tx")"
  [ "$tx" != "-" ] && [ -r "$tx" ] || return 0
  jq -r --arg f "${from:0:19}" --arg t "${to:0:19}" \
    'select(((.timestamp // "")[0:19]) >= $f and ((.timestamp // "")[0:19]) <= $t)
     | select(.attributionSkill)
     | [.attributionSkill, (.attributionPlugin // "-")] | @tsv' "$tx" 2>/dev/null \
    | sort | uniq -c | while read -r turns skill plugin; do
        [ -n "$skill" ] || continue
        spool_append interval_skill "$(jq -nc \
          --arg interval_id "$iid" --arg skill "$skill" --arg plugin "$plugin" \
          --argjson turns "$turns" \
          '{interval_id:$interval_id,skill:$skill,plugin:$plugin,turns:$turns}')"
      done
  return 0
}
```

`resolve_path` 는 Task 2에서 `telemetry.sh` 로 옮겼으므로 이 모듈 안에 있습니다.

**알려진 한계**: 창의 양끝을 초 단위로 자르므로, 종료 시각과 같은 초에 있는 줄은 닫히는 구간과 다음 구간 양쪽에 들어갈 수 있습니다. 반대로 `< t` 로 엄격하게 자르면 모든 구간의 **마지막 턴**이 통째로 빠지는데, 그 턴은 그 구간이 실제로 한 일입니다. 경계 1초가 두 번 세어지는 쪽이 매 구간 마지막 턴을 잃는 쪽보다 낫다고 판단했습니다. `now()` 가 초 단위라 더 정밀하게는 못 자릅니다.

- [ ] **Step 4: `close_active()` 가 부가 값을 싣게 한다**

Task 2에서 넣은 `spool_append interval ...` 호출 바로 앞에 넣습니다.

```bash
  IFS=$'\t' read -r i_model i_effort i_denials i_hookerr i_enrich < <(
    enrich_interval "$runtime" "$transcript" "$started" "$ended")
  skill_rows "$runtime" "$transcript" "$started" "$ended" "$interval_id"
```

`spool_append interval` 의 `jq -nc` 인자에 다섯을 더합니다.

```bash
    --arg model "$i_model" --arg effort "$i_effort" --arg enrichment "$i_enrich" \
    --argjson denials "${i_denials:-0}" --argjson hook_errors "${i_hookerr:-0}" \
```

그리고 객체 본문에 다섯 필드를 더합니다.

```
      model:$model,effort:$effort,enrichment:$enrichment,
      denials:$denials,hook_errors:$hook_errors,
```

- [ ] **Step 5: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A4 "부가 추출"`
Expected: `✅` 세 줄

Run: `bash scripts/selfcheck.sh >/dev/null 2>&1; echo $?`
Expected: `0`

- [ ] **Step 6: 커밋**

```bash
git add scripts/telemetry.sh scripts/transition.sh scripts/selfcheck.sh
git commit -m "feat: transcript 부가 값을 뽑고 추출 품질을 enrichment 로 남깁니다"
```

---

### Task 6: skill 의 state 선언

이 Task는 다른 Task에 의존하지 않습니다. 먼저 해도 됩니다.

**Files:**
- Modify: `skills/clarifying-decisions/SKILL.md`, `skills/decomposing-issues/SKILL.md`, `skills/drafting-project-issues/SKILL.md`, `skills/opening-a-project/SKILL.md`, `skills/picking-up-an-issue/SKILL.md`, `skills/transitioning-workflow-state/SKILL.md`, `skills/writing-a-plan/SKILL.md`, `skills/writing-a-prd/SKILL.md`, `skills/writing-a-spec/SKILL.md`, `skills/writing-an-issue/SKILL.md`, `skills/writing-project-docs/SKILL.md`
- Modify: `skills/transitioning-workflow-state/references/rules.md`
- Test: `scripts/selfcheck.sh`

**Interfaces:**
- Consumes: 없음
- Produces: 각 `SKILL.md` frontmatter 의 `state:` 값. 상태 이름은 skill 디렉터리 이름과 같습니다

- [ ] **Step 1: 실패하는 검사를 쓴다**

```bash
head_ "skill 의 state 선언"
missing=""
for sk in "$here"/skills/*/SKILL.md; do
  name="$(basename "$(dirname "$sk")")"
  awk '/^---$/{c++; next} c==1 && /^state:[[:space:]]*/{found=1} END{exit !found}' "$sk" \
    || missing="$missing $name"
done
[ -z "$missing" ] \
  && ok "모든 skill 이 state 를 선언한다" \
  || bad "state 선언이 없는 skill:$missing"
for sk in "$here"/skills/*/SKILL.md; do
  name="$(basename "$(dirname "$sk")")"
  declared="$(awk '/^---$/{c++; next} c==1 && /^state:[[:space:]]*/{sub(/^state:[[:space:]]*/,""); print; exit}' "$sk")"
  [ "$declared" = "$name" ] || { bad "$name 의 state 가 디렉터리 이름과 다릅니다: $declared"; break; }
done
```

- [ ] **Step 2: 검사가 실패하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A2 "skill 의 state 선언"`
Expected: `❌ state 선언이 없는 skill: clarifying-decisions decomposing-issues ...` 열한 개

- [ ] **Step 3: 열한 개 `SKILL.md` 에 `state:` 를 넣는다**

각 파일의 frontmatter 에서 `description:` 줄 다음에 한 줄을 더합니다. 값은 그 skill 디렉터리 이름입니다.

```bash
for d in clarifying-decisions decomposing-issues drafting-project-issues \
         opening-a-project picking-up-an-issue transitioning-workflow-state \
         writing-a-plan writing-a-prd writing-a-spec writing-an-issue \
         writing-project-docs; do
  f="skills/$d/SKILL.md"
  grep -q '^state:' "$f" && continue
  awk -v s="$d" '
    /^---$/ { c++ }
    { print }
    c == 1 && /^description:/ && !done { print "state: " s; done = 1 }
  ' "$f" >"$f.tmp" && mv "$f.tmp" "$f"
done
```

- [ ] **Step 4: `rules.md` 에 규칙을 적는다**

`skills/transitioning-workflow-state/references/rules.md` 의 `- 상태 이름은 스킬 이름이나 개발 레포의 AGENTS.md 정의를 따릅니다.` 줄을 다음 둘로 바꿉니다.

```markdown
- skill 이 frontmatter 에 `state` 를 선언했으면 그 값을 그대로 씁니다.
- 개발 레포가 `AGENTS.md` 에 정의한 상태는 자유 형식입니다. 하네스가 이름을 거부하지 않습니다.
```

- [ ] **Step 5: 검사가 통과하는지 확인한다**

Run: `bash scripts/selfcheck.sh 2>&1 | grep -A2 "skill 의 state 선언"`
Expected: `✅ 모든 skill 이 state 를 선언한다`

Run: `bash scripts/selfcheck.sh >/dev/null 2>&1; echo $?`
Expected: `0`

- [ ] **Step 6: 커밋**

```bash
git add skills/
git commit -m "feat: 각 skill 이 자기 workflow state 를 선언합니다"
```

---

## 마지막 확인

모든 Task 를 마친 뒤 한 번 돌립니다.

- [ ] `bash scripts/selfcheck.sh` 가 종료 코드 0
- [ ] `bash scripts/transition.sh metrics` 가 이관된 기존 구간을 보여줌
- [ ] `bash scripts/transition.sh flush` 가 자격증명 없이도 0 으로 끝남
- [ ] `git status --short` 에 계획 밖의 파일이 없음

`db/schema.sql` 은 Supabase SQL Editor 에 사람이 한 번 붙여 넣습니다. 이 계획에는 자동 적용이 없습니다.
