#!/usr/bin/env bash
# docs 레포에 문서를 올립니다. **공유 체크아웃을 절대 건드리지 않습니다.**
#
# --checkpoint 는 commit 과 push 까지 (PR 없음), --finish 는 거기에 PR 까지입니다.
# spec 처럼 PR 없이 브랜치로만 넘기는 문서는 --checkpoint 로 끝냅니다.
#
#   docs-commit.sh --prepare --branch docs/app-123/tool-approval
#   ...스킬이 Write 도구로 $MOA_DOCS_WT 아래에 파일을 씁니다...
#   docs-commit.sh --checkpoint --branch docs/app-123/tool-approval \
#                  --title "[APP-123] spec 초안"
#   docs-commit.sh --finish --branch docs/app-123/tool-approval \
#                  --title "[APP-123] 도구 승인 UX" [--body-file f] [--dry-run]
#   docs-commit.sh --land --branch docs/app-123/tool-approval \
#                  --title "[APP-123] 도구 승인 UX"        # base 로 squash 하고 push (PR 없음)
#   docs-commit.sh --abort --branch docs/app-123/tool-approval
#
# --base <브랜치> 를 --prepare 에 주면 defaultRef 대신 그 브랜치를 base 로 씁니다. spec 처럼
# 프로젝트가 끝날 때까지 docs PRO 브랜치에 모이는 문서가 씁니다. 원격에 없으면 defaultRef
# 에서 만듭니다 — 프로젝트의 첫 spec 이면 정상입니다. base 는 브랜치에 기억되므로
# 뒤 호출에는 다시 줄 필요가 없습니다.
#
# docs PR(--finish) 은 PRD 묶음 검토와 프로젝트 마감(PRO → main) 두 곳입니다. 그 밖의 문서는
# --land 로 commit 동기화합니다. 이슈마다 PR 을 열면 구현이 그 병합을 기다리거나 두 벌이 됩니다.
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
# 부르는 레포. 그 레포의 contractMirrors(코드가 원본인 생성 계약의 docs 사본)만 경계 밖에서 허용합니다.
REPO="$("$here/scripts/repo-context.sh" MOA_REPO 2>/dev/null || true)"
BASE_REF="$(jq -r '.docs.defaultRef' "$registry")"

mode="" branch="" base="" title="" body_file="" dry=0
while [ $# -gt 0 ]; do
  case "$1" in
    --prepare|--checkpoint|--finish|--land|--abort) mode="${1#--}" ;;
    --branch)    branch="${2:?}"; shift ;;
    --base)      base="${2:?}"; shift ;;
    --title)     title="${2:?}"; shift ;;
    --body-file) body_file="${2:?}"; shift ;;
    --dry-run)   dry=1 ;;
    *) die 2 "모르는 인자: $1" ;;
  esac
  shift
done
[ -n "$mode" ]   || die 2 "--prepare / --checkpoint / --finish / --land / --abort 중 하나가 필요합니다."
[ -n "$branch" ] || die 2 "--branch 가 필요합니다."
DEFAULT_REF="$BASE_REF"

# 브랜치 이름을 그대로 디렉터리로 쓰면 슬래시가 중첩 폴더가 됩니다
slug="${branch//\//-}"
WT="$cache/$slug"

# base 는 --prepare 가 브랜치 config 에 남깁니다. 뒤 호출이 --base 를 빠뜨리면 main 기준으로
# 경계를 재고 main 으로 PR 을 여는 사고가 나므로, 기억된 값을 씁니다. 브랜치 단위라 다른
# 브랜치로 새지 않고, 워크트리를 지워도 남으며, --abort 의 branch -D 가 같이 지웁니다.
[ -n "$base" ] || base="$(git -C "$DOCS" config --get "branch.$branch.moaBase" 2>/dev/null)"
[ -z "$base" ] || BASE_REF="origin/${base#origin/}"
case "$mode" in
  checkpoint|finish|land)
    [ -z "$base" ] || git -C "$DOCS" show-ref --verify --quiet "refs/remotes/$BASE_REF" \
      || die 2 "base 브랜치가 원격에 없습니다: $BASE_REF. --prepare 를 먼저 하세요." ;;
esac
# PR 은 defaultRef 로 들어갈 때만 엽니다. 여기서 걸러야 commit·push 뒤에 거부하는 일이 없습니다.
[ "$mode" != finish ] || [ "$BASE_REF" = "$DEFAULT_REF" ] \
  || die 2 "$BASE_REF 로는 PR 을 열지 않습니다. --land 로 commit 동기화하세요."
# docs 기록은 이슈·프로젝트 하나 = 커밋 하나이고 제목의 번호가 그 주인입니다. 공유 브랜치에
# 올라간 제목은 되돌리기 어려우니 push 전에 막습니다.
if [ "$mode" = land ]; then
  case "$title" in
    \[APP-[0-9]*\]*|\[PRO-[0-9]*\]*) ;;
    *) die 2 "--land 제목은 '[APP-N] …' 또는 '[PRO-N] …' 로 시작해야 합니다: $title" ;;
  esac
fi

# $1 이 allow-empty 면 스테이징이 비어도 통과시킵니다. --finish 는 checkpoint 로 이미
# 커밋한 브랜치를 그대로 PR 로 올릴 수 있어야 하기 때문입니다. 그 경우에도 경계 검사는
# BASE_REF..HEAD 전체 파일에 그대로 겁니다.
stage_allowed() {
  git -C "$WT" add -A || die 7 "add 에 실패했습니다."

  # core.quotepath=false 가 없으면 한글 경로가 이스케이프되어 경계 안의 파일도
  # 경계 밖으로 판정됩니다.
  staged="$(git -C "$WT" -c core.quotepath=false diff --cached --name-only)"
  if [ -z "$staged" ] && [ "${1:-}" != allow-empty ]; then
    die 7 "바뀐 것이 없습니다. 파일을 $WT 아래에 썼는지 보세요."
  fi
  [ -n "$staged" ] || note "스테이징이 비었습니다. 이미 커밋된 내용으로 진행합니다."

  # 이번에 스테이징한 것과 이 브랜치가 BASE_REF 위에 이미 쌓아 둔 것을 **합쳐서** 봅니다.
  # 브랜치의 커밋은 다른 세션이나 다른 기기가 만든 것일 수 있어 checkpoint 검사를 안
  # 거쳤을 수 있습니다. 스테이징만 보면 그 파일이 그대로 PR 에 실립니다.
  # 점 셋입니다. `A..B` 는 두 tip 트리를 비교해서, BASE_REF 가 앞서 나가면 그 upstream
  # 변경이 이 브랜치의 "삭제"로 잡힙니다. 그게 projects/ 밖이면 건드린 적도 없는데
  # exit 6 이 납니다. `A...B` 는 merge-base 부터라 이 브랜치가 실제로 바꾼 것만 봅니다.
  committed="$(git -C "$WT" -c core.quotepath=false diff --name-only "$BASE_REF...HEAD" 2>/dev/null)"
  staged="$(printf '%s\n%s\n' "$staged" "$committed" | grep -v '^$' | sort -u)"
  [ -n "$staged" ] || return 0

  check_boundary "$staged"

  note "── 커밋할 파일 ──"
  while IFS= read -r f; do note "  $f"; done <<<"$staged"
}

# 파일 목록 하나를 받아 쓰기 경계를 겁니다. stage_allowed 와 rebase 뒤 재검사가 같이 씁니다.
check_boundary() {
  local files="$1" allowed mirrors outside="" f pfx ok
  [ -n "$files" ] || return 0
  allowed="$(jq -r '.docs.writablePrefixes[]' "$registry")"
  mirrors="$(jq -r --arg r "$REPO" '.repos[$r].contractMirrors // [] | .[]' "$registry")"
  [ -z "$mirrors" ] || allowed="$(printf '%s\n%s\n' "$allowed" "$mirrors")"
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    ok=0
    while IFS= read -r pfx; do
      case "$f" in "$pfx"*) ok=1; break ;; esac
    done <<<"$allowed"
    [ $ok -eq 1 ] || outside+="  $f"$'\n'
  done <<<"$files"

  if [ -n "$outside" ]; then
    git -C "$WT" reset --quiet 2>/dev/null
    die 6 "쓰기 경계를 벗어난 파일이 있습니다. 이 하네스는 docs 에서 다음만 씁니다 (경로 접두사와 이 레포의 계약 미러):
$(printf '%s\n' "$allowed" | sed 's/^/  /')
경계 밖:
$outside
정본을 고쳐야 하면 사람이 별도 PR 로 합니다. 생성 계약의 미러면 registry 의 repos.<레포>.contractMirrors 에 있어야 합니다."
  fi
}

case "$mode" in

prepare)
  git -C "$DOCS" fetch origin --quiet --prune || die 7 "fetch 에 실패했습니다."

  # --base 브랜치가 원격에 없으면 defaultRef 에서 만듭니다. 코드 쪽에서 첫 APP 이 PRO
  # 브랜치를 integration 에서 파는 것과 같습니다.
  if [ -n "$base" ] && ! git -C "$DOCS" show-ref --verify --quiet "refs/remotes/$BASE_REF"; then
    note "base 브랜치가 원격에 없어 $DEFAULT_REF 에서 만듭니다: ${BASE_REF#origin/}"
    git -C "$DOCS" push origin "$DEFAULT_REF:refs/heads/${BASE_REF#origin/}" --quiet \
      || die 7 "base 브랜치를 못 만들었습니다: ${BASE_REF#origin/}"
    git -C "$DOCS" fetch origin --quiet || die 7 "fetch 에 실패했습니다."
  fi

  if [ -d "$WT" ]; then
    # 남은 worktree를 검증 없이 재사용하면 지난 회차의 파일이 이번 PR에 섞입니다
    dirty="$(git -C "$WT" status --porcelain 2>/dev/null)"
    [ -z "$dirty" ] || die 7 "워크트리에 지난 회차가 남아 있습니다: $WT
$dirty
살펴본 뒤 --abort 로 지우고 다시 시작하세요."
    note "기존 워크트리를 재사용합니다: $WT"
  else
    mkdir -p "$cache"
    # 순서가 중요합니다. checkpoint 가 push 하므로 이 브랜치는 다른 기기에만 있을 수
    # 있습니다. 그때 BASE_REF 에서 새로 파면 이미 올린 문서가 없는 트리가 나오고,
    # 나중 push 가 원격을 덮습니다. 로컬 → 원격 → BASE_REF 순으로 봅니다.
    if git -C "$DOCS" show-ref --verify --quiet "refs/heads/$branch"; then
      note "기존 로컬 브랜치를 씁니다: $branch"
      git -C "$DOCS" worktree add "$WT" "$branch" --quiet \
        || die 7 "워크트리를 못 팠습니다: $WT"
    elif git -C "$DOCS" show-ref --verify --quiet "refs/remotes/origin/$branch"; then
      note "원격 브랜치에서 이어 받습니다: origin/$branch"
      git -C "$DOCS" worktree add -b "$branch" "$WT" "origin/$branch" --quiet \
        || die 7 "워크트리를 못 팠습니다: $WT"
    else
      git -C "$DOCS" worktree add -b "$branch" "$WT" "$BASE_REF" --quiet \
        || die 7 "워크트리를 못 팠습니다: $WT"
    fi
  fi

  [ -z "$base" ] || git -C "$DOCS" config "branch.$branch.moaBase" "${base#origin/}"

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

  # push 까지가 checkpoint 입니다. 로컬 커밋만 남기면 그 브랜치는 이 기기에서만 보이고,
  # 다음 세션이 다른 기기이거나 다른 사람이면 --ref 읽기가 exit 5 로 끝납니다.
  git -C "$WT" push -u origin "$branch" --quiet \
    || die 7 "push 에 실패했습니다. 커밋은 남아 있습니다: $WT"

  printf 'MOA_DOCS_WT=%s\n' "$WT"
  printf 'MOA_DOCS_BRANCH=%s\n' "$branch"
  printf 'MOA_DOCS_CHECKPOINT=%s\n' "$(git -C "$WT" rev-parse --short HEAD)"
  ;;

finish|land)
  [ -d "$WT" ] || die 7 "워크트리가 없습니다. --prepare 를 먼저 하세요: $WT"
  [ -n "$title" ] || die 2 "--title 이 필요합니다."

  stage_allowed allow-empty

  if [ $dry -eq 1 ]; then
    note "--dry-run 이라 여기서 멈춥니다. 워크트리는 그대로 둡니다: $WT"
    exit 0
  fi

  # checkpoint 로 이미 커밋해 둔 것만 있고 이번에 새로 바뀐 게 없을 수 있습니다.
  # 그때 commit 실패는 오류가 아니므로 커밋할 것이 있는지 먼저 봅니다.
  if ! git -C "$WT" diff --cached --quiet; then
    git -C "$WT" commit --quiet -m "$title" || die 7 "commit 에 실패했습니다."
  else
    note "새로 커밋할 변경이 없습니다. 기존 커밋으로 진행합니다."
  fi
  # 지난 --land 가 push 뒤 정리 전에 끊겼거나 rebase 가 빈 커밋을 떨궜으면 트리가 base 와 같습니다.
  # 그건 실패가 아니라 완료입니다. rebase 앞뒤에서 한 번씩 봅니다.
  landed_done() {
    [ "$mode" = land ] && git -C "$WT" diff --quiet "$BASE_REF" HEAD || return 1
    note "$BASE_REF 에 이미 반영돼 있습니다."
    printf 'MOA_DOCS_LANDED=%s\n' "$(git -C "$DOCS" rev-parse --short "$BASE_REF")"
    printf 'MOA_DOCS_BASE_BRANCH=%s\n' "${BASE_REF#origin/}"
    git -C "$DOCS" worktree remove --force "$WT" 2>/dev/null && note "워크트리를 정리했습니다."
    exit 0
  }
  landed_done
  # 올릴 것이 정말 하나도 없으면 빈 PR 이나 빈 squash 를 만들지 않습니다.
  [ -n "$(git -C "$WT" log --oneline "$BASE_REF..HEAD" 2>/dev/null)" ] \
    || die 7 "$BASE_REF 대비 올릴 커밋이 없습니다: $branch"

  # lease 는 fetch **전** 값이어야 합니다. fetch 뒤에 읽으면 그새 남이 민 커밋이
  # origin/$branch 에 이미 반영돼 있어서, --force-with-lease 가 그걸 "내가 아는 상태"로
  # 착각하고 남의 작업을 덮습니다.
  lease="$(git -C "$DOCS" rev-parse --verify --quiet "refs/remotes/origin/$branch")"

  # 그새 남이 밀었을 수 있습니다
  git -C "$DOCS" fetch origin --quiet --prune || die 7 "fetch 에 실패했습니다."

  # 원격이 우리보다 앞서 있으면 rebase 는 BASE_REF 로만 하므로 그 커밋이 빠지고,
  # 뒤의 force push 가 그것을 지웁니다. --prepare 가 낡은 로컬 브랜치를 고른 경우가
  # 그렇습니다. 여기서 막고 사람에게 넘깁니다.
  remote_tip="$(git -C "$DOCS" rev-parse --verify --quiet "refs/remotes/origin/$branch")"
  if [ -n "$remote_tip" ] \
     && ! git -C "$WT" merge-base --is-ancestor "$remote_tip" HEAD 2>/dev/null; then
    die 7 "원격 $branch 에 이 워크트리에 없는 커밋이 있습니다.
$WT 에서 'git rebase origin/$branch' 로 합친 뒤 다시 --$mode 하세요.
그대로 밀면 원격 커밋이 사라집니다."
  fi

  git -C "$WT" rebase "$BASE_REF" --quiet \
    || die 7 "rebase 에 실패했습니다. $WT 에서 직접 풀고 다시 --$mode 하세요."

  # rebase 는 upstream 이 폴더를 옮겼을 때 우리 변경도 따라 옮깁니다(디렉터리 rename 처리).
  # 검사 뒤에 경계 밖으로 나갈 수 있으므로 새 base 기준으로 한 번 더 겁니다.
  check_boundary "$(git -C "$WT" -c core.quotepath=false diff --name-only "$BASE_REF...HEAD" 2>/dev/null)"

  # rebase 가 checkpoint 로 이미 올라간 커밋을 다시 씁니다. 그래서 일반 push 는
  # non-fast-forward 로 거부됩니다. 원격에 아직 없는 브랜치면 lease 가 비고 그냥 밉니다.
  if [ -n "$lease" ]; then
    git -C "$WT" push -u --force-with-lease="$branch:$lease" origin "$branch" --quiet \
      || die 7 "push 에 실패했습니다. 준비 뒤에 누가 $branch 에 밀었는지 확인하세요. 워크트리를 남겨 둡니다: $WT"
  else
    git -C "$WT" push -u origin "$branch" --quiet \
      || die 7 "push 에 실패했습니다. 워크트리를 남겨 둡니다: $WT"
  fi

  if [ "$mode" = land ]; then
    # PR 없이 squash 커밋 하나로 base 에 넣습니다 (rules/merging.md).
    landed_done
    # base 워크트리는 실행마다 새로 팝니다. 경로를 공유하면 동시 --land 가 서로를 지웁니다.
    BWT="$(mktemp -d "$cache/land.XXXXXX")" || die 7 "임시 디렉터리를 못 만들었습니다."
    rmdir "$BWT"
    git -C "$DOCS" worktree add --detach "$BWT" "$BASE_REF" --quiet \
      || die 7 "base 워크트리를 못 팠습니다: $BWT"
    git -C "$BWT" merge --squash --quiet "$branch" >/dev/null \
      && git -C "$BWT" commit --quiet -m "$title" \
      || { git -C "$DOCS" worktree remove --force "$BWT" 2>/dev/null
           die 7 "squash 에 실패했습니다. 방금 rebase 했으니 충돌이면 그새 누가 $BASE_REF 에 밀었을 것입니다. 다시 --land 하세요."; }
    # fetch 뒤에 누가 base 에 밀었으면 non-fast-forward 로 거부됩니다. 그때는 다시 --land.
    git -C "$BWT" push origin "HEAD:refs/heads/${BASE_REF#origin/}" --quiet \
      || { git -C "$DOCS" worktree remove --force "$BWT" 2>/dev/null
           die 7 "$BASE_REF push 에 실패했습니다. 그새 누가 밀었으면 다시 --land 하세요."; }
    printf 'MOA_DOCS_LANDED=%s\n' "$(git -C "$BWT" rev-parse --short HEAD)"
    printf 'MOA_DOCS_BASE_BRANCH=%s\n' "${BASE_REF#origin/}"
    git -C "$DOCS" worktree remove --force "$BWT" 2>/dev/null
    git -C "$DOCS" worktree remove --force "$WT" 2>/dev/null && note "워크트리를 정리했습니다."
    exit 0
  fi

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
