#!/usr/bin/env bash
# 현재 worktree에 다른 worktree를 레지스트리 규칙대로 병합합니다.
#
#   merge-worktree.sh <source-worktree>

# APP → PRO: source를 PRO에 rebase, verify, squash commit
# PRO → integration: source를 integration에 rebase, verify, fast-forward

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
context="$here/scripts/repo-context.sh"

die() { printf '%s\n' "$2" >&2; exit "$1"; }

[ $# -eq 1 ] || die 2 "사용법: merge-worktree.sh <source-worktree>"
source_root="$(cd "$1" 2>/dev/null && pwd -P)" \
  || die 2 "source worktree를 찾을 수 없습니다: $1"
target_root="$(git rev-parse --show-toplevel 2>/dev/null)" \
  || die 2 "target worktree 안에서 실행하세요."
target_root="$(cd "$target_root" && pwd -P)"
[ "$source_root" != "$target_root" ] || die 2 "source와 target worktree가 같습니다."

source_common="$(git -C "$source_root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
  || die 2 "source가 Git worktree가 아닙니다: $source_root"
target_common="$(git -C "$target_root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
  || die 2 "target이 Git worktree가 아닙니다: $target_root"
[ "$source_common" = "$target_common" ] || die 2 "서로 다른 Git 저장소는 병합할 수 없습니다."

[ -z "$(git -C "$source_root" status --porcelain)" ] \
  || die 3 "source worktree에 커밋하지 않은 변경이 있습니다: $source_root"
[ -z "$(git -C "$target_root" status --porcelain)" ] \
  || die 3 "target worktree에 커밋하지 않은 변경이 있습니다: $target_root"

source_branch="$(git -C "$source_root" branch --show-current)"
target_branch="$(git -C "$target_root" branch --show-current)"
[ -n "$source_branch" ] || die 3 "source worktree가 detached HEAD입니다."
[ -n "$target_branch" ] || die 3 "target worktree가 detached HEAD입니다."

integration="$($context MOA_INTEGRATION_BRANCH)" || exit $?
verify="$($context MOA_VERIFY)" || exit $?
[ -n "$verify" ] || die 3 "이 레포에는 verify 명령이 없습니다."

mode=""
issue=""
if [[ "$source_branch" =~ (^|/)app-([0-9]+)(/|-) ]]; then
  issue="APP-${BASH_REMATCH[2]}"
  [[ "$target_branch" =~ ^pro-[0-9]+/ ]] \
    || die 3 "APP 브랜치의 target은 PRO 브랜치여야 합니다: $target_branch"
  mode=issue
elif [[ "$source_branch" =~ ^pro-[0-9]+/ ]] && [ "$target_branch" = "$integration" ]; then
  mode=project
else
  die 3 "지원하지 않는 병합입니다: $source_branch → $target_branch"
fi

printf 'rebase: %s → %s\n' "$source_branch" "$target_branch"
git -C "$source_root" rebase "$target_branch" || die 4 "rebase가 실패했습니다. 충돌을 해결한 뒤 다시 실행하세요."

printf 'verify: %s\n' "$verify"
( cd "$source_root" && bash -c "$verify" ) || die 5 "verify가 실패해 병합하지 않았습니다."

if [ "$mode" = issue ]; then
  printf 'squash: %s → %s\n' "$source_branch" "$target_branch"
  git -C "$target_root" merge --squash "$source_branch" \
    || die 6 "squash merge가 실패했습니다. target worktree에서 충돌을 확인하세요."
  slug="${source_branch##*/}"
  git -C "$target_root" commit -m "[$issue] $slug" \
    || die 6 "squash commit을 만들지 못했습니다. target worktree를 확인하세요."
else
  printf 'fast-forward: %s → %s\n' "$source_branch" "$target_branch"
  git -C "$target_root" merge --ff-only "$source_branch" \
    || die 6 "fast-forward merge가 실패했습니다. target 브랜치를 확인하세요."
fi
