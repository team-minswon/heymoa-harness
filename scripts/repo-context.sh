#!/usr/bin/env bash
# 현재 레포의 규칙과 docs 레포 경로를 출력합니다.
#
#   repo-context.sh              KEY=VALUE 줄로 전부
#   repo-context.sh MOA_VERIFY   값 하나만
#
# 출력이 KEY=VALUE 인 이유는 셋을 한 형식으로 감당하려는 것입니다 — 모델이 읽고,
# 셸이 `eval` 하고, /moa:context 가 사람에게 보여줍니다.
#
# 종료 코드
#   0  정상
#   2  git 레포가 아니거나 jq 가 없습니다
#   3  레지스트리에 없는 레포입니다 (기본값을 만들지 않습니다)
#   4  docs 레포를 못 찾았습니다
#
# **모르는 레포에 기본값을 주지 않습니다.** 암묵적 기본값은 잘못된 라벨과
# 브랜치를 만들고, 그건 Linear 에 흔적으로 남아 사람이 지워야 합니다.

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
registry="$here/registry/repos.json"

# 설치 위자드가 저장한 경로만 허용 목록으로 읽습니다. config를 source하면 값에 든
# 셸 문법까지 실행될 수 있으므로 사용하지 않습니다. 명시한 env가 저장값보다 우선합니다.
if [ -r "${MOA_CONFIG_ENDPOINT:-$HOME/.heymoa/config}" ]; then
  while IFS='=' read -r config_key config_value; do
    case "$config_key" in
      MOA_DOCS_ROOT) [ -n "${MOA_DOCS_ROOT:-}" ] || MOA_DOCS_ROOT="$config_value" ;;
    esac
  done <"${MOA_CONFIG_ENDPOINT:-$HOME/.heymoa/config}"
fi

die() { printf '%s\n' "$2" >&2; exit "$1"; }

command -v jq >/dev/null 2>&1 || die 2 "jq 가 필요합니다."
[ -r "$registry" ] || die 2 "레지스트리를 못 읽습니다: $registry"

root="$(git rev-parse --show-toplevel 2>/dev/null)" \
  || die 2 "git 레포 안이 아닙니다: $PWD"

org="$(jq -r '.org' "$registry")"

# 레포 이름은 remote URL 에서 뽑습니다. 디렉터리 이름으로 잡으면 worktree 에서
# 깨집니다 — 워크트리 폴더는 브랜치 이름을 따는 일이 많습니다.
_repo_key() {
  local url key
  url="$(git -C "$root" remote get-url origin 2>/dev/null)"
  if [ -n "$url" ]; then
    key="${url%.git}"        # git@github.com:org/name.git → git@github.com:org/name
    key="${key##*/}"         #                             → name
    printf '%s' "$key"
    return
  fi
  # remote 가 아직 없는 레포(막 만든 것)는 폴더 이름으로 갑니다
  basename "$root"
}

repo="$(_repo_key)"
entry="$(jq -c --arg r "$repo" '.repos[$r] // empty' "$registry")"
[ -n "$entry" ] || die 3 "레지스트리에 '$repo' 가 없습니다.
registry/repos.json 의 repos 에 항목을 더하세요 — 필드 의미는 rules/repo-registry.md 에 있습니다."

# ── docs 레포 찾기 ────────────────────────────────────────────────────────
# worktree 안에서도 원본 체크아웃을 찾아야 형제 디렉터리 추정이 맞습니다.
# --git-common-dir 은 워크트리에서도 **원본**의 .git 을 가리킵니다.
_main_checkout() {
  local common
  common="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 1
  dirname "$common"
}

docs_github="$(jq -r '.docs.github' "$registry")"

# 후보가 진짜 docs 레포인지 remote 로 확인합니다. 이름만 `docs` 인 남의 폴더를
# 잡으면 그 뒤 전부가 엉뚱한 문서를 읽습니다.
_is_docs() {
  local d="$1" url
  [ -d "$d/.git" ] || [ -f "$d/.git" ] || return 1
  url="$(git -C "$d" remote get-url origin 2>/dev/null)" || return 1
  case "$url" in *"$docs_github"*) return 0 ;; *) return 1 ;; esac
}

_find_docs() {
  local main sib
  if [ -n "${MOA_DOCS_ROOT:-}" ]; then
    _is_docs "$MOA_DOCS_ROOT" && { printf '%s\t%s' "$MOA_DOCS_ROOT" env; return 0; }
    printf '%s\n' "MOA_DOCS_ROOT 가 docs 레포가 아닙니다: $MOA_DOCS_ROOT" >&2
  fi
  main="$(_main_checkout)" && {
    sib="$(cd "$main/.." 2>/dev/null && pwd)/docs"
    _is_docs "$sib" && { printf '%s\t%s' "$sib" sibling; return 0; }
  }
  _is_docs "$HOME/Projects/HeyMoa/docs" && {
    printf '%s\t%s' "$HOME/Projects/HeyMoa/docs" home; return 0
  }
  return 1
}

docs_root=""; docs_by=""
if out="$(_find_docs)"; then
  docs_root="${out%%	*}"; docs_by="${out##*	}"
fi

# ── 이슈 힌트 ─────────────────────────────────────────────────────────────
# feat/app-69/x 도 feature/app-172-x 도 같은 정규식에 걸립니다.
# --show-current는 커밋이 아직 없는 레포에서도 브랜치 이름을 출력합니다.
# (rev-parse --abbrev-ref HEAD는 그때 "HEAD"를 출력합니다). detached면 빈 값입니다.
branch="$(git -C "$root" branch --show-current 2>/dev/null)"
[ -n "$branch" ] || branch="$(git -C "$root" rev-parse --short HEAD 2>/dev/null)"
issue_hint=""
if [[ "$branch" =~ [Aa][Pp][Pp]-([0-9]+) ]]; then
  issue_hint="APP-${BASH_REMATCH[1]}"
fi

emit() { printf '%s=%s\n' "$1" "$2"; }

out="$(
  emit MOA_REPO                "$repo"
  emit MOA_ROOT                "$root"
  emit MOA_BRANCH              "$branch"
  emit MOA_GITHUB              "$(jq -r '.github // ""'            <<<"$entry")"
  emit MOA_INTEGRATION_BRANCH  "$(jq -r '.integrationBranch // ""'  <<<"$entry")"
  emit MOA_LINEAR_LABEL        "$(jq -r '.linearLabel // ""'        <<<"$entry")"
  emit MOA_PROJECT_BRANCHES    "$(jq -r '.projectBranches // false'  <<<"$entry")"
  emit MOA_BRANCH_HIERARCHY    "$(jq -r '.branchHierarchy'          <<<"$entry")"
  emit MOA_USES_PR             "$(jq -r '.usesPullRequests'         <<<"$entry")"
  emit MOA_PLAN_PATH           "$(jq -r '.planPath // ""'           <<<"$entry")"
  emit MOA_VERIFY              "$(jq -r '.verify // ""'             <<<"$entry")"
  emit MOA_NOTE                "$(jq -r '.note // ""'               <<<"$entry")"
  emit MOA_ORG                 "$org"
  emit MOA_LINEAR_TEAM         "$(jq -r '.linear.team'              "$registry")"
  emit MOA_LINEAR_WORKSPACE    "$(jq -r '.linear.workspace'         "$registry")"
  emit MOA_BRANCH_PATTERN      "$(jq -r '.convention.branch'        "$registry")"
  emit MOA_PROJECT_BRANCH_PATTERN "$(jq -r '.convention.projectBranch' "$registry")"
  emit MOA_ISSUE_MERGE         "$(jq -r '.convention.issueMerge'    "$registry")"
  emit MOA_PROJECT_MERGE       "$(jq -r '.convention.projectMerge'  "$registry")"
  emit MOA_PR_TITLE            "$(jq -r '.convention.prTitle'       "$registry")"
  emit MOA_DOCS_GITHUB         "$docs_github"
  emit MOA_DOCS_ROOT           "$docs_root"
  emit MOA_DOCS_RESOLVED_BY    "$docs_by"
  emit MOA_DOCS_DEFAULT_REF    "$(jq -r '.docs.defaultRef'          "$registry")"
  emit MOA_ISSUE_HINT          "$issue_hint"
)"

if [ $# -gt 0 ]; then
  printf '%s\n' "$out" | sed -n "s/^$1=//p"
else
  printf '%s\n' "$out"
fi

[ -n "$docs_root" ] || die 4 "docs 레포를 못 찾았습니다.
$MOA_DOCS_ROOT 를 주거나, $docs_github 를 형제 디렉터리로 클론하세요."
