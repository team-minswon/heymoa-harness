#!/usr/bin/env bash
# 이 하네스가 아직 맞는지 봅니다. 고친 뒤 이걸 돌립니다.
#
# 여기 있는 검사는 실제로 발생한 오류를 재현합니다. 같은 오류가 반복되지 않도록
# 수정할 때 관련 검사를 함께 추가합니다.

set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$here/scripts"
fail=0

# 이 스위트는 팀 공용 Supabase 에 닿으면 안 됩니다. 예전에 selfcheck 가 실제 계측에
# 테스트 행(session "current", interval scope "APP-OLD")을 적재했습니다. 개별 검사가
# per-invocation 으로 주는 MOA_SUPABASE_URL 은 아래 값을 그대로 이깁니다.
export MOA_SUPABASE_ENDPOINT="/nonexistent/selfcheck-has-no-credentials"
export MOA_SUPABASE_URL=""
export MOA_SUPABASE_KEY=""

# 실제 $HOME/.heymoa 도 건드리면 안 됩니다. MOA_LAUNCHER_DIR 없이 hook-start 를 부르면
# register_launcher 가 사용자의 launcher 와 moa 심볼릭 링크를 이 체크아웃으로 덮어씁니다.
# 시작과 끝의 지문을 비교해 그 회귀를 잡습니다.
real_home_fingerprint() {
  { readlink "$HOME/.heymoa/moa" 2>/dev/null
    stat -c '%i %Y' "$HOME/.heymoa/moa" "$HOME/.heymoa/bin/moa-transition" 2>/dev/null; } | cksum
}
real_home_before="$(real_home_fingerprint)"

ok()   { printf '  ✅ %s\n' "$1"; }
bad()  { printf '  ❌ %s\n' "$1"; fail=1; }
head_() { printf '\n%s\n' "$1"; }

head_ "JSON 문법"
for f in .claude-plugin/plugin.json .claude-plugin/marketplace.json \
  .codex-plugin/plugin.json .agents/plugins/marketplace.json \
  hooks/claude-hooks.json hooks/codex-hooks.json registry/repos.json; do
  jq -e . "$here/$f" >/dev/null 2>&1 && ok "$f" || bad "$f 가 깨졌습니다"
done

head_ "셸 문법"
for f in "$S"/*.sh; do
  bash -n "$f" 2>/dev/null && ok "$(basename "$f")" || bad "$(basename "$f") 문법 오류"
done

head_ "설치 위자드"
if "$S/setup-selfcheck.sh" >/dev/null 2>&1; then
  ok "설치·설정·검사·재실행"
else
  bad "설치 위자드 시나리오가 실패했습니다"
fi

head_ "플러그인 구조"
command -v claude >/dev/null 2>&1 && {
  claude plugin validate "$here" >/dev/null 2>&1 \
    && ok "claude plugin validate" || bad "claude plugin validate 가 실패했습니다"
}
for f in "$here"/skills/*/SKILL.md; do
  b="$(basename "$(dirname "$f")")"
  # 프론트매터의 name 이 폴더 이름과 다르면 스킬이 안 걸립니다
  n="$(sed -n 's/^name: *//p' "$f" | head -1)"
  d="$(sed -n 's/^description: *//p' "$f" | head -1)"
  [ "$n" = "$b" ] || bad "skills/$b — name 이 '$n' 입니다"
  [ -n "$d" ]     || bad "skills/$b — description 이 없습니다"
  [ -s "$(dirname "$f")/references/rules.md" ] \
    || bad "skills/$b — references/rules.md 가 없습니다"
  [ -s "$(dirname "$f")/references/flow.md" ] \
    || bad "skills/$b — references/flow.md 가 없습니다"
done
[ $fail -eq 0 ] && ok "스킬 프론트매터 $(ls -d "$here"/skills/*/ | wc -l | tr -d ' ')개"
head_ "skill 의 state 선언"
missing=""
wrong=""
for sk in "$here"/skills/*/SKILL.md; do
  name="$(basename "$(dirname "$sk")")"
  declared="$(awk '/^---$/{c++; next} c==1 && /^state:[[:space:]]*/{
    sub(/^state:[[:space:]]*/,""); print; exit
  }' "$sk")"
  [ -n "$declared" ] || missing="$missing $name"
  [ -z "$declared" ] || [ "$declared" = "$name" ] || wrong="$wrong $name=$declared"
done
[ -z "$missing" ] \
  && ok "모든 skill 이 state 를 선언한다" \
  || bad "state 선언이 없는 skill:$missing"
[ -z "$wrong" ] \
  && ok "skill state 가 디렉터리 이름과 일치한다" \
  || bad "디렉터리 이름과 다른 skill state:$wrong"
for f in "$here"/commands/*.md; do
  head -1 "$f" | grep -q '^---$' || bad "commands/$(basename "$f") — 프론트매터가 없습니다"
done
[ ! -d "$here/templates" ] && ok "최상위 templates 없음" || bad "templates/ 가 아직 남아 있습니다"
for f in \
  writing-a-prd/references/prd.md \
  writing-project-docs/references/index.md \
  writing-project-docs/references/architecture.md \
  writing-project-docs/references/contract.md \
  writing-project-docs/references/erd.md \
  drafting-project-issues/references/issue.md \
  drafting-project-issues/references/issue-map.md \
  opening-a-project/references/project.md \
  writing-an-issue/references/issue.md \
  writing-a-spec/references/spec.md \
  writing-a-plan/references/plan.md
do
  [ -s "$here/skills/$f" ] && ok "skills/$f" || bad "skills/$f 가 없습니다"
done
style_pattern='닿.{0}는[[:space:]]+곳|문서가[[:space:]]+산.{0}다|spec[[:space:]]*을[[:space:]]*공.{0}격|캐.{0}묻|같은[[:space:]]+그림을[[:space:]]+보고|PR[[:space:]]*을[[:space:]]*내립.{0}니다'
if grep -R -n -E "$style_pattern" \
  "$here/README.md" "$here/commands" "$here/rules" "$here/skills" >/dev/null 2>&1; then
  bad "문서에 모호하거나 역할극 성격의 표현이 남아 있습니다"
else
  ok "문서 표현 규칙"
fi
if grep -R -n '\${CLAUDE_PLUGIN_ROOT}' "$here/skills" "$here/rules" >/dev/null 2>&1; then
  bad "공용 skill·rule에 Claude 전용 경로가 남았습니다"
else
  ok "공용 skill·rule은 런타임 중립 경로를 사용"
fi
jq -e '.hooks.SessionEnd[0].hooks | any(.command | endswith("/transition.sh hook-end claude"))' \
  "$here/hooks/claude-hooks.json" >/dev/null 2>&1 \
  && ok "Claude SessionEnd가 상태를 저장" || bad "Claude SessionEnd hook이 없습니다"
jq -e '.hooks.SessionStart[0].hooks | any(.command | endswith("/transition.sh hook-start claude"))' \
  "$here/hooks/claude-hooks.json" >/dev/null 2>&1 \
  && ok "Claude SessionStart가 세션을 연결" || bad "Claude SessionStart hook이 없습니다"
jq -e '
  (.hooks.SessionStart[0].hooks | length == 1 and any(.command | endswith("hook-start codex"))) and
  (.hooks.SessionEnd[0].hooks | length == 1 and any(.command | endswith("hook-end codex"))) and
  (.hooks.SubagentStart[0].hooks | length == 1 and any((.command | endswith("hook-subagent-start codex")) and .timeout == 10)) and
  (.hooks.SubagentStop[0].hooks | length == 1 and any((.command | endswith("hook-subagent-stop codex")) and .timeout == 10)) and
  ((.hooks | keys | sort) == ["SessionEnd","SessionStart","SubagentStart","SubagentStop"])
' "$here/hooks/codex-hooks.json" >/dev/null 2>&1 \
  && ok "Codex hook은 세션·서브에이전트 구간을 기록" || bad "Codex hook 구성이 어긋납니다"
jq -e '
  (.hooks.SubagentStart[0].hooks | any((.command | endswith("hook-subagent-start claude")) and .timeout == 5)) and
  (.hooks.SubagentStop[0].hooks | any((.command | endswith("hook-subagent-stop claude")) and .timeout == 5)) and
  ((.hooks | keys | sort) == ["SessionEnd","SessionStart","SubagentStart","SubagentStop"])
' \
  "$here/hooks/claude-hooks.json" >/dev/null 2>&1 \
  && ok "Claude hook은 세션·서브에이전트 구간을 기록" || bad "Claude hook 구성이 어긋납니다"
jq -e '.hooks == "./hooks/claude-hooks.json"' "$here/.claude-plugin/plugin.json" >/dev/null 2>&1 \
  && ok "Claude manifest는 Claude hook을 사용" || bad "Claude hook 경로가 어긋납니다"
jq -e '.hooks == "./hooks/codex-hooks.json"' "$here/.codex-plugin/plugin.json" >/dev/null 2>&1 \
  && ok "Codex manifest는 Codex hook을 명시" || bad "Codex hook 경로가 어긋납니다"
# Claude 는 plugin.json 의 hooks 필드와 별개로 hooks/hooks.json 을 자동으로 더 읽는다.
# 그 파일에 Codex hook 을 두면 Claude 세션 종료마다 ${PLUGIN_ROOT} 가 빈 값으로 전개되어 실패했다.
[ ! -e "$here/hooks/hooks.json" ] \
  && ok "기본 탐색 경로 hooks/hooks.json 없음" || bad "hooks/hooks.json 이 있으면 Claude 가 Codex hook 까지 실행합니다"
workflow_tmp="$(mktemp -d)"
workflow_from_tmux="$(cd "$here" && TMUX_PANE=%1 WEZTERM_PANE=1 MOA_WORKFLOW_DIR="$workflow_tmp" \
  "$S/transition.sh" status | sed -n 's/^workflow: //p')"
workflow_from_wezterm="$(cd "$here" && TMUX_PANE=%2 WEZTERM_PANE=2 MOA_WORKFLOW_DIR="$workflow_tmp" \
  "$S/transition.sh" status | sed -n 's/^workflow: //p')"
[ "$workflow_from_tmux" = "$workflow_from_wezterm" ] \
  && ok "workflow 경로는 터미널 환경과 무관" || bad "workflow 경로가 tmux·WezTerm 환경에 의존합니다"
rm -rf "$workflow_tmp"
grep -q 'mcp__plugin_linear_linear__\*' "$here/commands/project.md" \
  && ok "Linear 발행 명령은 Linear MCP를 허용" || bad "project 명령에 Linear MCP 권한이 없습니다"

head_ "레포 판정"
for r in docs heymoa-server heymoa-web heymoa-ai heymoa-infra heymoa-ontology heymoa-harness; do
  d="$HOME/Projects/HeyMoa/$r"
  [ -d "$d" ] || { printf '  ·  %s 는 클론돼 있지 않습니다\n' "$r"; continue; }
  got="$(cd "$d" && "$S/repo-context.sh" MOA_REPO 2>/dev/null)"
  [ "$got" = "$r" ] && ok "$r" || bad "$r → '$got' 로 잡혔습니다"
done

head_ "개발 레포의 프로젝트 브랜치 계층"
for r in heymoa-server heymoa-web heymoa-ai; do
  d="$HOME/Projects/HeyMoa/$r"
  [ -d "$d" ] || { printf '  ·  %s 는 클론돼 있지 않습니다\n' "$r"; continue; }
  enabled="$(cd "$d" && "$S/repo-context.sh" MOA_PROJECT_BRANCHES 2>/dev/null)"
  [ "$enabled" = true ] && ok "$r" || bad "$r 프로젝트 브랜치 계층이 꺼져 있습니다"
done
d="$HOME/Projects/HeyMoa/heymoa-server"
if [ -d "$d" ]; then
  pattern="$(cd "$d" && "$S/repo-context.sh" MOA_PROJECT_BRANCH_PATTERN 2>/dev/null)"
  issue_merge="$(cd "$d" && "$S/repo-context.sh" MOA_ISSUE_MERGE 2>/dev/null)"
  project_merge="$(cd "$d" && "$S/repo-context.sh" MOA_PROJECT_MERGE 2>/dev/null)"
  [ "$pattern" = 'pro-{n}/{project}' ] && ok "프로젝트 브랜치 패턴" || bad "프로젝트 브랜치 패턴: $pattern"
  [ "$issue_merge" = squash ] && ok "APP → PRO squash" || bad "APP 병합 방식: $issue_merge"
  [ "$project_merge" = rebase ] && ok "PRO → dev rebase" || bad "PRO 병합 방식: $project_merge"
fi
d="$HOME/Projects/HeyMoa/heymoa-infra"
if [ -d "$d" ]; then
  enabled="$(cd "$d" && "$S/repo-context.sh" MOA_PROJECT_BRANCHES 2>/dev/null)"
  [ "$enabled" = false ] && ok "infra 는 기존 브랜치 유지" || bad "infra 프로젝트 브랜치 계층: $enabled"
fi

head_ "APP worktree 를 PRO worktree 로 병합"
merge_tmp="$(mktemp -d)"
merge_repo="$merge_tmp/repo"
pro_wt="$merge_tmp/pro"
app_wt="$merge_tmp/app"
fake_bin="$merge_tmp/bin"
verify_log="$merge_tmp/verify.log"
mkdir -p "$merge_repo" "$fake_bin"
git -C "$merge_repo" init -q -b dev
git -C "$merge_repo" config user.name selfcheck
git -C "$merge_repo" config user.email selfcheck@example.com
git -C "$merge_repo" remote add origin git@github.com:team-minswon/heymoa-web.git
printf '%s\n' base >"$merge_repo/base.txt"
git -C "$merge_repo" add base.txt
git -C "$merge_repo" commit -qm base
git -C "$merge_repo" branch pro-42/realtime-context
git -C "$merge_repo" worktree add -q "$pro_wt" pro-42/realtime-context
git -C "$merge_repo" branch feat/app-451/realtime-context pro-42/realtime-context
git -C "$merge_repo" worktree add -q "$app_wt" feat/app-451/realtime-context
printf '%s\n' change >"$app_wt/change.txt"
git -C "$app_wt" add change.txt
git -C "$app_wt" commit -qm change
printf '%s\n' '#!/usr/bin/env bash' 'printf '\''%s\n'\'' "$*" >>"${MOA_TEST_LOG:?}"' >"$fake_bin/pnpm"
chmod +x "$fake_bin/pnpm"
before="$(git -C "$pro_wt" rev-list --count HEAD)"
( cd "$pro_wt" && PATH="$fake_bin:$PATH" MOA_TEST_LOG="$verify_log" \
  "$S/merge-worktree.sh" "$app_wt" >/dev/null 2>&1 ); rc=$?
[ $rc -eq 2 ] && ok "APP 병합은 --title 없이는 거부 (exit 2)" \
  || bad "APP 병합이 --title 없이 exit $rc 로 끝났습니다 (2 여야 합니다)"
( cd "$pro_wt" && PATH="$fake_bin:$PATH" MOA_TEST_LOG="$verify_log" \
  "$S/merge-worktree.sh" "$app_wt" --title "[APP-999] 다른 이슈 제목" >/dev/null 2>&1 ); rc=$?
[ $rc -eq 2 ] && ok "--title 의 번호가 source 브랜치와 다르면 거부 (exit 2)" \
  || bad "번호가 다른 --title 이 exit $rc 로 끝났습니다 (2 여야 합니다)"
: >"$verify_log"
if ( cd "$pro_wt" && PATH="$fake_bin:$PATH" MOA_TEST_LOG="$verify_log" \
  "$S/merge-worktree.sh" "$app_wt" --title "[APP-451] 실시간 문맥 경계" >/dev/null 2>&1 ); then
  after="$(git -C "$pro_wt" rev-list --count HEAD)"
  [ "$after" -eq $((before + 1)) ] && [ -f "$pro_wt/change.txt" ] \
    && ok "APP를 검증하고 PRO에 commit 하나로 병합" \
    || bad "APP 병합 결과가 commit 하나가 아닙니다"
  [ "$(git -C "$pro_wt" log -1 --format=%s)" = "[APP-451] 실시간 문맥 경계" ] \
    && ok "squash 커밋 제목이 --title 의 Linear 이슈 제목" \
    || bad "squash 커밋 제목이 --title 과 다릅니다: $(git -C "$pro_wt" log -1 --format=%s)"
  [ "$(wc -l <"$verify_log" | tr -d ' ')" = 2 ] \
    && ok "레지스트리 verify 실행" || bad "verify 명령을 전부 실행하지 않았습니다"
else
  bad "APP → PRO 병합 명령이 실패했습니다"
fi

before="$(git -C "$merge_repo" rev-list --count HEAD)"
if ( cd "$merge_repo" && PATH="$fake_bin:$PATH" MOA_TEST_LOG="$verify_log" \
  "$S/merge-worktree.sh" "$pro_wt" >/dev/null 2>&1 ); then
  after="$(git -C "$merge_repo" rev-list --count HEAD)"
  [ "$after" -eq $((before + 1)) ] \
    && [ "$(git -C "$merge_repo" rev-parse HEAD)" = "$(git -C "$pro_wt" rev-parse HEAD)" ] \
    && ok "PRO를 검증하고 dev에 fast-forward 병합" \
    || bad "PRO → dev 병합이 commit 기록을 보존하지 않았습니다"
else
  bad "PRO → dev 병합 명령이 실패했습니다"
fi
git -C "$merge_repo" worktree remove --force "$app_wt" >/dev/null 2>&1

# 하위 APP → 부모 APP 도 PR 없이 같은 스크립트로 squash 합니다. branchHierarchy 레포에서만
# 있으므로 heymoa-web 인 채로는 exit 3 이어야 하고, heymoa-ai 로 바꾸면 통과해야 합니다.
parent_wt="$merge_tmp/parent"; child_wt="$merge_tmp/child"
git -C "$merge_repo" branch feat/app-460/parent pro-42/realtime-context
git -C "$merge_repo" worktree add -q "$parent_wt" feat/app-460/parent
git -C "$merge_repo" branch feat/app-461/child feat/app-460/parent
git -C "$merge_repo" worktree add -q "$child_wt" feat/app-461/child
printf '%s\n' child >"$child_wt/child.txt"
git -C "$child_wt" add child.txt && git -C "$child_wt" commit -qm child
( cd "$parent_wt" && PATH="$fake_bin:$PATH" MOA_TEST_LOG="$verify_log" \
  "$S/merge-worktree.sh" "$child_wt" --title "[APP-461] 자식 이슈" >/dev/null 2>&1 ); rc=$?
[ $rc -eq 3 ] && ok "계층 없는 레포는 APP → APP 을 거부 (exit 3)" \
  || bad "계층 없는 레포에서 APP → APP 이 exit $rc 로 끝났습니다 (3 이어야 합니다)"
git -C "$merge_repo" remote set-url origin git@github.com:team-minswon/heymoa-ai.git
cp "$fake_bin/pnpm" "$fake_bin/uv"
before="$(git -C "$parent_wt" rev-list --count HEAD)"
if ( cd "$parent_wt" && PATH="$fake_bin:$PATH" MOA_TEST_LOG="$verify_log" \
  "$S/merge-worktree.sh" "$child_wt" --title "[APP-461] 자식 이슈" >/dev/null 2>&1 ) \
  && [ "$(git -C "$parent_wt" rev-list --count HEAD)" -eq $((before + 1)) ] \
  && git -C "$parent_wt" log -1 --format=%s | grep -q '^\[APP-461\]'; then
  ok "하위 APP를 부모 APP에 commit 하나로 병합"
else
  bad "하위 APP → 부모 APP 병합이 실패했거나 commit 하나가 아닙니다"
fi
git -C "$merge_repo" worktree remove --force "$child_wt" >/dev/null 2>&1
git -C "$merge_repo" worktree remove --force "$parent_wt" >/dev/null 2>&1
git -C "$merge_repo" worktree remove --force "$pro_wt" >/dev/null 2>&1
rm -rf "$merge_tmp"

head_ "등록되지 않은 레포는 exit 3으로 종료한다"
# 암묵적 기본값이 잘못된 라벨·브랜치를 만들고 Linear에 남는 것을 막습니다
tmp="$(mktemp -d)"; git -C "$tmp" init -q
( cd "$tmp" && "$S/repo-context.sh" >/dev/null 2>&1 ); rc=$?
[ $rc -eq 3 ] && ok "exit 3" || bad "exit $rc (3 이어야 합니다)"
rm -rf "$tmp"

head_ "worktree 안에서도 원본 레포와 docs 를 찾는다"
# 워크트리 폴더는 브랜치 이름을 따는 일이 많아서, 디렉터리 이름으로 판정하면 깨집니다
wt="$(mktemp -d)/wt"
if git -C "$HOME/Projects/HeyMoa/heymoa-ai" worktree add --detach "$wt" HEAD -q 2>/dev/null; then
  got="$(cd "$wt" && "$S/repo-context.sh" MOA_REPO 2>/dev/null)"
  dr="$(cd "$wt" && "$S/repo-context.sh" MOA_DOCS_ROOT 2>/dev/null)"
  [ "$got" = "heymoa-ai" ] && ok "레포 판정" || bad "워크트리에서 '$got' 로 잡혔습니다"
  [ -n "$dr" ] && ok "docs 해석 ($dr)" || bad "워크트리에서 docs 를 못 찾았습니다"
  git -C "$HOME/Projects/HeyMoa/heymoa-ai" worktree remove --force "$wt" 2>/dev/null
else
  printf '  ·  heymoa-ai 가 없어 건너뜁니다\n'
fi

head_ "한글 경로가 살아 나온다 (core.quotepath)"
# 안 붙이면 projects/ 매치가 144 → 1로 줄지만 성공으로 처리됩니다.
n="$("$S/docs-read.sh" --ls projects/ 2>/dev/null | wc -l | tr -d ' ')"
k="$("$S/docs-read.sh" --ls projects/ 2>/dev/null | LC_ALL=C grep -c '[^ -~]')"
[ "${n:-0}" -gt 100 ] && ok "projects/ 아래 $n 건" || bad "projects/ 가 $n 건뿐입니다 — quotepath 를 놓쳤습니다"
[ "${k:-0}" -gt 0 ]   && ok "한글 경로 $k 건이 그대로" || bad "한글 경로가 이스케이프됐습니다"

head_ "docs 워킹트리를 건드리지 않는다"
D="$HOME/Projects/HeyMoa/docs"
if [ -d "$D" ]; then
  b1="$(git -C "$D" branch --show-current)"; s1="$(git -C "$D" status --porcelain | wc -l)"
  "$S/docs-read.sh" --spec APP-120 >/dev/null 2>&1
  "$S/docs-read.sh" --sha architecture/ >/dev/null 2>&1
  b2="$(git -C "$D" branch --show-current)"; s2="$(git -C "$D" status --porcelain | wc -l)"
  [ "$b1" = "$b2" ] && ok "브랜치 그대로 ($b1)" || bad "브랜치가 $b1 → $b2 로 바뀌었습니다"
  [ "$s1" = "$s2" ] && ok "워킹트리 그대로"     || bad "워킹트리가 더러워졌습니다"
fi

head_ "게이트 종료 코드"
# writing-a-plan 은 "spec 이 없다(5)"를 보고 멈춥니다. 다른 코드로 나오면 게이트가
# 오류를 감지하지 못합니다. `$( )` 안의 die가 서브셸만 종료하기 때문입니다.
_rc() { "$S/docs-read.sh" "$@" >/dev/null 2>&1; printf '%s' "$?"; }
[ "$(_rc --spec APP-999999)" = 5 ] && ok "없는 spec → 5" || bad "없는 spec 이 5가 아닙니다"
[ "$(_rc --prd PRO-999)"     = 5 ] && ok "없는 PRD → 5"  || bad "없는 PRD 가 5가 아닙니다"
[ "$(_rc --cat no/such.md)"  = 5 ] && ok "없는 파일 → 5" || bad "없는 파일이 5가 아닙니다"
[ "$(_rc --spec APP-120)"    = 0 ] && ok "있는 spec → 0" || bad "있는 spec 이 0이 아닙니다"
sp="$($S/docs-read.sh --spec-path APP-110 2>/dev/null)"
case "$sp" in */APP-110/spec.md) ok "보조 문서보다 spec.md를 정본으로 선택" ;;
  *) bad "APP-110 spec 정본을 잘못 골랐습니다: $sp" ;;
esac
[ "$(_rc --ref origin/main --spec APP-120)" = 0 ] \
  && ok "명시한 ref에서 spec을 읽음" || bad "--ref 읽기가 실패했습니다"

head_ "경로별 ref 가 갈린다"
r1="$("$S/docs-read.sh" --sha 2>&1 >/dev/null | head -1)"
r2="$("$S/docs-read.sh" --sha architecture/ 2>&1 >/dev/null | head -1)"
[ "$r1" != "$r2" ] && ok "기본='$r1' / architecture='$r2'" \
  || printf '  ·  둘이 같습니다 — refs 가 비었거나 머지된 뒤라면 정상입니다\n'

head_ "에이전트별 저장 키"
kt="$(mktemp -d)"
key_of() {
  env -u MOA_WORKFLOW_KEY -u CLAUDE_CODE_SESSION_ID -u CODEX_SESSION_ID \
    "$@" MOA_WORKFLOW_DIR="$kt/workflow" "$S/transition.sh" status | head -1
}
key_claude_a="$(key_of CLAUDE_CODE_SESSION_ID=sess-aaa)"
key_claude_b="$(key_of CLAUDE_CODE_SESSION_ID=sess-bbb)"
[ "$key_claude_a" != "$key_claude_b" ] \
  && ok "같은 cwd 라도 Claude 세션이 다르면 저장 키가 갈린다" \
  || bad "같은 cwd 의 두 Claude 세션이 같은 저장 키를 씁니다"
key_codex_c="$(key_of CODEX_SESSION_ID=sess-ccc)"
key_codex_d="$(key_of CODEX_SESSION_ID=sess-ddd)"
[ "$key_codex_c" != "$key_codex_d" ] \
  && ok "같은 cwd 라도 Codex 세션이 다르면 저장 키가 갈린다" \
  || bad "같은 cwd 의 두 Codex 세션이 같은 저장 키를 씁니다"
key_injected="$(key_of MOA_WORKFLOW_KEY=injected CLAUDE_CODE_SESSION_ID=sess-aaa)"
case "$key_injected" in
  *injected*) ok "MOA_WORKFLOW_KEY 가 세션 env 보다 우선한다" ;;
  *) bad "MOA_WORKFLOW_KEY 주입이 무시됩니다" ;;
esac

# Codex 는 CODEX_SESSION_ID 를 프로세스 환경에 넣지 않습니다. 셋 다 비면 예전에는
# 모든 세션이 cwd 해시 하나를 공유해 서로의 session.json 을 덮어썼습니다.
key_bare="$(key_of)"
case "$key_bare" in
  *cwd-*) ok "환경변수가 전부 없으면 cwd 키로 떨어진다" ;;
  *) bad "환경변수가 없을 때 키가 cwd 기반이 아닙니다: $key_bare" ;;
esac
rm -rf "$kt"

head_ "계측"
mt="$(mktemp -d)"
test_home="$mt/home"
claude_transcript="$test_home/claude.jsonl"
claude_cwd="$test_home/docs-worktree"
mkdir -p "$claude_cwd"
: >"$claude_transcript"
mkdir -p "$mt/workflow"
# migrate_measurements_once 는 interval_id 가 이미 첫 열인 형식만 읽습니다 — Task 1 이후
# 배포된 저장소는 매 실행마다 이 형식으로 이미 올라와 있다고 가정합니다. interval_id 가
# "-" 인 옛 행은 이관 시 새 hex ID 를 받습니다.
printf '%b\n' \
  'interval_id\truntime\tsession\tstate\tscope\tstarted_at\tended_at\tseconds\tinput\toutput\tcached\tcache_write' \
  '-\tcodex\told\timplementation\tOLD\t2026-08-18T00:00:00Z\t2026-08-18T00:00:01Z\t1\t1\t1\t0\t0' \
  >"$mt/workflow/measurements.tsv"
base_ctx="$(jq -nc --arg path "$claude_transcript" --arg cwd "$claude_cwd" \
  '{hook_event_name:"SessionStart",session_id:"claude",transcript_path:$path,cwd:$cwd}' | \
  HOME="$test_home" MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=claude MOA_LAUNCHER_DIR="$mt/bin" \
  "$S/transition.sh" hook-start claude)"
printf '%s' "$base_ctx" | jq -e '
  .hookSpecificOutput.additionalContext |
  contains("transitioning-workflow-state") and contains("다음 단계") and contains("AGENTS.md") and
  contains("moa-transition")
' >/dev/null 2>&1 \
  && ok "SessionStart가 상태 정의 기준을 주입" || bad "상태 정의 기준이 문맥에 없습니다"
if printf '%s' "$base_ctx" | jq -r '.hookSpecificOutput.additionalContext' | grep -Fq "$here"; then
  bad "SessionStart 문맥에 설치 절대경로가 노출됩니다"
else
  ok "SessionStart 문맥은 설치 절대경로를 노출하지 않음"
fi
HOME="$test_home" MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=claude "$mt/bin/moa-transition" status >/dev/null 2>&1 \
  && ok "사용자 공통 workflow 진입점을 등록" || bad "moa-transition 진입점을 실행할 수 없습니다"
launchers_ok=true
for launcher in moa-docs-commit moa-docs-read moa-merge-worktree moa-repo-context moa-transition; do
  [ -x "$mt/bin/$launcher" ] || launchers_ok=false
done
[ "$launchers_ok" = true ] \
  && ok "공용 스크립트를 사용자 공통 진입점으로 등록" || bad "공용 스크립트 진입점이 빠졌습니다"
[ -r "$mt/moa/rules/writing-style.md" ] \
  && ok "플러그인 리소스를 사용자 공통 경로로 등록" || bad "플러그인 리소스 공통 경로가 없습니다"
if jq -e --arg home "$test_home" '
  .transcriptPath == "$HOME/claude.jsonl" and .cwd == "$HOME/docs-worktree" and
  ([.transcriptPath,.cwd] | all(contains($home) | not))
' "$mt/workflow/claude/session.json" >/dev/null 2>&1; then
  ok "세션에는 사용자 홈 기준 경로만 저장"
else
  bad "세션에 사용자 절대경로가 저장됩니다"
fi
HOME="$test_home" MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=claude \
  "$S/transition.sh" start --state writing-a-prd --scope PRO-TEST >/dev/null
printf '%s\n' \
  '{"message":{"usage":{"input_tokens":10,"output_tokens":2,"cache_read_input_tokens":3}}}' \
  '{"message":{"usage":{"input_tokens":5,"output_tokens":1,"cache_creation_input_tokens":4}}}' \
  >>"$claude_transcript"
HOME="$test_home" MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=claude \
  "$S/transition.sh" start --state writing-project-docs --scope PRO-TEST >/dev/null

# 두 번째 start 가 첫 구간을 닫아 spool 에 interval 행을 하나 남긴 시점입니다.
# hook-end(claude)가 아직 돌지 않아 session 행이 하나뿐이라 last-value 로 읽는
# jq -e 검사가 원하는 행을 정확히 가리킵니다 — hook-end 뒤로 미루면 ended_at 만
# 실린 행이 뒤에 붙어 이 검사들이 엉뚱한 이유로 실패합니다.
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
jq -e 'select(.table == "interval") | .row.outcome | . == "transitioned" or . == "session-ended"' \
  "$sp" >/dev/null 2>&1 \
  && ok "구간에 outcome 이 실린다" || bad "outcome 이 없습니다"
jq -e 'select(.table == "interval") | .row.seq | type == "number"' "$sp" >/dev/null 2>&1 \
  && ok "구간에 seq 가 실린다" || bad "seq 가 없습니다"
jq -e 'select(.table == "interval") | .row
  | (.enrichment | type == "string")
    and (.denials | type == "number") and (.hook_errors | type == "number")' \
  "$sp" >/dev/null 2>&1 \
  && ok "구간에 transcript 부가 추출 상태가 실린다" \
  || bad "구간에 transcript 부가 추출 필드가 없습니다"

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

head_ "HTTP 상태에 따라 spool 을 다르게 처리한다"
# curl 은 HTTP 400 에도 exit 0 으로 끝납니다. 상태 코드를 안 보면 거절된 배치가
# sent.jsonl 로 넘어가 영구 유실됩니다. 이 검사가 그 회귀를 잡습니다.
stub_bin="$mt/stubbin"; mkdir -p "$stub_bin"
make_curl_stub() {
  printf '%s' "${2:-stub body}" >"$stub_bin/body.txt"
  cat >"$stub_bin/curl" <<STUB
#!/usr/bin/env bash
# -o <file> 로 지정된 본문 파일에 응답을 쓰고 -w 형식 대신 코드를 그대로 냅니다.
out=""
while [ \$# -gt 0 ]; do
  case "\$1" in -o) out="\$2"; shift ;; esac
  shift
done
cat >/dev/null
[ -z "\$out" ] || cat "$stub_bin/body.txt" >"\$out"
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

# 마이그레이션 전에는 새 컬럼 때문에 PostgREST 가 PGRST204 로 400 을 냅니다. 잘못된 행이
# 아니라 배포 순서 문제이므로 격리하면 flush 한 번에 행이 영구히 갇힙니다.
dsc="$mt/http400-schema"; seed_spool "$dsc"
make_curl_stub 400 '{"code":"PGRST204","message":"Could not find the active_seconds column of interval in the schema cache"}'
run_push "$dsc"
[ -s "$dsc/spool.jsonl" ] \
  && ok "스키마 캐시 4xx 는 spool 에 남아 마이그레이션 뒤 복구된다" \
  || bad "마이그레이션 전 4xx 가 spool 에서 행을 지웠습니다"
[ ! -s "$dsc/rejected.jsonl" ] \
  && ok "스키마 캐시 4xx 는 격리하지 않는다" \
  || bad "복구 가능한 4xx 가 rejected.jsonl 로 격리됐습니다"
[ ! -s "$dsc/sent.jsonl" ] \
  && ok "스키마 캐시 4xx 는 sent.jsonl 로 가지 않는다" \
  || bad "거절된 행이 sent.jsonl 로 넘어갔습니다"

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

head_ "전송 실패에도 상태 전환이 된다"
MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=push \
  MOA_SUPABASE_URL="http://127.0.0.1:1" MOA_SUPABASE_KEY=dummy \
  "$S/transition.sh" start --state writing-a-plan --scope APP-1 >/dev/null 2>&1 \
  && ok "전송 대상이 죽어 있어도 start 가 성공한다" \
  || bad "전송 실패가 상태 전환을 막습니다"

printf '%s\n' \
  '{"message":{"usage":{"input_tokens":2,"output_tokens":1}}}' \
  >>"$claude_transcript"
jq -nc --arg path "$claude_transcript" \
  '{hook_event_name:"SessionEnd",session_id:"claude",transcript_path:$path}' | \
  HOME="$test_home" MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=claude "$S/transition.sh" hook-end claude

head_ "upsert 행 병합"
session_rows="$(MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"; spool_rows session')"
printf '%s' "$session_rows" | jq -e '
  length == ([.[].session_id] | unique | length)
  and (map(select(.session_id == "claude")) | length == 1)' >/dev/null 2>&1 \
  && ok "같은 session_id 는 전송 전에 한 행으로 합친다" \
  || bad "같은 session_id 가 한 upsert 배치에 중복됩니다"
printf '%s' "$session_rows" | jq -e '
  map(select(.session_id == "claude"))[0]
  | (.actor | type == "string") and (.started_at | type == "string")
    and (.ended_at | type == "string")' >/dev/null 2>&1 \
  && ok "session 종료 행이 시작 메타데이터를 보존한다" \
  || bad "session 종료 행이 시작 메타데이터를 잃습니다"
[ "$(grep -c '^create policy anon_select_' "$here/db/schema.sql")" = 4 ] \
  && [ "$(grep -c '^create policy anon_update_' "$here/db/schema.sql")" = 4 ] \
  && ok "upsert 에 필요한 SELECT·UPDATE 정책이 있다" \
  || bad "upsert 에 필요한 SELECT·UPDATE 정책이 없습니다"

head_ "서브에이전트 구간"
sub_dir="$mt/subagent-workflow"
MOA_WORKFLOW_DIR="$sub_dir" MOA_WORKFLOW_KEY=sub \
  "$S/transition.sh" start --state writing-a-plan --scope APP-9 >/dev/null 2>&1
jq -nc '{hook_event_name:"SubagentStart",agent_id:"ag-1",agent_type:"worker",
         session_id:"s-1",turn_id:"t-1",cwd:"/tmp",transcript_path:null,
         model:"test-model",permission_mode:"default"}' \
  | MOA_WORKFLOW_DIR="$sub_dir" MOA_WORKFLOW_KEY=sub \
    "$S/transition.sh" hook-subagent-start codex >/dev/null 2>&1
jq -nc '{hook_event_name:"SubagentStop",agent_id:"ag-1",agent_type:"worker",
         session_id:"s-1",turn_id:"t-1",cwd:"/tmp",transcript_path:null,
         agent_transcript_path:null,last_assistant_message:"done",stop_hook_active:false,
         model:"test-model",permission_mode:"default"}' \
  | MOA_WORKFLOW_DIR="$sub_dir" MOA_WORKFLOW_KEY=sub \
    "$S/transition.sh" hook-subagent-stop codex >/dev/null 2>&1
jq -e 'select(.table == "interval_subagent") | .row
  | select(.agent_id == "ag-1" and .agent_type == "worker" and .turn_id == "t-1")' \
  "$sub_dir/spool.jsonl" >/dev/null 2>&1 \
  && ok "서브에이전트 구간이 payload 식별자와 유형을 남긴다" \
  || bad "서브에이전트 구간이 적히지 않았습니다"
jq -e 'select(.table == "interval_subagent") | .row
  | select(.agent_id == "ag-1") | (.interval_id | test("^[0-9a-f]{32}$"))' \
  "$sub_dir/spool.jsonl" >/dev/null 2>&1 \
  && ok "서브에이전트가 부모 interval 에 매달린다" \
  || bad "서브에이전트에 부모 interval_id 가 없습니다"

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
printf '%s\n' "$out" | awk -F'\t' '
  BEGIN {found=0}
  $1=="claude-opus-5" && $2=="high" && $3==1 && $5=="ok" {found=1}
  END {exit !found}' \
  && ok "model·effort·denials 를 뽑고 enrichment 가 ok 다" \
  || bad "부가 추출 결과가 다릅니다: $out"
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
printf '%s\n' "$miss" | awk -F'\t' 'BEGIN {found=0} $5=="failed" {found=1} END {exit !found}' \
  && ok "transcript 가 없으면 enrichment 가 failed 다" \
  || bad "없는 transcript 에서 failed 로 표시되지 않았습니다: $miss"
codex_out="$(MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"
  enrich_interval codex "'"$et"'/tx.jsonl" 2026-08-24T00:00:00Z 2026-08-24T00:00:10Z')"
printf '%s\n' "$codex_out" | awk -F'\t' '
  BEGIN {found=0} $5=="none" || $5=="partial" {found=1} END {exit !found}' \
  && ok "Codex 는 none 또는 partial 로 구분된다" \
  || bad "Codex 판정이 잘못됐습니다: $codex_out"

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
# Codex transcript 도 최상위 .timestamp 를 싣습니다. runtime 으로 막으면 Codex 구간이
# 전부 active_seconds NULL 이 되어 집계에서 통째로 빠졌습니다.
as_codex="$(MOA_WORKFLOW_DIR="$mt/workflow" bash -c '
  store="'"$mt"'/workflow"; . "'"$S"'/telemetry.sh"
  active_seconds_for codex "'"$et"'/tx.jsonl" 2026-08-24T00:00:00Z 2026-08-24T00:00:10Z')"
[ "$as_codex" = 3 ] \
  && ok "Codex 구간도 실작업 시간을 잰다" \
  || bad "Codex 구간의 실작업 시간이 비었습니다: '$as_codex'"

# stale 은 "벽시계가 길다"가 아니라 "벽시계가 길고 잰 실작업이 그 절반에 못 미친다"입니다.
# 읽히는 transcript 로 짧은 실작업을 만들어 그 분기를 지나갑니다.
st="$mt/stale-test"; mkdir -p "$st"
printf '%s\n' \
  '{"timestamp":"2026-08-24T00:00:00.000Z","message":{"model":"m","usage":{"input_tokens":1,"output_tokens":1}}}' \
  '{"timestamp":"2026-08-24T00:00:07.000Z","message":{"model":"m","usage":{"input_tokens":2,"output_tokens":2}}}' \
  >"$st/tx.jsonl"
jq -nc --arg p "$st/tx.jsonl" \
  '{hook_event_name:"SessionStart",session_id:"stale",transcript_path:$p}' \
  | MOA_WORKFLOW_DIR="$st" MOA_WORKFLOW_KEY=stale MOA_LAUNCHER_DIR="$mt/bin" MOA_INSTALL_ROOT="$mt" \
    "$S/transition.sh" hook-start claude >/dev/null 2>&1
MOA_WORKFLOW_DIR="$st" MOA_WORKFLOW_KEY=stale \
  "$S/transition.sh" start --state implementing --scope S-1 >/dev/null 2>&1
# 시작 시각을 과거로 돌려 벽시계만 긴 구간을 만듭니다. transcript 의 turn 이 창에 들어오도록
# startedAt 도 같이 과거로 돌립니다.
jq --argjson e "$(( $(date +%s) - 90000 ))" \
  '.startedAtEpoch = $e | .startedAt = "2026-08-24T00:00:00Z"' \
  "$st/stale/active.json" >"$st/stale/active.tmp" && mv "$st/stale/active.tmp" "$st/stale/active.json"
MOA_WORKFLOW_DIR="$st" MOA_WORKFLOW_KEY=stale \
  "$S/transition.sh" start --state testing --scope S-1 >/dev/null 2>&1
jq -e 'select(.table == "interval") | .row
  | select(.state == "implementing") | .outcome == "stale" and .active_seconds == 7' \
  "$st/spool.jsonl" >/dev/null 2>&1 \
  && ok "벽시계가 길고 잰 실작업이 그 절반에 못 미치면 stale 이다" \
  || bad "잰 방치 구간이 stale 로 표시되지 않거나 active_seconds 가 7 이 아닙니다"

# 못 쟀다는 것은 방치의 증거가 아닙니다. 예전에는 실작업을 못 잰 구간을 전부 stale 로
# 재분류해 Codex 구간이 집계 쿼리에서 통째로 빠졌습니다.
nst="$mt/stale-unmeasured"; mkdir -p "$nst"
jq -nc '{hook_event_name:"SessionStart",session_id:"nostale",transcript_path:"-"}' \
  | MOA_WORKFLOW_DIR="$nst" MOA_WORKFLOW_KEY=nostale MOA_LAUNCHER_DIR="$mt/bin" MOA_INSTALL_ROOT="$mt" \
    "$S/transition.sh" hook-start claude >/dev/null 2>&1
MOA_WORKFLOW_DIR="$nst" MOA_WORKFLOW_KEY=nostale \
  "$S/transition.sh" start --state implementing --scope S-2 >/dev/null 2>&1
jq --argjson e "$(( $(date +%s) - 90000 ))" '.startedAtEpoch = $e' \
  "$nst/nostale/active.json" >"$nst/nostale/active.tmp" \
  && mv "$nst/nostale/active.tmp" "$nst/nostale/active.json"
MOA_WORKFLOW_DIR="$nst" MOA_WORKFLOW_KEY=nostale \
  "$S/transition.sh" start --state testing --scope S-2 >/dev/null 2>&1
jq -e 'select(.table == "interval") | .row
  | select(.state == "implementing")
  | .active_seconds == null and .outcome == "transitioned"' \
  "$nst/spool.jsonl" >/dev/null 2>&1 \
  && ok "실작업을 못 잰 구간은 벽시계가 길어도 stale 이 아니다" \
  || bad "못 잰 구간이 stale 로 재분류됩니다"

jq -e 'select(.table == "session") | .row.ended_at | type == "string"' "$sp" >/dev/null 2>&1 \
  && ok "hook-end 가 session 을 닫는다" \
  || bad "session 이 닫히지 않았습니다"
jq -e --slurpfile _ /dev/null '
  select(.table == "interval") | .row
  | select(.session_id == "claude" and .state == "writing-a-prd" and .scope == "PRO-TEST")
  | select(.input == 15 and .output == 3 and .cached == 3 and .cache_write == 4)
  | select(.interval_id | test("^[0-9a-f]{32}$"))' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "다음 상태 전환이 이전 Claude 구간을 저장" || bad "Claude 상태 전환이 어긋납니다"
jq -e --slurpfile _ /dev/null '
  select(.table == "interval") | .row
  | select(.session_id == "claude" and .state == "writing-project-docs" and .scope == "PRO-TEST")
  | select(.input == 2 and .output == 1 and .cached == 0 and .cache_write == 0)
  | select(.interval_id | test("^[0-9a-f]{32}$"))' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "Claude 세션 종료가 마지막 구간을 저장" || bad "Claude 마지막 구간이 어긋납니다"
jq -e --slurpfile _ /dev/null '
  select(.table == "interval") | .row
  | select(.session_id == "old" and (.interval_id | test("^[0-9a-f]{32}$")))' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && [ -r "$mt/workflow/measurements.tsv.migrated" ] \
  && ok "기존 계측을 보존하고 interval ID·worktree 경로 열을 추가" \
  || bad "계측 interval ID·worktree 경로가 없거나 이전 행을 잃었습니다"
mkdir -p "$mt/current-workflow" "$mt/current-bin"
printf '%b\n' \
  'interval_id\truntime\tsession\tstate\tscope\tstarted_at\tended_at\tseconds\tinput\toutput\tcached\tcache_write\tcwd' \
  '-\tcodex\tcurrent\ttesting\tAPP-OLD\t2026-08-18T00:00:00Z\t2026-08-18T00:00:01Z\t1\t1\t1\t0\t0\t/tmp/old-worktree' \
  >"$mt/current-workflow/measurements.tsv"
jq -nc '{hook_event_name:"SessionStart",session_id:"current",transcript_path:"-"}' | \
  MOA_WORKFLOW_DIR="$mt/current-workflow" MOA_WORKFLOW_KEY=current MOA_LAUNCHER_DIR="$mt/current-bin" \
  "$S/transition.sh" hook-start claude >/dev/null
jq -e --slurpfile _ /dev/null '
  select(.table == "interval") | .row
  | select(.session_id == "current" and (.interval_id | test("^[0-9a-f]{32}$")))' \
  "$mt/current-workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "현재 12열 계측을 interval ID 형식으로 변환" || bad "현재 12열 계측 변환이 어긋납니다"
jq -es '
  [.[] | select(.table == "interval") | .row | select(.session_id == "claude") | .interval_id]
  | length == 2 and (unique | length == 2)' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "상태 전이마다 다른 interval ID 생성" || bad "interval ID가 없거나 중복됐습니다"

codex_transcript="$mt/codex.jsonl"
printf '%s\n' \
  '{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":10,"cached_input_tokens":3,"cache_write_input_tokens":0,"output_tokens":2}}}}' \
  >"$codex_transcript"
jq -nc --arg path "$codex_transcript" --arg cwd "$claude_cwd" \
  '{hook_event_name:"SessionStart",session_id:"codex",transcript_path:$path,cwd:$cwd}' | \
  HOME="$test_home" MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=codex MOA_LAUNCHER_DIR="$mt/bin" "$S/transition.sh" hook-start codex >/dev/null
HOME="$test_home" MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=codex \
  "$S/transition.sh" start --state implementation --scope APP-TEST >/dev/null
printf '%s\n' \
  '{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":25,"cached_input_tokens":8,"cache_write_input_tokens":1,"output_tokens":7}}}}' \
  >>"$codex_transcript"
jq -nc --arg path "$codex_transcript" \
  '{hook_event_name:"SessionEnd",session_id:"codex",transcript_path:$path}' | \
  HOME="$test_home" MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=codex "$S/transition.sh" hook-end codex
jq -e --slurpfile _ /dev/null '
  select(.table == "interval") | .row
  | select(.session_id == "codex" and .state == "implementation" and .scope == "APP-TEST")
  | select(.input == 15 and .output == 5 and .cached == 5 and .cache_write == 1)' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "Codex 상태 계측 한 행 저장" || bad "Codex 상태 계측이 어긋납니다"
MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=codex \
  "$S/transition.sh" metrics | grep -q implementation \
  && ok "저장된 상태 계측 조회" || bad "상태 계측 조회가 실패했습니다"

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
jq -e 'select(.table == "session") | .row
  | select(.session_id == "01a0bbbb-0000-7000-8000-000000000002")
  | .workflow_key == "01a0bbbb-0000-7000-8000-000000000002"' \
  "$pt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "spool 의 session 행 workflow_key 가 해석된 디렉터리 키와 같다" \
  || bad "session 행 workflow_key 가 payload 의 session_id 와 다릅니다"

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

# 옛 스키마 active.json 이 남아 있으면 close_active 가 "null: unbound variable" 로 죽어
# SessionStart hook 전체가 실패했다.
head_ "옛 스키마 상태 파일"
mkdir -p "$mt/workflow/legacy"
printf '%s\n' '{"version":1,"status":"working","skill":"writing-a-prd","scope":"PRO-1","startedAt":"2026-08-18T10:33:09Z"}' \
  >"$mt/workflow/legacy/active.json"
legacy_ctx="$(jq -nc '{hook_event_name:"SessionStart",session_id:"legacy",transcript_path:"-"}' | \
  MOA_WORKFLOW_DIR="$mt/workflow" MOA_WORKFLOW_KEY=legacy \
  MOA_LAUNCHER_DIR="$mt/bin" MOA_INSTALL_ROOT="$mt" \
  "$S/transition.sh" hook-start claude 2>/dev/null)"
printf '%s' "$legacy_ctx" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' >/dev/null 2>&1 \
  && ok "옛 상태 파일이 있어도 SessionStart 가 성공" || bad "옛 상태 파일에서 SessionStart 가 죽습니다"
jq -e '.status == "closed" and .closedReason == "legacy-schema"' \
  "$mt/workflow/legacy/active.json" >/dev/null 2>&1 \
  && ok "옛 상태 파일을 계측 없이 닫음" || bad "옛 상태 파일을 닫지 못했습니다"
jq -e --slurpfile _ /dev/null '
  select(.table == "interval") | .row | select(.session_id == "legacy")' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && bad "옛 상태 파일이 계측에 섞였습니다" || ok "옛 상태 파일이 계측을 오염시키지 않음"

# interval 행에는 cwd 열이 없습니다 — 클론 경로는 사람마다 달라 집계 키가 못 됩니다.
# session 행의 repo·branch 가 그 자리를 대신합니다.
jq -e 'select(.table == "session") | .row
  | has("repo") and has("branch")
    and (.repo == null or (.repo | type == "string" and . != ""))
    and (.branch == null or (.branch | type == "string" and . != ""))' \
  "$mt/workflow/spool.jsonl" >/dev/null 2>&1 \
  && ok "session 행이 repo·branch 로 작업 위치를 남기거나 NULL 이다" \
  || bad "session 행의 repo·branch 에 빈 문자열이 실립니다"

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

# @tsv 는 JSON null 을 빈 칸으로 냅니다. 자리표시자가 없으면 column 이 인접 구분자를 접어
# started_at 이 input 칸으로 밀리고 sort 키도 엉뚱한 열을 가리켰습니다.
metrics_out="$(MOA_WORKFLOW_DIR="$ut" MOA_WORKFLOW_KEY=nousage "$S/transition.sh" metrics 2>/dev/null)"
printf '%s\n' "$metrics_out" \
  | awk 'NF && (NF != 8 || $NF !~ /^20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]T/) {exit 1}' \
  && ok "토큰이 NULL 이어도 metrics 의 열이 밀리지 않는다" \
  || bad "metrics 열이 밀렸습니다: $metrics_out"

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

# transcript 는 읽히는데 token_count 이벤트가 없으면 "안 썼다"가 아니라 "못 쟀다"입니다.
# 예전에는 0 을 내서 그 구간이 measured zero 로 codex-total 에 실렸습니다.
cxn="$mt/codex-notoken"; mkdir -p "$cxn"
printf '%s\n' '{"type":"event_msg","payload":{"type":"agent_message","message":"토큰 이벤트 없음"}}' \
  >"$cxn/tx.jsonl"
jq -nc --arg p "$cxn/tx.jsonl" \
  '{hook_event_name:"SessionStart",session_id:"cxnone",transcript_path:$p}' \
  | MOA_WORKFLOW_DIR="$cxn" MOA_WORKFLOW_KEY=cxnone MOA_LAUNCHER_DIR="$mt/bin" MOA_INSTALL_ROOT="$mt" \
    "$S/transition.sh" hook-start codex >/dev/null 2>&1
MOA_WORKFLOW_DIR="$cxn" MOA_WORKFLOW_KEY=cxnone \
  "$S/transition.sh" start --state implementing --scope X-1 >/dev/null 2>&1
MOA_WORKFLOW_DIR="$cxn" MOA_WORKFLOW_KEY=cxnone \
  "$S/transition.sh" start --state testing --scope X-1 >/dev/null 2>&1
jq -e 'select(.table == "interval") | .row
  | select(.state == "implementing")
  | .usage_source == "unreadable" and .input == null and .output == null' \
  "$cxn/spool.jsonl" >/dev/null 2>&1 \
  && ok "token_count 가 없는 Codex transcript 는 unreadable 이다" \
  || bad "선택자가 못 맞춘 Codex 구간이 측정된 0 으로 기록됩니다"

head_ "빈 작업 위치는 NULL 이다"
nt="$mt/nullrepo"; mkdir -p "$nt"
jq -nc '{hook_event_name:"SessionStart",session_id:"nullrepo",transcript_path:"-",cwd:"/"}' \
  | ( cd / && MOA_WORKFLOW_DIR="$nt" MOA_WORKFLOW_KEY=nullrepo MOA_LAUNCHER_DIR="$mt/bin" \
      "$S/transition.sh" hook-start claude >/dev/null 2>&1 )
jq -e 'select(.table == "session") | .row
  | has("repo") and has("branch")
    and (.repo == null or (.repo | type == "string" and . != ""))
    and (.branch == null or (.branch | type == "string" and . != ""))' \
  "$nt/spool.jsonl" >/dev/null 2>&1 \
  && ok "repo·branch 는 값이 있거나 NULL 이다" \
  || bad "repo·branch 에 빈 문자열이 실립니다"

head_ "state 어휘"
ct="$mt/canon"; mkdir -p "$ct"
jq -nc '{hook_event_name:"SessionStart",session_id:"canon",transcript_path:"-"}' \
  | MOA_WORKFLOW_DIR="$ct" MOA_WORKFLOW_KEY=canon MOA_LAUNCHER_DIR="$mt/bin" \
    "$S/transition.sh" hook-start claude >/dev/null 2>&1
for s in implement made-up-state writing-an-issue; do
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
  | select(.state == "writing-an-issue")
  | .state_canonical == "writing-an-issue"' "$ct/spool.jsonl" >/dev/null 2>&1 \
  && ok "writing-an-issue 는 canonical 이라 자기 자신으로 매핑된다" \
  || bad "writing-an-issue 가 canonical 로 인식되지 않습니다"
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

rm -rf "$mt"

head_ "스위트 격리"
[ "$real_home_before" = "$(real_home_fingerprint)" ] \
  && ok "스위트가 실제 \$HOME/.heymoa 를 건드리지 않는다" \
  || bad "스위트가 실제 \$HOME/.heymoa 의 launcher 나 moa 링크를 덮어썼습니다"

printf '\n'
[ $fail -eq 0 ] && { printf '전부 통과했습니다.\n'; exit 0; }
printf '실패한 것이 있습니다.\n'; exit 1
