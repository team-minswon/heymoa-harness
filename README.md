# heymoa-harness

HeyMoa 팀의 **공통 하네스**. 기획·합의 문서 파이프라인과 개발 계측을 갖는다.

구현·테스트·코드 리뷰·PR 랜딩은 **각 레포의 하네스**가 갖는다. 여기는 그 앞뒤에 있는 것만 한다.

```
[기획·합의 — docs 레포]                     [구현 — 각 코드 레포]
  /moa:prd      결정 확인 → PRD → docs PR     /moa:issue   이슈 문맥 브리핑
       ↓ 팀원 GitHub 리뷰                     /moa:split   서브이슈로 쪼개기
  /moa:project  Linear 프로젝트 + 이슈들  ──▶  /moa:spec    결정 확인 → spec → docs PR
                                              /moa:plan    구현 계획
[언제든]  /moa:metrics  이슈·프로젝트별 시간·토큰   /moa:context  레포 판정 진단
```

## 설치

각 레포의 `.claude/settings.json` 에 아래를 **병합**한다. 기존 `extraKnownMarketplaces`·`enabledPlugins` 를 덮어쓰지 말고 키를 더한다.

```json
{
  "extraKnownMarketplaces": {
    "heymoa": {
      "source": { "source": "github", "repo": "team-minswon/heymoa-harness" }
    }
  },
  "enabledPlugins": { "moa@heymoa": true }
}
```

폴더를 신뢰하면 마켓플레이스가 자동으로 붙고 플러그인이 켜진다.

개발 중에는 로컬 경로로 붙인다.

```
/plugin marketplace add /Users/min/Projects/HeyMoa/heymoa-harness
```

## 무엇을 고치면 되나

| 바꾸고 싶은 것 | 어디 |
|---|---|
| 레포별 브랜치·검증 명령·plan 경로·Linear 라벨 | `registry/repos.json` |
| docs 레포에서 읽을 ref (경로별) | `registry/repos.json` 의 `docs.refs` |
| 산출물 저장 경로·양식·동기화 | 해당 `skills/<name>/SKILL.md`와 `references/` |
| 이슈 본문 규칙 | `skills/writing-an-issue/references/rules.md` |
| 이슈 상태·댓글 규칙 | `skills/picking-up-an-issue/references/tracking.md` |
| 각 단계가 하는 일 | `skills/` |
| 계측이 재는 것 | `scripts/metrics.sh` |

**`registry/repos.json` 이 레포 사실의 유일한 정본이다.** 같은 값을 rule 이나 skill 본문에 옮겨 적지 않는다. 사본은 반드시 어긋난다.

## 플러그인 구조

- `skills/` — 실행 절차를 소유한다. `SKILL.md`는 로딩 지침만 두고, 작업별 규칙·흐름·
  산출물 양식은 각 skill의 `references/`에 둔다
- `rules/` — 거의 모든 skill이 함께 쓰는 정본 경계와 문체 규칙만 둔다
- `hooks/` — 실행 귀속, transcript 계측, 자동 집계 상태를 관측한다

`commands/`는 위 skill을 호출하는 얇은 진입점입니다. 절차·양식·정본 규칙을 command에
복사하지 않습니다.

## 경계

- docs 레포에서 **쓰는 곳은 `projects/` 뿐**이다. `product/`·`architecture/`·`contracts/`·`adr/` 는 읽기만 한다. `scripts/docs-commit.sh` 가 이 경계를 강제한다.
- docs 레포의 **공유 체크아웃을 건드리지 않는다.** 별도 worktree 를 파서 쓰고 지운다.
- docs 는 워킹트리가 아니라 **원격 ref** 에서 읽는다. 남의 작업 브랜치에 체크아웃돼 있을 수 있다.

## docs 읽기

docs는 `scripts/docs-read.sh`로만 읽는다. 먼저 `scripts/repo-context.sh`로 현재 레포와
docs 위치를 확인하고, `--ls`·`--cat`·`--project`·`--prd`·`--spec` 중 목적에 맞는
명령을 쓴다. 출력과 함께 나온 `docs <ref> @ <SHA>`를 spec·plan에 남긴다.

전체 절차와 종료 코드 처리는 `rules/reading-docs.md`가 정본이다.

## 계측

hook 은 **어느 transcript 가 누구 것인지**만 기록한다. 토큰은 hook payload 에 오지 않아서 `scripts/metrics.sh` 가 transcript 를 훑어 집계한다.

```
~/.heymoa/runs/<run>/agents.tsv   hook 이 쌓는 귀속 기록
~/.heymoa/metrics.tsv             집계 결과 (이슈별 · 프로젝트별)
~/.heymoa/monitor.status          마지막 자동 집계 시각과 성공 여부
~/.heymoa/monitor.log             마지막 자동 집계 로그
```

`SessionStart`·`SubagentStop`·`Stop` hook은 귀속을 기록한다. 최상위 `Stop` hook은
`metrics.sh --write`도 비동기로 실행해 집계 파일과 모니터 상태를 갱신한다. hook은
세션을 막지 않고, 계측이 실패해도 `exit 0` 한다. 마지막 자동 집계 상태는
`/moa:metrics --status`로 본다.
