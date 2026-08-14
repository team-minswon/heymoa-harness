# 레포 레지스트리

`registry/repos.json` 이 **레포 사실의 유일한 정본**입니다. 여기 있는 값을 스킬이나
다른 rule 본문에 옮겨 적지 마세요. 사본은 반드시 어긋납니다.

값을 꺼낼 때는 `scripts/repo-context.sh` 를 부릅니다. 직접 `jq` 로 파는 것도 안 됩니다 —
레포 판정 규칙이 두 벌이 됩니다.

```bash
${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh              # 전부
${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh MOA_VERIFY   # 하나만
```

## 레포를 어떻게 알아보나

**git remote URL 이 1순위입니다.** 디렉터리 이름으로 잡으면 워크트리에서 깨집니다 —
워크트리 폴더는 브랜치 이름을 따는 일이 많습니다. remote 가 아직 없는 새 레포만
폴더 이름으로 갑니다.

**모르는 레포를 만나면 `exit 3` 으로 죽습니다.** 기본값을 지어내지 않습니다.
조용한 기본값은 잘못된 라벨과 브랜치를 만들고, 그건 Linear 에 흔적으로 남아
사람이 지워야 합니다. 죽는 대신 무엇을 레지스트리에 더하라고 알려줍니다.

## 레포마다 다른 것

| 필드 | 무엇을 정하나 |
|---|---|
| `integrationBranch` | 부모가 없는 이슈의 브랜치가 갈라져 나오는 자리 |
| `linearLabel` | 이슈를 찾고 만들 때 붙이는 라벨. `null` 이면 라벨 없이 |
| `branchHierarchy` | `true` 면 자식 이슈의 브랜치가 부모 이슈 브랜치에서 갈라집니다 |
| `usesPullRequests` | `false` 인 레포는 PR 이 없어서 `verify` 가 유일한 관문입니다 |
| `planPath` | plan 문서가 사는 자리. `{n}` 은 이슈 번호, `{slug}` 는 브랜치 슬러그 |
| `verify` | 그 레포에서 "다 됐다"를 판정하는 명령 전문 |
| `pathAliases` | 계측이 옛 경로를 같은 레포로 세게 하는 이름들 |
| `note` | 그 레포에서 자주 틀리는 자리. 스킬이 사람에게 그대로 전합니다 |

## 레포마다 같은 것

조직 표준은 최상위 `convention` 에 한 벌만 있습니다.

- 브랜치 `{type}/app-{n}/{slug}` — 식별자는 **영어만**
- PR 제목 `[APP-{n}] {title}` — **명사형으로 끝냅니다.** 서술어는 본문에
- PR 본문 `Closes APP-{n}`
- 커밋 제목에 이슈 키는 **선택**입니다. 번호는 브랜치와 PR 이 답니다

## 새 레포를 더할 때

`repos` 에 항목을 하나 더하고 위 7개를 채웁니다. 모르는 값은 지어내지 말고 `null` 을
두세요 — `null` 은 "아직 없다"이고, 지어낸 값은 "이게 맞다"입니다. 그 차이가 나중에
누구도 못 알아채는 오류를 만듭니다.

더한 뒤 `scripts/selfcheck.sh` 를 돌립니다. 레포 판정이 전부 맞는지 봅니다.

## docs 는 레포가 아니라 자리입니다

`docs` 항목은 `repos` 안에도 있고 최상위 `docs` 에도 있습니다. 다른 것을 정합니다.

- `repos.docs` — docs 레포에 **서 있을 때**의 규칙 (plan 을 안 쓴다 등)
- 최상위 `docs` — **다른 레포에서 docs 를 읽고 쓸 때**의 경로·ref·쓰기 경계

`docs.writablePrefixes` 가 이 하네스의 쓰기 경계입니다. 지금은 `projects/` 하나입니다.
넓히려면 그것이 왜 필요한지가 먼저 정해져야 합니다.
