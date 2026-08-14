# heymoa-harness

HeyMoa 팀의 **공통 하네스**. 기획·합의 문서 파이프라인과 개발 계측을 갖는다.

구현·테스트·코드 리뷰·PR 랜딩은 **각 레포의 하네스**가 갖는다. 여기는 그 앞뒤에 있는 것만 한다.

```
[기획·합의 — docs 레포]                     [구현 — 각 코드 레포]
  /moa:prd      grill → PRD → docs PR         /moa:issue   이슈 문맥 브리핑
       ↓ 팀원 GitHub 리뷰                     /moa:split   서브이슈로 쪼개기
  /moa:project  Linear 프로젝트 + 이슈들  ──▶  /moa:spec    grill → spec → docs PR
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
| PRD·spec·plan 양식 | `templates/` |
| 이슈 본문·상태 전이 규칙 | `rules/` |
| 각 단계가 하는 일 | `skills/` |
| 계측이 재는 것 | `scripts/metrics.sh` |

**`registry/repos.json` 이 레포 사실의 유일한 정본이다.** 같은 값을 rule 이나 skill 본문에 옮겨 적지 않는다. 사본은 반드시 어긋난다.

## 경계

- docs 레포에서 **쓰는 곳은 `projects/` 뿐**이다. `product/`·`architecture/`·`contracts/`·`adr/` 는 읽기만 한다. `scripts/docs-commit.sh` 가 이 경계를 강제한다.
- docs 레포의 **공유 체크아웃을 건드리지 않는다.** 별도 worktree 를 파서 쓰고 지운다.
- docs 는 워킹트리가 아니라 **원격 ref** 에서 읽는다. 남의 작업 브랜치에 체크아웃돼 있을 수 있다.

## 계측

hook 은 **어느 transcript 가 누구 것인지**만 기록한다. 토큰은 hook payload 에 오지 않아서 `scripts/metrics.sh` 가 transcript 를 훑어 집계한다.

```
~/.heymoa/runs/<run>/agents.tsv   hook 이 쌓는 귀속 기록
~/.heymoa/metrics.tsv             집계 결과 (이슈별 · 프로젝트별)
```

hook 은 전부 `async` 라 세션을 막지 않고, 무슨 일이 있어도 `exit 0` 한다.
