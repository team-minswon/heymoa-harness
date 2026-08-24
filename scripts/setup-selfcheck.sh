#!/usr/bin/env bash
# 설치 위자드의 사용자 관찰 가능 동작을 격리된 HOME에서 확인합니다.

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

test_home="$tmp/home"
team_root="$tmp/HeyMoa"
docs_root="$team_root/docs"
fake_bin="$tmp/bin"
cli_log="$tmp/cli.log"
env_file="$tmp/supabase.env"
mkdir -p "$test_home" "$docs_root" "$fake_bin"

git -C "$docs_root" init -q
git -C "$docs_root" remote add origin git@github.com:team-minswon/docs.git

for cli in claude codex; do
  printf '%s\n' '#!/usr/bin/env bash' \
    '[ "${MOA_TEST_CLI_FAIL:-}" != "$(basename "$0")" ] || exit 1' \
    'printf '\''%s %s\n'\'' "$(basename "$0")" "$*" >>"${MOA_TEST_CLI_LOG:?}"' \
    >"$fake_bin/$cli"
  chmod +x "$fake_bin/$cli"
done
printf '%s\n' '#!/usr/bin/env bash' 'printf '\''[]\n'\''' >"$fake_bin/curl"
chmod +x "$fake_bin/curl"

printf '%s\n' \
  'NEXT_PUBLIC_SUPABASE_URL=https://example.supabase.co' \
  'SUPABASE_ANON_KEY=test-secret-key' \
  'MOA_ACTOR=wizard-test' >"$env_file"

HOME="$test_home" PATH="$fake_bin:$PATH" MOA_TEST_CLI_LOG="$cli_log" \
  "$here/scripts/install.sh" \
    --agent both --claude-scope project --root "$team_root" \
    --docs-root "$docs_root" --env-file "$env_file" --yes >"$tmp/install.out"

grep -qx "MOA_WORKSPACE_ROOT=$team_root" "$test_home/.heymoa/config"
grep -qx "MOA_DOCS_ROOT=$docs_root" "$test_home/.heymoa/config"
grep -qx 'MOA_SUPABASE_URL=https://example.supabase.co' "$test_home/.heymoa/credentials"
grep -qx 'MOA_SUPABASE_KEY=test-secret-key' "$test_home/.heymoa/credentials"
grep -qx 'MOA_ACTOR=wizard-test' "$test_home/.heymoa/credentials"
[ "$(stat -c '%a' "$test_home/.heymoa/credentials")" = 600 ]
grep -qx 'claude plugin marketplace add team-minswon/heymoa-harness' "$cli_log"
grep -qx 'claude plugin install moa@heymoa --scope project' "$cli_log"
grep -qx 'codex plugin marketplace add team-minswon/heymoa-harness' "$cli_log"
grep -qx 'codex plugin add moa@heymoa' "$cli_log"
[ -x "$test_home/.heymoa/bin/moa-setup" ]

HOME="$test_home" PATH="$fake_bin:$PATH" "$test_home/.heymoa/bin/moa-setup" --show >"$tmp/show.out"
grep -q 'MOA_SUPABASE_KEY=test-…-key' "$tmp/show.out"
! grep -q 'test-secret-key' "$tmp/show.out"

HOME="$test_home" PATH="$fake_bin:$PATH" "$test_home/.heymoa/bin/moa-setup" --check >"$tmp/check.out" 2>"$tmp/check.err"
grep -q '✅ 설정 검사를 통과했습니다' "$tmp/check.out"
[ ! -s "$tmp/check.err" ]

# 기존 설치에서는 플러그인과 launcher를 다시 건드리지 않고 전달한 env 값만 갱신합니다.
env_update="$tmp/supabase-update.env"
printf '%s\n' 'SUPABASE_ANON_KEY=rotated-secret-key' >"$env_update"
config_before="$(cksum "$test_home/.heymoa/config")"
config_inode_before="$(stat -c '%i' "$test_home/.heymoa/config")"
launcher_before="$(cksum "$test_home/.heymoa/bin/moa-transition")"
: >"$cli_log"
HOME="$test_home" PATH="$fake_bin:$PATH" MOA_TEST_CLI_LOG="$cli_log" \
  "$test_home/.heymoa/bin/moa-setup" --env-file "$env_update" --yes >"$tmp/update.out"
[ "$config_before" = "$(cksum "$test_home/.heymoa/config")" ]
[ "$config_inode_before" = "$(stat -c '%i' "$test_home/.heymoa/config")" ]
[ "$launcher_before" = "$(cksum "$test_home/.heymoa/bin/moa-transition")" ]
[ ! -s "$cli_log" ]
grep -qx 'MOA_SUPABASE_URL=https://example.supabase.co' "$test_home/.heymoa/credentials"
grep -qx 'MOA_SUPABASE_KEY=rotated-secret-key' "$test_home/.heymoa/credentials"
grep -qx 'MOA_ACTOR=wizard-test' "$test_home/.heymoa/credentials"
grep -q '기존 설치: 설정만 갱신' "$tmp/update.out"

# 플러그인과 launcher 재설치는 명시한 경우에만 수행합니다.
: >"$cli_log"
HOME="$test_home" PATH="$fake_bin:$PATH" MOA_TEST_CLI_LOG="$cli_log" \
  "$test_home/.heymoa/bin/moa-setup" --reinstall --agent both --claude-scope project \
    --root "$team_root" --docs-root "$docs_root" --yes >"$tmp/reinstall.out"
grep -qx 'claude plugin install moa@heymoa --scope project' "$cli_log"
grep -qx 'codex plugin add moa@heymoa' "$cli_log"
grep -q '전체 재설치' "$tmp/reinstall.out"

# 재실행은 저장값을 기본값으로 쓰되 경로와 Supabase 입력 단계를 다시 보여줘야 합니다.
other_root="$tmp/OtherHeyMoa"
other_docs="$other_root/docs"
mkdir -p "$other_docs"
git -C "$other_docs" init -q
git -C "$other_docs" remote add origin git@github.com:team-minswon/docs.git
printf '%s\n%s\n\n\n' "$other_root" "$other_docs" | \
  HOME="$test_home" PATH="$fake_bin:$PATH" MOA_TEST_CLI_LOG="$cli_log" \
    "$test_home/.heymoa/bin/moa-setup" >"$tmp/reconfigure.out"
grep -qx "MOA_WORKSPACE_ROOT=$other_root" "$test_home/.heymoa/config"
grep -qx "MOA_DOCS_ROOT=$other_docs" "$test_home/.heymoa/config"
grep -q '4. 🔐 Supabase 환경 설정' "$tmp/reconfigure.out"

# 옵션을 모르는 신규 팀원도 Agent → 경로 → 환경 설정 → 확인 순서로 끝낼 수 있어야 합니다.
wizard_home="$tmp/wizard-home"
mkdir -p "$wizard_home"
printf '2\n%s\n%s\n%s\n\n' "$team_root" "$docs_root" "$env_file" | \
  HOME="$wizard_home" PATH="$fake_bin:$PATH" MOA_TEST_CLI_LOG="$cli_log" \
    "$here/scripts/install.sh" >"$tmp/wizard.out"
grep -q '1. 🤖 설치 Agent 선택' "$tmp/wizard.out"
grep -q '3. 📁 저장소 위치 확인' "$tmp/wizard.out"
grep -q '4. 🔐 Supabase 환경 설정' "$tmp/wizard.out"
grep -q '5. ✅ 적용할 설정 확인' "$tmp/wizard.out"
grep -q '✅ 설치가 끝났습니다' "$tmp/wizard.out"
[ -x "$wizard_home/.heymoa/bin/moa-setup" ]

# Agent CLI가 실제 설치를 거부했는데 설정만 남기며 성공했다고 해서는 안 됩니다.
failed_home="$tmp/failed-home"
mkdir -p "$failed_home"
if HOME="$failed_home" PATH="$fake_bin:$PATH" MOA_TEST_CLI_LOG="$cli_log" MOA_TEST_CLI_FAIL=codex \
  "$here/scripts/install.sh" --agent codex --root "$team_root" --docs-root "$docs_root" \
    --env-file "$env_file" --yes >"$tmp/failed.out" 2>"$tmp/failed.err"; then
  printf 'Codex 설치 실패를 성공으로 처리했습니다.\n' >&2
  exit 1
fi
grep -q '⚠️' "$tmp/failed.out"
grep -q '❌ 오류:' "$tmp/failed.err"
[ ! -e "$failed_home/.heymoa/credentials" ]
