#!/usr/bin/env bash
# docs 레포를 **읽기만** 합니다. 워킹트리를 건드리지 않습니다.
#
#   docs-read.sh --sha [경로]          읽을 ref 와 그 SHA
#   docs-read.sh --ls [접두사]         파일 목록
#   docs-read.sh --cat <경로>          파일 내용
#   docs-read.sh --project PRO-15      PRO 폴더 경로 (한글 이름을 추측하지 않게)
#   docs-read.sh --prd PRO-15          그 프로젝트의 prd.md
#   docs-read.sh --spec APP-123        그 이슈의 spec.md
#   docs-read.sh --spec-path APP-123   그 이슈의 spec.md 경로만
#   docs-read.sh --ref <ref> <위 명령> plugin이 만든 checkpoint ref에서 읽기
#
# 왜 스크립트인가 — 규칙을 문장으로 적으면 건너뛰어집니다. 아래 셋을 빠뜨리면
# 잘못된 결과를 정상으로 처리할 수 있으므로 한 군데서 강제합니다.
#
#   1. **워킹트리를 읽지 않습니다.** 그 레포는 남의 작업 브랜치에 체크아웃돼
#      있을 수 있습니다. 실제로 그것 때문에 낡은 스키마로 설계를 쓴 적이 있습니다.
#   2. **읽기 전에 fetch 합니다.** origin/main ref 자체도 낡습니다. 안 하면 병합된
#      계약 변경이 안 보여서, 우리 코드가 계약을 어긴 것처럼 보입니다.
#   3. **core.quotepath=false 를 반드시 붙입니다.** 없으면 한글 경로가 전부
#      이스케이프돼서 `projects/` 매치가 144건에서 1건으로 줄어듭니다. 실측입니다.
#
# 어느 ref 의 어느 SHA 에서 읽었는지는 **항상 stderr 로** 나옵니다. 본문을 파이프로
# 받아도 섞이지 않습니다. spec·plan 머리에 기록하면 나중에 대조할 수 있습니다.
#
# 종료 코드: 0 정상 · 2 준비 안 됨 · 4 docs 없음 · 5 찾는 것이 없음

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
registry="$here/registry/repos.json"
override_ref=""

die() { printf '%s\n' "$2" >&2; exit "$1"; }
note() { printf '%s\n' "$*" >&2; }

command -v jq >/dev/null 2>&1 || die 2 "jq 가 필요합니다."

DOCS="$("$here/scripts/repo-context.sh" MOA_DOCS_ROOT 2>/dev/null)"
[ -n "$DOCS" ] || die 4 "docs 레포를 못 찾았습니다. repo-context.sh 를 먼저 보세요."

# ── ref 고르기 ────────────────────────────────────────────────────────────
# 경로 접두사가 **가장 긴** 항목이 이깁니다. 문서 재구조화 중에는 경로마다
# 정본 ref 가 다를 수 있어서(지금 architecture/ 가 그렇습니다) 하드코딩하지
# 않고 레지스트리에서 받습니다.
_ref_for() {
  local path="${1:-}" best_len=-1 best_ref
  if [ -n "$override_ref" ]; then
    # 브랜치 이름만 주면 원격 것을 읽습니다. 로컬 브랜치는 이 기기에만 있거나 낡았을 수 있습니다.
    if git -C "$DOCS" show-ref --verify --quiet "refs/remotes/origin/$override_ref"; then
      printf 'origin/%s' "$override_ref"
    else
      printf '%s' "$override_ref"
    fi
    return 0
  fi
  best_ref="$(jq -r '.docs.defaultRef' "$registry")"
  while IFS=$'\t' read -r prefix ref; do
    [ -n "$prefix" ] || continue
    case "$path" in
      "$prefix"*) [ ${#prefix} -gt $best_len ] && { best_len=${#prefix}; best_ref="$ref"; } ;;
    esac
  done < <(jq -r '.docs.refs // {} | to_entries[] | [.key, .value] | @tsv' "$registry")
  printf '%s' "$best_ref"
}

# ── fetch ────────────────────────────────────────────────────────────────
# 매번 합니다. 스탬프 캐시를 두면 정확히 "ref 가 낡는다"는 사고를 재현합니다.
# 실패하면 멈추지 않고 **얼마나 오래된 ref인지 알립니다.** 오래된 결과를
# 읽는 것이 최악입니다.
_fetch() {
  git -C "$DOCS" fetch origin --quiet --prune 2>/dev/null && return 0
  local age
  age="$(git -C "$DOCS" log -1 --format=%cr "$(_ref_for '')" 2>/dev/null)"
  note "⚠ docs fetch 에 실패했습니다. 지금 읽는 ref 는 ${age:-알 수 없는 시점} 것입니다."
}

_git() { git -C "$DOCS" -c core.quotepath=false "$@"; }

_provenance() {
  local ref="$1" sha
  sha="$(_git rev-parse --short "$ref" 2>/dev/null)" || die 5 "ref 가 없습니다: $ref"
  note "docs $ref @ $sha"
  printf '%s' "$sha"
}

_ls() {
  local prefix="${1:-}" ref
  ref="$(_ref_for "$prefix")"
  _provenance "$ref" >/dev/null
  if [ -n "$prefix" ]; then
    _git ls-tree -r --name-only "$ref" -- "$prefix"
  else
    _git ls-tree -r --name-only "$ref"
  fi
}

_cat() {
  local path="$1" ref
  [ -n "$path" ] || die 2 "경로가 필요합니다."
  ref="$(_ref_for "$path")"
  _provenance "$ref" >/dev/null
  _git show "$ref:$path" 2>/dev/null || die 5 "$ref 에 없습니다: $path"
}

# PRO 번호 → 폴더 경로. 폴더 이름이 한글이라 모델이 추측할 수 없습니다.
_project_dir() {
  local n="${1#PRO-}"; n="${n#pro-}"
  local hit
  hit="$(_ls projects/ | sed -n "s|^\(projects/PRO-$n-[^/]*\)/.*|\1|p" | head -1)"
  [ -n "$hit" ] || die 5 "PRO-$n 폴더를 못 찾았습니다."
  printf '%s\n' "$hit"
}

_spec_path() {
  local n="${1#APP-}"; n="${n#app-}"
  local hit
  hit="$(_ls projects/ | grep -E "/spec/APP-$n/spec\.md$" | head -1)"
  [ -n "$hit" ] || die 5 "APP-$n 의 spec 을 못 찾았습니다."
  printf '%s\n' "$hit"
}

# `_cat "$(_spec_path …)"` 처럼 쓰면 안 됩니다. `$( )` 는 서브셸이라 그 안의
# `exit 5`가 호출부까지 전달되지 않고, `_cat`이 빈 인자를 받아 "경로가 필요합니다(2)"로
# 바뀔 수 있습니다. plan 게이트는 5를 보고 "spec이 없다"를 판단하므로 오류를
# 틀립니다. 변수로 먼저 받고 종료 코드를 확인한 뒤 부릅니다.
if [ "${1:-}" = --ref ]; then
  override_ref="${2:?ref가 필요합니다}"
  shift 2
fi

case "${1:-}" in
  --sha)   _fetch; _provenance "$(_ref_for "${2:-}")"; echo ;;
  --ls)    _fetch; _ls "${2:-}" ;;
  --cat)   _fetch; _cat "${2:-}" ;;
  --project)   _fetch; _project_dir "${2:?PRO 번호가 필요합니다}" ;;
  --spec-path) _fetch; _spec_path "${2:?APP 번호가 필요합니다}" ;;
  --prd)
    _fetch
    p="$(_project_dir "${2:?PRO 번호가 필요합니다}")" || exit $?
    _cat "$p/prd.md" ;;
  --spec)
    _fetch
    p="$(_spec_path "${2:?APP 번호가 필요합니다}")" || exit $?
    _cat "$p" ;;
  ""|-h|--help)
    sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \?//' ;;
  *) _fetch; _cat "$1" ;;
esac
