#!/usr/bin/env bash
# 이슈 하나에 시간과 토큰이 얼마나 들었는지 셉니다.
#
#   metrics.sh                    이슈별
#   metrics.sh --issue APP-378    해당 이슈를 레포·직군별로 나눠서
#   metrics.sh --project PRO-8    그 프로젝트에 딸린 이슈를 합쳐서
#   metrics.sh --rollup           프로젝트별
#   metrics.sh --write            ~/.heymoa/metrics.tsv 에 씁니다
#
# 원천은 Claude Code transcript 입니다. **hook 은 토큰을 주지 않습니다** —
# 공식 문서도 그렇고 실제 payload 에도 없습니다. hook 이 남기는 것은 귀속뿐이고
# (meter.sh), 숫자는 여기서 transcript 를 훑어 셉니다.
#
#   <프로젝트>/<세션>.jsonl                       본 세션
#   <프로젝트>/<세션>/subagents/agent-*.jsonl      직군 하나가 파일 하나
#
# 이슈는 `.gitBranch` 의 `app-<번호>` 로, 레포는 `.cwd` 로 가릅니다.
#
# 이 지표는 **설계를 구체화하면 구현 비용이 줄어드는가**를 확인합니다. 그래서 이슈
# 하나를 레포와 직군으로 나눠 봅니다. 총합만 보면 한쪽으로 옮긴 시간을 절감한 것으로
# 착각합니다.
#
# 초는 파일별 첫 줄과 마지막 줄의 차이를 더한 것입니다. 동시에 돈 세션이 있으면
# 벽시계보다 큽니다 — **사람이 기다린 시간이 아니라 들어간 시간**입니다.

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
registry="$here/registry/repos.json"
projects="${CLAUDE_PROJECTS_DIR:-$HOME/.claude/projects}"
store="${MOA_METRICS_DIR:-$HOME/.heymoa}"

die() { printf '%s\n' "$2" >&2; exit "$1"; }
command -v jq >/dev/null 2>&1 || die 2 "jq 가 필요합니다."
[ -d "$projects" ] || die 2 "transcript 폴더가 없습니다: $projects"

mode=all target="" write=0
while [ $# -gt 0 ]; do
  case "$1" in
    --issue)   mode=issue;   target="${2:?APP 번호가 필요합니다}"; shift ;;
    --project) mode=project; target="${2:?PRO 번호가 필요합니다}"; shift ;;
    --rollup)  mode=rollup ;;
    --write)   write=1 ;;
    -h|--help) sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \?//'; exit 0 ;;
    *) die 2 "모르는 인자: $1" ;;
  esac
  shift
done

# ── 레포 판정용 경로 조각 ────────────────────────────────────────────────
# cwd 는 워크트리라 임의 경로일 수 있어서, 레포 이름(과 옛 이름)으로 훑습니다.
# 긴 것부터 봐야 heymoa-ai 가 heymoa-ai-something 보다 늦게 걸립니다.
#
# BSD awk는 `-v`로 여러 줄을 받을 수 없습니다(개행에서 문자열 오류로 종료됩니다).
# 그래서 목록은 전부 임시 파일로 넘깁니다.
tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

jq -r '
  .repos | to_entries[]
  | .key as $k
  | ([$k] + (.value.pathAliases // []))[]
  | [., $k] | @tsv' "$registry" \
  | awk '{ print length($1), $0 }' | sort -rn | cut -d' ' -f2- >"$tmpdir/pats.tsv"

# ── 한 줄씩 뽑기 ─────────────────────────────────────────────────────────
# jq -s 로 파일을 통째로 올리면 큰 transcript 에서 메모리가 터집니다. 줄 단위로
# 추출하고 합계는 awk가 출력합니다.
#
# **이슈는 줄이 아니라 파일 단위로 정합니다.** 줄마다 gitBranch 를 요구하면
# 그 필드가 없는 줄(표본에서 200줄 중 55줄)의 토큰이 통째로 버려집니다.
# 실제로 그렇게 세었다가 기존 계측의 1/4 이 나왔습니다. 파일 하나가 한 이슈에
# 속하므로, 그 파일에서 처음 보이는 값으로 파일 전체를 귀속시킵니다.
_rows() {
  find "$projects" -name '*.jsonl' -type f 2>/dev/null | while IFS= read -r f; do
    jq -r --arg f "$f" '
      def num($x): ($x // 0);
      (.message.usage // {}) as $u
      | [ $f,
          ((.gitBranch // "") | capture("[Aa][Pp][Pp]-(?<n>[0-9]+)"; "i").n? // ""),
          (.cwd // ""),
          (.attributionAgent // ""),
          (if .timestamp then (.timestamp | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) else 0 end),
          num($u.input_tokens), num($u.output_tokens),
          num($u.cache_read_input_tokens), num($u.cache_creation_input_tokens)
        ] | @tsv' "$f" 2>/dev/null
  done
}

_rows >"$tmpdir/rows.tsv"
[ -s "$tmpdir/rows.tsv" ] || die 5 "transcript 를 못 읽었습니다: $projects"

# ── 집계 ─────────────────────────────────────────────────────────────────
# 초는 파일별 (마지막 - 첫) 을 그 파일의 이슈에 더합니다. 줄마다 더하면 안 됩니다.
#
# 두 번 훑습니다. 1회차는 파일이 어느 이슈·레포·직군 것인지 정하고, 2회차는
# 그 파일의 모든 줄을 거기에 더합니다. 한 번에 하려면 줄마다 귀속 필드가 있어야
# 하는데 없습니다.
agg="$(awk -F'\t' -v OFS='\t' -v patfile="$tmpdir/pats.tsv" '
BEGIN {
  while ((getline line < patfile) > 0) {
    if (line == "") continue
    split(line, p, "\t"); np++; frag[np] = p[1]; name[np] = p[2]
  }
  close(patfile)
}
function repo_of(cwd,   i) {
  for (i = 1; i <= np; i++) if (index(cwd, frag[i])) return name[i]
  return "·"
}
# 1회차 — 파일마다 처음 보이는 값으로 귀속을 정합니다
FNR == NR {
  f = $1
  if ($2 != "" && !(f in fissue)) fissue[f] = $2
  if ($3 != "" && !(f in frepo))  frepo[f]  = repo_of($3)
  if ($4 != "" && !(f in fagent)) fagent[f] = $4
  next
}
# 2회차 — 그 파일의 모든 줄을 더합니다
{
  f = $1
  issue = (f in fissue) ? fissue[f] : ""
  if (issue == "") next                      # 이슈를 못 붙인 파일은 셈에서 뺍니다
  key = issue SUBSEP ((f in frepo) ? frepo[f] : "·") SUBSEP ((f in fagent) ? fagent[f] : "·")
  seen[key] = 1; fkey[f] = key
  in_[key] += $6; out[key] += $7; cr[key] += $8; cc[key] += $9
  ts = $5 + 0
  if (ts > 0) {
    if (!(f in fmin) || ts < fmin[f]) fmin[f] = ts
    if (!(f in fmax) || ts > fmax[f]) fmax[f] = ts
  }
}
END {
  for (f in fkey) { k = fkey[f]; sec[k] += (fmax[f] - fmin[f]); nf[k] += 1 }
  for (k in seen) {
    split(k, p, SUBSEP)
    print "APP-" p[1], p[2], p[3], nf[k]+0, sec[k]+0, in_[k]+0, out[k]+0, cr[k]+0, cc[k]+0
  }
}' "$tmpdir/rows.tsv" "$tmpdir/rows.tsv")"

# ── 이슈 → PRO 지도 ──────────────────────────────────────────────────────
# spec 저장 폴더에서 PRO 번호를 확인합니다. docs 목록을 한 번만 받아 만듭니다.
_pro_map() {
  "$here/scripts/docs-read.sh" --ls projects/ 2>/dev/null \
    | sed -n 's|^projects/\(PRO-[0-9]*\)-[^/]*/spec/APP-\([0-9]*\)/.*|APP-\2\t\1|p' \
    | sort -u
}

_fmt() {
  local header="$1"; shift
  { printf '%s\n' "$header"; cat; } | column -t -s$'\t'
}

H_ISSUE=$'이슈\t레포\t직군\t파일\t초\t입력\t출력\t캐시읽기\t캐시생성'
H_SUM=$'이슈\t파일\t초\t입력\t출력\t캐시읽기\t캐시생성'
H_PRO=$'프로젝트\t이슈수\t초\t입력\t출력\t캐시읽기\t캐시생성'

_by_issue() {
  printf '%s\n' "$agg" | awk -F'\t' -v OFS='\t' '
    { f[$1]+=$4; s[$1]+=$5; i[$1]+=$6; o[$1]+=$7; a[$1]+=$8; b[$1]+=$9 }
    END { for (k in f) print k, f[k], s[k], i[k], o[k], a[k], b[k] }' \
  | sort -t- -k2 -n
}

case "$mode" in
  all)
    _by_issue | _fmt "$H_SUM" ;;

  issue)
    n="${target#APP-}"; n="${n#app-}"
    printf '%s\n' "$agg" | awk -F'\t' -v k="APP-$n" '$1==k' | sort -k2,2 -k3,3 | _fmt "$H_ISSUE"
    ;;

  project|rollup)
    _pro_map >"$tmpdir/pro.tsv"
    [ -s "$tmpdir/pro.tsv" ] || die 5 "docs 에서 이슈→프로젝트 지도를 못 만들었습니다."
    joined="$(_by_issue | awk -F'\t' -v OFS='\t' -v mapfile="$tmpdir/pro.tsv" '
      BEGIN { while ((getline l < mapfile) > 0) { split(l, p, "\t"); pro[p[1]] = p[2] } close(mapfile) }
      { print (pro[$1] ? pro[$1] : "·"), $0 }')"
    if [ "$mode" = project ]; then
      printf '%s\n' "$joined" | awk -F'\t' -v OFS='\t' -v k="$target" '$1==k { $1=""; sub(/^\t/,""); print }' \
        | _fmt "$H_SUM"
    else
      printf '%s\n' "$joined" | awk -F'\t' -v OFS='\t' '
        { c[$1]+=1; s[$1]+=$4; i[$1]+=$5; o[$1]+=$6; a[$1]+=$7; b[$1]+=$8 }
        END { for (k in c) print k, c[k], s[k], i[k], o[k], a[k], b[k] }' \
        | sort -t- -k2 -n | _fmt "$H_PRO"
    fi
    ;;
esac

if [ $write -eq 1 ]; then
  mkdir -p "$store"
  metrics_tmp="$(mktemp "$store/.metrics.tsv.XXXXXX")" || die 2 "임시 집계 파일을 못 만듭니다: $store"
  { printf '# 이슈별\n%s\n' "$H_SUM"; _by_issue
    printf '\n# 이슈 × 레포 × 직군\n%s\n' "$H_ISSUE"; printf '%s\n' "$agg" | sort -t- -k2 -n
  } >"$metrics_tmp"
  mv "$metrics_tmp" "$store/metrics.tsv" || die 2 "집계 파일을 갱신하지 못했습니다: $store/metrics.tsv"
  printf '%s 에 썼습니다.\n' "$store/metrics.tsv" >&2
fi
