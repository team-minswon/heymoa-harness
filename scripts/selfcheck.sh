#!/usr/bin/env bash
# 이 하네스가 아직 맞는지 봅니다. 고친 뒤 이걸 돌립니다.
#
# 여기 있는 것은 전부 **한 번씩 실제로 틀렸던 것**입니다. 새 함정을 밟으면
# 고치는 김에 여기에 줄을 더하세요. 그래야 다음에 같은 것을 안 밟습니다.

set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$here/scripts"
fail=0

ok()   { printf '  ✅ %s\n' "$1"; }
bad()  { printf '  ❌ %s\n' "$1"; fail=1; }
head_() { printf '\n%s\n' "$1"; }

head_ "JSON 문법"
for f in .claude-plugin/plugin.json .claude-plugin/marketplace.json registry/repos.json; do
  jq -e . "$here/$f" >/dev/null 2>&1 && ok "$f" || bad "$f 가 깨졌습니다"
done

head_ "셸 문법"
for f in "$S"/*.sh; do
  bash -n "$f" 2>/dev/null && ok "$(basename "$f")" || bad "$(basename "$f") 문법 오류"
done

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
done
[ $fail -eq 0 ] && ok "스킬 프론트매터 $(ls -d "$here"/skills/*/ | wc -l | tr -d ' ')개"
for f in "$here"/commands/*.md; do
  head -1 "$f" | grep -q '^---$' || bad "commands/$(basename "$f") — 프론트매터가 없습니다"
done

head_ "레포 판정"
for r in docs heymoa-server heymoa-web heymoa-ai heymoa-infra heymoa-ontology heymoa-harness; do
  d="$HOME/Projects/HeyMoa/$r"
  [ -d "$d" ] || { printf '  ·  %s 는 클론돼 있지 않습니다\n' "$r"; continue; }
  got="$(cd "$d" && "$S/repo-context.sh" MOA_REPO 2>/dev/null)"
  [ "$got" = "$r" ] && ok "$r" || bad "$r → '$got' 로 잡혔습니다"
done

head_ "모르는 레포는 exit 3 으로 죽는다"
# 조용한 기본값이 잘못된 라벨·브랜치를 만들고 Linear 에 흔적을 남깁니다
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
# 안 붙이면 projects/ 매치가 144 → 1 로 줄어듭니다. 조용히 틀립니다.
n="$("$S/docs-read.sh" --ls projects/ 2>/dev/null | wc -l | tr -d ' ')"
k="$("$S/docs-read.sh" --ls projects/ 2>/dev/null | grep -c '[가-힣]')"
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
# 조용히 안 걸립니다. `$( )` 안의 die 가 서브셸만 죽여서 한 번 그렇게 틀렸습니다.
_rc() { "$S/docs-read.sh" "$@" >/dev/null 2>&1; printf '%s' "$?"; }
[ "$(_rc --spec APP-999999)" = 5 ] && ok "없는 spec → 5" || bad "없는 spec 이 5가 아닙니다"
[ "$(_rc --prd PRO-999)"     = 5 ] && ok "없는 PRD → 5"  || bad "없는 PRD 가 5가 아닙니다"
[ "$(_rc --cat no/such.md)"  = 5 ] && ok "없는 파일 → 5" || bad "없는 파일이 5가 아닙니다"
[ "$(_rc --spec APP-120)"    = 0 ] && ok "있는 spec → 0" || bad "있는 spec 이 0이 아닙니다"

head_ "경로별 ref 가 갈린다"
r1="$("$S/docs-read.sh" --sha 2>&1 >/dev/null | head -1)"
r2="$("$S/docs-read.sh" --sha architecture/ 2>&1 >/dev/null | head -1)"
[ "$r1" != "$r2" ] && ok "기본='$r1' / architecture='$r2'" \
  || printf '  ·  둘이 같습니다 — refs 가 비었거나 머지된 뒤라면 정상입니다\n'

head_ "계측"
# hook 은 무슨 일이 있어도 exit 0 해야 합니다. 기록이 세션을 막으면 안 됩니다.
mt="$(mktemp -d)"
printf '{"hook_event_name":"Stop","session_id":"s","transcript_path":"/tmp/t.jsonl","cwd":"/x"}' \
  | MOA_METRICS_DIR="$mt" "$S/meter.sh"; rc=$?
[ $rc -eq 0 ] && ok "meter.sh 가 exit 0" || bad "meter.sh 가 exit $rc"
[ -s "$mt/runs/"*/agents.tsv ] 2>/dev/null && ok "귀속을 적었다" || bad "agents.tsv 가 비었습니다"
printf 'not json at all' | MOA_METRICS_DIR="$mt" "$S/meter.sh"; rc=$?
[ $rc -eq 0 ] && ok "깨진 입력에도 exit 0" || bad "깨진 입력에 exit $rc"
rm -rf "$mt"

# 이슈를 **줄**이 아니라 **파일** 단위로 붙여야 합니다. 줄마다 gitBranch 를
# 요구했다가 기존 계측의 1/4 이 나온 적이 있습니다.
if [ -r "$HOME/Projects/HeyMoa/heymoa-ai/harness/metrics.tsv" ]; then
  want="$(awk -F'\t' '$1=="APP-69" { print $2, $4, $5, $6, $7, $8 }' \
          "$HOME/Projects/HeyMoa/heymoa-ai/harness/metrics.tsv" | head -1)"
  got="$("$S/metrics.sh" 2>/dev/null | awk '$1=="APP-69" { print $2, $3, $4, $5, $6, $7 }')"
  if [ -n "$want" ]; then
    [ "$want" = "$got" ] && ok "APP-69 이 기존 계측과 일치" \
      || bad "APP-69 이 어긋납니다
      기대: $want
      실제: $got"
  fi
fi

printf '\n'
[ $fail -eq 0 ] && { printf '전부 통과했습니다.\n'; exit 0; }
printf '실패한 것이 있습니다.\n'; exit 1
