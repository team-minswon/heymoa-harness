# docs 레포를 읽는 법

**`scripts/docs-read.sh` 로만 읽습니다. Read 도구로 `../docs` 아래를 여는 것은 금지입니다.**

규칙은 이 한 줄이고, 나머지는 왜 그런지입니다.

## 왜 워킹트리를 읽으면 안 되나

옆에 있는 `docs` 폴더는 **남의 작업 브랜치에 체크아웃돼 있을 수 있습니다.** 지금도
`docs/app-102/chat-agent-contract`·`feature/app-278-decisions` 같은 브랜치가 살아 있고,
사람이 그 창에서 편집 중일 수 있습니다.

실제로 그것 때문에 낡은 스키마로 설계를 한 번 썼습니다. 파일은 분명히 거기 있었고
내용도 그럴듯했는데, `main` 에 들어간 계약 변경이 그 브랜치에는 없었습니다.

## 왜 매번 fetch 하나

**`origin/main` ref 자체도 낡습니다.** 마지막으로 fetch 한 시점에 굳어 있습니다.

안 하면 병합된 계약 변경이 안 보여서, 우리 코드가 계약을 어긴 것처럼 보입니다.
그렇게 진단해서 없는 문제를 남의 레포에 이슈로 팔 뻔한 적이 있습니다.

캐시를 두고 싶어지지만 두지 마세요. 그 캐시가 정확히 이 사고를 재현합니다.
0.5초 값을 합니다.

## 왜 `core.quotepath=false` 인가

docs 의 프로젝트 폴더 이름이 한글입니다 (`PRO-15-관측-스택-Grafana-이관`).
이 옵션이 없으면 git 이 경로를 `"projects/PRO-15-\352\264\200..."` 로 이스케이프해서
냅니다. 실측입니다.

```
git ls-tree -r --name-only origin/main | grep -c '^projects/'                       →   1
git -c core.quotepath=false ls-tree -r --name-only origin/main | grep -c '^projects/' → 144
```

**빈 결과가 아니라 틀린 결과가 나옵니다.** 그래서 못 알아챕니다. `ls-tree` 만이 아니라
`diff --cached --name-only` 도 같습니다 — 이 하네스의 쓰기 경계 검사가 그것 때문에
한 번 틀렸습니다.

## 어느 ref 를 읽나

경로마다 다릅니다. `registry/repos.json` 의 `docs.refs` 가 정하고, 경로 접두사가
**가장 긴** 항목이 이깁니다. 지금은 `architecture/` 만 `origin/refactor/tech` 이고
나머지는 `origin/main` 입니다. 문서 재구조화가 끝나면 그 줄이 사라집니다.

**ref 를 스킬 본문에 적지 마세요.** 레지스트리가 정본이고, 사본은 반드시 어긋납니다.

## 읽은 자리를 남깁니다

`docs-read.sh` 는 어느 ref 의 어느 SHA 에서 읽었는지를 **항상 stderr 로** 냅니다.

```
docs origin/main @ 3627661
```

이 값을 spec·plan 머리에 박습니다. 그래야 나중에 "그때 무엇을 보고 쓴 문서인가"가
대조됩니다. 지금은 그 대조 수단이 아예 없어서, 낡은 spec 위에 쌓은 plan 을 알아볼
방법이 없습니다.

## 쓰기는 읽기와 다릅니다

읽기는 `docs-read.sh`, 쓰기는 `docs-commit.sh` 입니다. 쓰기는 **`projects/` 밖으로
나갈 수 없습니다** — `product/`·`architecture/`·`contracts/`·`adr/` 는 정본이고
사람이 고칩니다. `docs-commit.sh` 가 스테이징 목록을 보고 막습니다.
