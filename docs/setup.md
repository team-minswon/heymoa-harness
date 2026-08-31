# 설치와 설정

이 문서 하나로 처음부터 끝까지 갑니다. 개념 설명은 [README](../README.md)에 있습니다.

- [1. 준비물](#1-준비물)
- [2. 저장소 배치](#2-저장소-배치)
- [3. Supabase 값 가져오기](#3-supabase-값-가져오기)
- [4. 설치](#4-설치)
- [5. 확인](#5-확인)
- [6. 갱신](#6-갱신)
- [7. 문제 해결](#7-문제-해결)

## 1. 준비물

| 도구 | 어디에 쓰나 | 확인 |
|---|---|---|
| Git | 원격 문서 조회, 브랜치·worktree 관리 | `git --version` |
| Bash | `scripts/*.sh` 실행 | `bash --version` |
| `jq` | manifest와 레포 레지스트리 조회 | `jq --version` |
| `curl` | Supabase 전송 | `curl --version` |
| `openssl` | workflow 구간 식별자 생성 | `openssl version` |
| `gh` | docs 브랜치 push와 PR 생성 | `gh auth status` |
| Claude Code 또는 Codex CLI | 하네스 실행 | `claude --version` · `codex --version` |

```bash
for c in git jq curl openssl gh; do command -v "$c" >/dev/null && echo "ok  $c" || echo "없음 $c"; done
```

`gh`는 설치만으로 부족하고 **인증까지** 필요합니다. `team-minswon/docs`에 브랜치를 push하고
PR을 만들 권한이 있어야 합니다.

```bash
gh auth status
```

Linear를 읽고 쓰는 단계에는 공식 Linear 플러그인 연결이 필요합니다. 인증이 없으면 문서
작성과 검토까지만 되고 Linear 단계에서 멈춥니다.

## 2. 저장소 배치

하네스는 현재 개발 레포와 docs 레포를 함께 씁니다. 같은 상위 디렉터리에 두는 것이 가장
간단합니다.

```text
HeyMoa/
├── docs/              ← team-minswon/docs
├── heymoa-harness/
├── heymoa-server/
├── heymoa-web/
├── heymoa-ai/
├── heymoa-infra/
└── heymoa-ontology/
```

이 배치면 아무 설정 없이 형제 디렉터리에서 서로를 찾습니다.

배치가 다르면 환경 변수로 알려 줍니다. 레지스트리에는 경로를 넣지 않습니다 — 레포가
무엇인지는 팀이 공유하지만 어디에 있는지는 사람마다 다르기 때문입니다.

| 변수 | 무엇 |
|---|---|
| `MOA_WORKSPACE_ROOT` | 레포들의 상위 경로. 한 번 지정하면 전부 여기서 찾습니다 |
| `MOA_DOCS_ROOT` | docs 레포만 따로 지정 |
| `MOA_REPO_ROOT_<대문자_이름>` | 레포 하나만 따로 지정 (`MOA_REPO_ROOT_HEYMOA_WEB`) |

우선순위는 `MOA_REPO_ROOT_*` → `MOA_WORKSPACE_ROOT` → 형제 디렉터리입니다. 찾은 경로는
`origin` remote로 확인한 뒤에만 씁니다.

**지정한 경로가 그 레포가 아니면 하네스는 멈춥니다.** 자동 탐색으로 넘어가면 오버라이드를
무시하고 엉뚱한 저장소에 쓰게 되기 때문입니다.

## 3. Supabase 값 가져오기

workflow 계측을 팀 공통 Supabase에 저장하려면 값 셋이 필요합니다. 계측을 안 쓸 거면 4로
건너뛰어도 설치는 됩니다.

| 값 | 무엇 |
|---|---|
| 프로젝트 URL | `https://<프로젝트ref>.supabase.co` |
| anon 키 | Legacy API Keys의 `anon` JWT |
| 팀원 식별자 | 계측 행에 남길 이름. 생략하면 Git 이메일 |

### 3-1. 대시보드에서 꺼냅니다

[supabase.com/dashboard](https://supabase.com/dashboard)에서 팀 프로젝트를 엽니다.

1. 왼쪽 아래 **Settings**(톱니바퀴)를 누릅니다.
2. **API Keys** 탭으로 갑니다.
3. **Legacy API Keys** 탭을 엽니다.
4. `anon` `public` 키를 복사합니다. `eyJ`로 시작하는 긴 JWT입니다.

프로젝트 URL은 같은 **Settings**의 **General**이나 상단 **Connect** 대화상자에 있습니다.
`https://<프로젝트ref>.supabase.co` 형태입니다.

### 3-2. 어느 키를 쓰나

현재 전송 스크립트는 `apikey` 헤더와 `Authorization: Bearer`에 **같은 값**을 보냅니다.
그래서 JWT여야 합니다.

| 키 | 쓰나 | 왜 |
|---|---|---|
| Legacy `anon` JWT | ✅ 이것을 씁니다 | RLS가 걸린 채로 읽고 씁니다 |
| `sb_publishable_...` | ❌ | JWT가 아니라 `Invalid JWT`가 납니다 |
| Legacy `service_role` | ❌ 배포 금지 | RLS를 우회합니다 |
| `sb_secret_...` | ❌ 배포 금지 | 같은 이유 |

Legacy 키는 2026년 말까지 유지된다고 공지돼 있습니다. 그 뒤에는 전송 스크립트를 새 키
형식에 맞게 고쳐야 합니다.

### 3-3. env 파일로 만듭니다

셸 기록에 키가 남지 않도록 파일로 넘깁니다.

```dotenv
# /secure/path/supabase.env
MOA_SUPABASE_URL=https://<프로젝트ref>.supabase.co
MOA_SUPABASE_KEY=eyJhbGciOi...
MOA_ACTOR=you@team.example
```

위자드는 아래 이름을 모두 알아봅니다. 다른 프로젝트의 `.env`를 그대로 넘겨도 됩니다.

| 저장할 값 | 알아보는 이름 |
|---|---|
| URL | `MOA_SUPABASE_URL` · `SUPABASE_URL` · `NEXT_PUBLIC_SUPABASE_URL` |
| anon 키 | `MOA_SUPABASE_KEY` · `SUPABASE_ANON_KEY` · `NEXT_PUBLIC_SUPABASE_ANON_KEY` |
| 식별자 | `MOA_ACTOR` |

`MOA_ACTOR`는 **모든 팀원이 설정하기를 권합니다.** 비어 있으면 Git email 로 떨어지는데, 같은
사람이 머신마다 다른 Git email 을 쓰면 계측에서 두 사람으로 집계됩니다. 팀에서 합의한 표시
이름 하나로 통일합니다.

### 3-4. 스키마가 적용돼 있어야 합니다

처음 붙이는 프로젝트면 Supabase SQL Editor에서
[`db/schema.sql`](../db/schema.sql)을 전체 실행합니다. 테이블 넷과 RLS policy를 만듭니다.
자세한 내용은 [Supabase 계측 운영](supabase-telemetry.md)에 있습니다.

## 4. 설치

```bash
git clone git@github.com:team-minswon/heymoa-harness.git
cd heymoa-harness
./scripts/install.sh
```

위자드가 다섯 가지를 묻습니다.

1. **Agent** — Claude Code / Codex / 둘 다
2. **Claude 스코프** — project(팀 권장) / user / local
3. **저장소 위치** — 상위 경로와 docs 경로
4. **Supabase** — 3에서 만든 env 파일 경로를 넣거나 `paste`로 붙여넣기
5. **확인** — 적용할 설정을 보여주고 승인을 받습니다

비대화형으로 돌리려면 이렇게 합니다.

```bash
./scripts/install.sh --agent both --claude-scope project \
  --root ~/Projects/HeyMoa --docs-root ~/Projects/HeyMoa/docs \
  --env-file /secure/path/supabase.env --yes
```

설치가 끝나면 이렇게 남습니다.

```text
~/.heymoa/
├── config          MOA_WORKSPACE_ROOT · MOA_DOCS_ROOT
├── credentials     Supabase URL · 키 · actor  (chmod 600)
├── bin/            moa-setup · moa-transition · moa-repo-context 등
├── moa -> <레포>   플러그인 심링크
└── workflow/       상태와 전송 대기 spool
```

**새 Agent 세션을 시작해야 적용됩니다.**

## 5. 확인

```bash
$HOME/.heymoa/bin/moa-setup --show    # 저장된 설정 (키는 마스킹)
$HOME/.heymoa/bin/moa-setup --check   # docs origin과 Supabase 테이블 넷 검사
```

레포 안에서 문맥이 잡히는지 봅니다.

```bash
$HOME/.heymoa/bin/moa-repo-context
$HOME/.heymoa/bin/moa-repo-context --root heymoa-web   # 다른 레포 위치
```

Agent에서 플러그인이 보이는지 확인합니다.

```bash
claude plugin list | grep moa@heymoa
codex plugin list  | grep moa@heymoa
```

Claude에서 `/moa:context`가 뜨면 끝입니다.

## 6. 갱신

하네스가 바뀌면 다시 가져와야 합니다.

```bash
git -C <하네스 경로> pull
claude plugin marketplace update heymoa
claude plugin update moa@heymoa
```

**Claude는 캐시를 버전 문자열로 가릅니다.** `.claude-plugin/plugin.json`의 `version`이
그대로면 내용이 바뀌어도 옛 사본을 계속 씁니다. 하네스를 고쳤으면 버전을 올려서 커밋하세요.

Codex는 마켓플레이스가 레포를 직접 가리켜서 `git pull`만으로 반영됩니다.

설정만 다시 넣을 때는 위자드를 그대로 씁니다. 플러그인은 건드리지 않습니다.

```bash
$HOME/.heymoa/bin/moa-setup --env-file /secure/path/key-update.env --yes
```

## 7. 문제 해결

### `docs 레포를 못 찾았습니다` (exit 4)

형제 디렉터리에 `docs`가 없거나, 있어도 `origin`이 `team-minswon/docs`가 아닙니다.
`MOA_DOCS_ROOT`를 절대경로로 주거나 클론 위치를 옮깁니다.

`MOA_DOCS_ROOT`를 지정했는데도 이 오류가 나면 그 경로가 docs 레포가 아니라는 뜻입니다.
하네스는 이때 자동 탐색으로 넘어가지 않습니다.

### `레지스트리에 없는 레포입니다` (exit 3)

[`registry/repos.json`](../registry/repos.json)에 그 레포가 없습니다. 필드는
[`rules/repo-registry.md`](../rules/repo-registry.md)가 설명합니다. 값을 확인할 수 없는
선택 필드는 `null`로 두고, 임의의 기본값을 넣지 않습니다.

### `Supabase의 <테이블> 테이블을 읽지 못했습니다`

[`db/schema.sql`](../db/schema.sql)이 적용되지 않았거나 RLS policy가 빠졌습니다. RLS만 켜고
policy가 없으면 전송이 막힙니다.

### `Invalid JWT`

`sb_publishable_...` 키를 넣은 경우입니다. Legacy API Keys 탭의 `anon` JWT로 바꿉니다.

### 계측이 Supabase에 안 올라감

`~/.heymoa/credentials`가 없으면 전송이 조용히 건너뛰어지고 spool만 쌓입니다. 실패해도
작업을 막지 않도록 그렇게 설계돼 있습니다.

```bash
wc -l ~/.heymoa/workflow/spool.jsonl      # 밀린 줄 수
$HOME/.heymoa/bin/moa-setup --check       # 연결 확인
$HOME/.heymoa/bin/moa-transition flush    # 밀린 것 전송
```

### Claude에서 새 스킬이 안 보임

캐시가 옛 버전에 묶여 있습니다. [6. 갱신](#6-갱신)을 따르고 Agent를 재시작합니다.
project 스코프로 설치했다면 그 프로젝트 디렉터리에서 `claude plugin update`를 돌립니다.

### 그 밖의 종료 코드

| 코드 | 뜻 |
|---|---|
| `2` | 인자·필수 도구·상태 이름 문제 |
| `3` | 레지스트리에 없는 레포 |
| `4` | docs 또는 대상 레포를 못 찾음 |
| `5` | 요청한 문서·ref가 없음 |
| `6` | docs 쓰기 경계 위반 |
| `7` | docs worktree·Git·PR 처리 실패 |
