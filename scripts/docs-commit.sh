#!/usr/bin/env bash
# docs 레포에 문서 PR을 엽니다. **공유 체크아웃을 절대 건드리지 않습니다.**
#
#   docs-commit.sh --prepare --branch docs/app-123/tool-approval
#   ...스킬이 Write 도구로 $MOA_DOCS_WT 아래에 파일을 씁니다...
#   docs-commit.sh --checkpoint --branch docs/app-123/tool-approval \
#                  --title "[APP-123] spec 초안"
#   docs-commit.sh --finish --branch docs/app-123/tool-approval \
#                  --title "[APP-123] 도구 승인 UX" [--body-file f] [--dry-run]
#   docs-commit.sh --abort --branch docs/app-123/tool-approval
#
# 왜 worktree 인가 — docs 워킹트리는 남의 브랜치에 체크아웃돼 있을 수 있고,
# 사람이 그 창에서 편집 중일 수 있습니다. "checkout 하지 마"라고 문장으로
# 적는 것과, 아예 다른 디렉터리에서 일해서 **건드릴 수가 없게** 만드는 것은
# 다릅니다. 이건 후자입니다.
#
# 왜 파일을 스크립트가 안 쓰나 — 한글·백틱·`$` 가 섞인 150줄을 셸 heredoc 으로
# 통과시키면 반드시 깨집니다. 파일은 Write 도구가 쓰고, 스크립트는 git 만 합니다.
#
# 종료 코드: 0 정상 · 2 준비 안 됨 · 4 docs 없음 · 6 쓰기 경계 위반 · 7 git 실패

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
registry="$here/registry/repos.json"
cache="${XDG_CACHE_HOME:-$HOME/.cache}/heymoa-harness/worktrees"

die() { printf '%s\n' "$2" >&2; exit "$1"; }
note() { printf '%s\n' "$*" >&2; }

command -v jq >/dev/null 2>&1 || die 2 "jq 가 필요합니다."

DOCS="$("$here/scripts/repo-context.sh" MOA_DOCS_ROOT 2>/dev/null)"
[ -n "$DOCS" ] || die 4 "docs 레포를 못 찾았습니다."
DOCS_GITHUB="$(jq -r '.docs.github' "$registry")"
BASE_REF="$(jq -r '.docs.defaultRef' "$registry")"

mode="" branch="" title="" body_file="" dry=0
while [ $# -gt 0 ]; do
  case "$1" in
    --prepare|--checkpoint|--finish|--abort) mode="${1#--}" ;;
    --branch)    branch="${2:?}"; shift ;;
    --title)     title="${2:?}"; shift ;;
    --body-file) body_file="${2:?}"; shift ;;
    --dry-run)   dry=1 ;;
    *) die 2 "모르는 인자: $1" ;;
  esac
  shift
done
[ -n "$mode" ]   || die 2 "--prepare / --checkpoint / --finish / --abort 중 하나가 필요합니다."
[ -n "$branch" ] || die 2 "--branch 가 필요합니다."

# 브랜치 이름을 그대로 디렉터리로 쓰면 슬래시가 중첩 폴더가 됩니다
slug="${branch//\//-}"
WT="$cache/$slug"

stage_allowed() {
  git -C "$WT" add -A || die 7 "add 에 실패했습니다."

  # core.quotepath=false 가 없으면 한글 경로가 이스케이프되어 경계 안의 파일도
  # 경계 밖으로 판정됩니다.
  staged="$(git -C "$WT" -c core.quotepath=false diff --cached --name-only)"
  [ -n "$staged" ] || die 7 "바뀐 것이 없습니다. 파일을 $WT 아래에 썼는지 보세요."

  allowed="$(jq -r '.docs.writablePrefixes[]' "$registry")"
  outside=""
  while IFS= read -r f; do
    ok=0
    while IFS= read -r p; do
      case "$f" in "$p"*) ok=1; break ;; esac
    done <<<"$allowed"
    [ $ok -eq 1 ] || outside+="  $f"$'\n'
  done <<<"$staged"

  if [ -n "$outside" ]; then
    git -C "$WT" reset --quiet
    die 6 "쓰기 경계를 벗어난 파일이 있습니다. 이 하네스는 docs 에서 다음만 씁니다:
$(printf '  %s\n' "$allowed" | sed 's/^  $//')
경계 밖:
$outside
정본을 고쳐야 하면 사람이 별도 PR 로 합니다."
  fi

  note "── 커밋할 파일 ──"
  while IFS= read -r f; do note "  $f"; done <<<"$staged"
}

case "$mode" in

prepare)
  git -C "$DOCS" fetch origin --quiet --prune || die 7 "fetch 에 실패했습니다."

  if [ -d "$WT" ]; then
    # 남은 worktree를 검증 없이 재사용하면 지난 회차의 파일이 이번 PR에 섞입니다
    dirty="$(git -C "$WT" status --porcelain 2>/dev/null)"
    [ -z "$dirty" ] || die 7 "워크트리에 지난 회차가 남아 있습니다: $WT
$dirty
살펴본 뒤 --abort 로 지우고 다시 시작하세요."
    note "기존 워크트리를 재사용합니다: $WT"
  else
    mkdir -p "$cache"
    git -C "$DOCS" worktree add -b "$branch" "$WT" "$BASE_REF" --quiet \
      || git -C "$DOCS" worktree add "$WT" "$branch" --quiet \
      || die 7 "워크트리를 못 팠습니다: $WT"
  fi

  printf 'MOA_DOCS_WT=%s\n'   "$WT"
  printf 'MOA_DOCS_BRANCH=%s\n' "$branch"
  printf 'MOA_DOCS_BASE=%s\n'  "$(git -C "$DOCS" rev-parse --short "$BASE_REF")"
  ;;

abort)
  [ -d "$WT" ] || { note "지울 워크트리가 없습니다: $WT"; exit 0; }
  git -C "$DOCS" worktree remove --force "$WT" 2>/dev/null \
    || die 7 "워크트리를 못 지웠습니다: $WT"
  git -C "$DOCS" branch -D "$branch" 2>/dev/null
  note "지웠습니다: $WT"
  ;;

checkpoint)
  [ -d "$WT" ] || die 7 "워크트리가 없습니다. --prepare 를 먼저 하세요: $WT"
  [ -n "$title" ] || die 2 "--title 이 필요합니다."
  stage_allowed
  git -C "$WT" commit --quiet -m "$title" || die 7 "checkpoint 커밋에 실패했습니다."
  printf 'MOA_DOCS_WT=%s\n' "$WT"
  printf 'MOA_DOCS_BRANCH=%s\n' "$branch"
  printf 'MOA_DOCS_CHECKPOINT=%s\n' "$(git -C "$WT" rev-parse --short HEAD)"
  ;;

finish)
  [ -d "$WT" ] || die 7 "워크트리가 없습니다. --prepare 를 먼저 하세요: $WT"
  [ -n "$title" ] || die 2 "--title 이 필요합니다."

  stage_allowed

  if [ $dry -eq 1 ]; then
    note "--dry-run 이라 여기서 멈춥니다. 워크트리는 그대로 둡니다: $WT"
    exit 0
  fi

  git -C "$WT" commit --quiet -m "$title" || die 7 "commit 에 실패했습니다."

  # 그새 남이 밀었을 수 있습니다
  git -C "$DOCS" fetch origin --quiet --prune || die 7 "fetch 에 실패했습니다."
  git -C "$WT" rebase "$BASE_REF" --quiet \
    || die 7 "rebase 에 실패했습니다. $WT 에서 직접 풀고 다시 --finish 하세요."

  git -C "$WT" push -u origin "$branch" --quiet \
    || die 7 "push 에 실패했습니다. 워크트리를 남겨 둡니다: $WT"

  body="$(printf '%s' "${body_file:+$(cat "$body_file")}")"
  url="$(gh pr create -R "$DOCS_GITHUB" --base "${BASE_REF#origin/}" \
        --head "$branch" --title "$title" --body "${body:-$title}" 2>&1)" || {
    note "PR 생성에 실패했습니다:"; note "$url"
    note "브랜치는 올라갔습니다. 손으로 PR 을 여세요: $branch"
    exit 7
  }
  printf 'MOA_DOCS_PR=%s\n' "$url"

  git -C "$DOCS" worktree remove --force "$WT" 2>/dev/null && note "워크트리를 정리했습니다."
  ;;
esac
