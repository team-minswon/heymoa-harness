#!/usr/bin/env bash
# HeyMoa 하네스를 설치하고 팀 공통 경로·계측 설정을 구성합니다.

set -uo pipefail
umask 077

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
config_dir="${MOA_CONFIG_DIR:-$HOME/.heymoa}"
config_file="$config_dir/config"
credentials_file="$config_dir/credentials"

agent=""
claude_scope="project"
workspace_root=""
docs_root=""
env_file=""
assume_yes=false
reinstall=false
configure_only=false
mode=install

die() { printf '❌ 오류: %s\n' "$1" >&2; exit "${2:-1}"; }
note() { printf '  ⚠️ %s\n' "$1"; }

usage() {
  cat <<'EOF'
사용법: ./scripts/install.sh [옵션]

옵션:
  --agent claude|codex|both      설치할 Agent
  --claude-scope project|user|local
  --root PATH                    HeyMoa 저장소들의 상위 디렉터리
  --docs-root PATH               docs 저장소 경로
  --env-file PATH                Supabase 설정을 읽을 env 파일
  --yes                          미리보기 뒤 확인을 생략
  --reinstall                    플러그인과 launcher까지 다시 설치
  --check                        저장된 경로·Supabase 연결 검사
  --show                         저장된 설정 표시(secret 마스킹)
  -h, --help                     도움말

secret 값은 셸 기록에 남지 않도록 옵션으로 직접 받지 않습니다.
EOF
}

read_config() {
  [ -r "$config_file" ] || return 0
  while IFS='=' read -r key value; do
    case "$key" in
      MOA_WORKSPACE_ROOT) [ -n "$workspace_root" ] || workspace_root="$value" ;;
      MOA_DOCS_ROOT) [ -n "$docs_root" ] || docs_root="$value" ;;
    esac
  done <"$config_file"
}

read_credentials() {
  supabase_url="${MOA_SUPABASE_URL:-}"
  supabase_key="${MOA_SUPABASE_KEY:-}"
  actor="${MOA_ACTOR:-}"
  [ -r "$credentials_file" ] || return 0
  while IFS='=' read -r key value; do
    case "$key" in
      MOA_SUPABASE_URL) [ -n "$supabase_url" ] || supabase_url="$value" ;;
      MOA_SUPABASE_KEY) [ -n "$supabase_key" ] || supabase_key="$value" ;;
      MOA_ACTOR) [ -n "$actor" ] || actor="$value" ;;
    esac
  done <"$credentials_file"
}

read_env_file() {
  local file="$1" key value
  [ -r "$file" ] || die "설정 파일을 읽을 수 없습니다: $file"
  while IFS='=' read -r key value; do
    key="${key#export }"
    value="${value%$'\r'}"
    case "$value" in
      \"*\") value="${value#\"}"; value="${value%\"}" ;;
      \'*\') value="${value#\'}"; value="${value%\'}" ;;
    esac
    case "$key" in
      MOA_SUPABASE_URL|SUPABASE_URL|NEXT_PUBLIC_SUPABASE_URL) supabase_url="$value" ;;
      MOA_SUPABASE_KEY|SUPABASE_ANON_KEY|NEXT_PUBLIC_SUPABASE_ANON_KEY) supabase_key="$value" ;;
      MOA_ACTOR) actor="$value" ;;
    esac
  done <"$file"
}

mask() {
  local value="$1" length="${#1}"
  if [ "$length" -le 10 ]; then printf '%s' '********'; return; fi
  printf '%s…%s' "${value:0:5}" "${value: -4}"
}

validate_docs() {
  local remote
  [ -d "$docs_root" ] || die "docs 디렉터리가 없습니다: $docs_root"
  remote="$(git -C "$docs_root" remote get-url origin 2>/dev/null)" \
    || die "docs가 Git 저장소가 아니거나 origin이 없습니다: $docs_root"
  case "$remote" in
    *team-minswon/docs*) ;;
    *) die "docs origin이 team-minswon/docs가 아닙니다: $remote" ;;
  esac
}

validate_supabase() {
  local table
  [ -n "$supabase_url" ] || die "MOA_SUPABASE_URL이 없습니다."
  [ -n "$supabase_key" ] || die "MOA_SUPABASE_KEY가 없습니다."
  supabase_url="${supabase_url%/}"
  for table in session interval interval_skill interval_subagent; do
    curl -fsS "$supabase_url/rest/v1/$table?select=*&limit=1" \
      -H "apikey: $supabase_key" -H "Authorization: Bearer $supabase_key" >/dev/null \
      || die "Supabase의 $table 테이블을 읽지 못했습니다. db/schema.sql 적용 여부를 확인하세요."
  done
}

show_settings() {
  read_config
  read_credentials
  printf 'MOA_WORKSPACE_ROOT=%s\n' "${workspace_root:-(미설정)}"
  printf 'MOA_DOCS_ROOT=%s\n' "${docs_root:-(미설정)}"
  printf 'MOA_SUPABASE_URL=%s\n' "${supabase_url:-(미설정)}"
  if [ -n "$supabase_key" ]; then
    printf 'MOA_SUPABASE_KEY=%s\n' "$(mask "$supabase_key")"
  else
    printf 'MOA_SUPABASE_KEY=(미설정)\n'
  fi
  printf 'MOA_ACTOR=%s\n' "${actor:-(미설정)}"
}

check_settings() {
  local launcher
  read_config
  read_credentials
  [ -n "$workspace_root" ] && [ -d "$workspace_root" ] \
    || die "저장된 HeyMoa 상위 경로가 없습니다. moa-setup을 다시 실행하세요."
  validate_docs
  for launcher in moa-setup moa-transition moa-repo-context; do
    [ -x "$config_dir/bin/$launcher" ] || die "실행 명령이 없습니다: $config_dir/bin/$launcher"
  done
  validate_supabase
  printf '✅ 설정 검사를 통과했습니다.\n'
}

prompt_choice() {
  local answer
  printf '\n1. 🤖 설치 Agent 선택\n  1) Claude Code\n  2) Codex\n  3) 둘 다\n'
  read -r -p '선택 [3]: ' answer
  case "${answer:-3}" in 1) agent=claude ;; 2) agent=codex ;; 3) agent=both ;; *) die "Agent 선택은 1, 2, 3 중 하나여야 합니다." ;; esac
  if [ "$agent" = claude ] || [ "$agent" = both ]; then
    printf '\n2. 📦 Claude 설치 스코프 확인\n  1) project (팀 권장)\n  2) user\n  3) local\n'
    read -r -p '선택 [1]: ' answer
    case "${answer:-1}" in 1) claude_scope=project ;; 2) claude_scope=user ;; 3) claude_scope=local ;; *) die "스코프 선택은 1, 2, 3 중 하나여야 합니다." ;; esac
  fi
}

prompt_paths() {
  local answer default_root default_docs
  default_root="${workspace_root:-$(cd "$here/.." && pwd)}"
  printf '\n3. 📁 저장소 위치 확인\n'
  read -r -p "HeyMoa 상위 경로 [$default_root]: " answer
  workspace_root="${answer:-$default_root}"
  default_docs="${docs_root:-$workspace_root/docs}"
  read -r -p "docs 경로 [$default_docs]: " answer
  docs_root="${answer:-$default_docs}"
}

prompt_credentials() {
  local answer pasted
  printf '\n4. 🔐 Supabase 환경 설정\n'
  printf 'env 파일 경로를 입력하거나 paste를 입력해 직접 붙여넣으세요.\n'
  read -r -p '설정 방식 [기존 설정 사용]: ' answer
  if [ "$answer" = paste ]; then
    pasted="$(mktemp)" || die "임시 설정 파일을 만들지 못했습니다."
    printf 'KEY=VALUE 줄을 붙여넣고 빈 줄로 끝내세요.\n'
    while IFS= read -r answer && [ -n "$answer" ]; do printf '%s\n' "$answer" >>"$pasted"; done
    read_env_file "$pasted"
    rm -f "$pasted"
  elif [ -n "$answer" ]; then
    read_env_file "$answer"
  fi
}

write_config() {
  local tmp
  tmp="$(mktemp "$config_dir/.config.XXXXXX")" || die "임시 설정 파일을 만들지 못했습니다."
  printf 'MOA_WORKSPACE_ROOT=%s\nMOA_DOCS_ROOT=%s\n' "$workspace_root" "$docs_root" >"$tmp"
  mv "$tmp" "$config_file"
}

write_credentials() {
  local tmp
  tmp="$(mktemp "$config_dir/.credentials.XXXXXX")" || die "임시 credentials 파일을 만들지 못했습니다."
  printf 'MOA_SUPABASE_URL=%s\nMOA_SUPABASE_KEY=%s\nMOA_ACTOR=%s\n' \
    "$supabase_url" "$supabase_key" "$actor" >"$tmp"
  chmod 600 "$tmp"
  mv "$tmp" "$credentials_file"
}

write_settings() {
  mkdir -p "$config_dir" || die "설정 디렉터리를 만들지 못했습니다: $config_dir"
  write_config
  write_credentials
}

install_plugins() {
  if [ "$agent" = claude ] || [ "$agent" = both ]; then
    claude plugin marketplace add team-minswon/heymoa-harness \
      || note "Claude marketplace가 이미 있으면 이 경고는 무시할 수 있습니다."
    claude plugin install moa@heymoa --scope "$claude_scope" \
      || die "Claude 플러그인을 설치하지 못했습니다. claude plugin list를 확인하세요."
  fi
  if [ "$agent" = codex ] || [ "$agent" = both ]; then
    codex plugin marketplace add team-minswon/heymoa-harness \
      || note "Codex marketplace가 이미 있으면 이 경고는 무시할 수 있습니다."
    codex plugin add moa@heymoa \
      || die "Codex 플러그인을 설치하지 못했습니다. codex plugin list를 확인하세요."
  fi
}

while [ $# -gt 0 ]; do
  case "$1" in
    --agent) agent="${2:-}"; shift 2 ;;
    --claude-scope) claude_scope="${2:-}"; shift 2 ;;
    --root) workspace_root="${2:-}"; shift 2 ;;
    --docs-root) docs_root="${2:-}"; shift 2 ;;
    --env-file) env_file="${2:-}"; shift 2 ;;
    --yes) assume_yes=true; shift ;;
    --reinstall) reinstall=true; shift ;;
    --check) mode=check; shift ;;
    --show) mode=show; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "알 수 없는 옵션입니다: $1" ;;
  esac
done

case "$mode" in show) show_settings; exit 0 ;; check) check_settings; exit 0 ;; esac

command -v git >/dev/null 2>&1 || die "git가 필요합니다."
command -v jq >/dev/null 2>&1 || die "jq가 필요합니다."
command -v curl >/dev/null 2>&1 || die "curl이 필요합니다."
command -v openssl >/dev/null 2>&1 || die "openssl이 필요합니다."

read_config
read_credentials
if [ "$reinstall" != true ] && [ -r "$config_file" ] && [ -x "$config_dir/bin/moa-setup" ]; then
  configure_only=true
  printf '🔧 기존 설치: 설정만 갱신합니다. 플러그인 재설치는 --reinstall을 사용하세요.\n'
fi

if [ "$configure_only" != true ]; then
  if [ -z "$agent" ]; then
    [ "$assume_yes" != true ] || die "--yes를 쓸 때는 --agent가 필요합니다."
    prompt_choice
  fi
  case "$agent" in claude|codex|both) ;; *) die "--agent는 claude, codex, both 중 하나여야 합니다." ;; esac
  case "$claude_scope" in project|user|local) ;; *) die "--claude-scope는 project, user, local 중 하나여야 합니다." ;; esac
  if [ "$agent" = claude ] || [ "$agent" = both ]; then
    command -v claude >/dev/null 2>&1 || die "claude CLI가 PATH에 없습니다."
  fi
  if [ "$agent" = codex ] || [ "$agent" = both ]; then
    command -v codex >/dev/null 2>&1 || die "codex CLI가 PATH에 없습니다."
  fi
  [ "$reinstall" != true ] || printf '♻️ 전체 재설치: 플러그인과 launcher를 갱신합니다.\n'
fi

[ -n "$env_file" ] && read_env_file "$env_file"
if [ "$assume_yes" = true ]; then
  [ -n "$workspace_root" ] || die "--yes를 쓸 때는 --root가 필요합니다."
  [ -n "$docs_root" ] || die "--yes를 쓸 때는 --docs-root가 필요합니다."
else
  prompt_paths
  prompt_credentials
fi
[ -n "$actor" ] || actor="$(git config --global user.email 2>/dev/null)"
[ -n "$actor" ] || actor="$(git config user.email 2>/dev/null)"
[ -n "$actor" ] || actor=unknown

validate_docs
[ -d "$workspace_root" ] || die "HeyMoa 상위 디렉터리가 없습니다: $workspace_root"
[ -n "$supabase_url" ] || die "Supabase URL이 없습니다."
[ -n "$supabase_key" ] || die "Supabase anon 키가 없습니다."

printf '\n5. ✅ 적용할 설정 확인\n'
if [ "$configure_only" = true ]; then
  printf '  모드: 설정 갱신\n'
else
  printf '  Agent: %s\n  Claude scope: %s\n' "$agent" "$claude_scope"
fi
printf '  HeyMoa root: %s\n  docs: %s\n  Supabase: %s\n  actor: %s\n' \
  "$workspace_root" "$docs_root" "$supabase_url" "$actor"
if [ "$assume_yes" != true ]; then
  read -r -p '이 설정을 적용할까요? [Y/n]: ' answer
  case "${answer:-Y}" in Y|y|yes|YES) ;; *) printf 'ℹ️ 설치를 취소했습니다.\n'; exit 0 ;; esac
fi

if [ "$configure_only" != true ]; then install_plugins; fi
mkdir -p "$config_dir" || die "설정 디렉터리를 만들지 못했습니다: $config_dir"
if [ "$configure_only" = true ] && [ "$assume_yes" = true ]; then
  write_credentials
else
  write_settings
fi
if [ "$configure_only" != true ]; then
  MOA_LAUNCHER_DIR="$config_dir/bin" MOA_INSTALL_ROOT="$config_dir" \
    "$here/scripts/transition.sh" register-launchers >/dev/null
fi
validate_supabase
MOA_WORKFLOW_DIR="$config_dir/workflow" "$here/scripts/transition.sh" flush >/dev/null 2>&1 || true

printf '\n✅ 설치가 끝났습니다. 새 Agent 세션을 시작하세요.\n'
printf '설정 확인: %s/bin/moa-setup --show\n' "$config_dir"
printf '연결 검사: %s/bin/moa-setup --check\n' "$config_dir"
