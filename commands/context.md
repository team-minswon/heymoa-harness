---
description: 지금 어느 레포에 서 있고 하네스가 무엇을 안다고 보는지 냅니다
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh:*), Bash(git:*)
---

## 판정 결과

- 레포 문맥: !`${CLAUDE_PLUGIN_ROOT}/scripts/repo-context.sh`

## 할 일

위 값을 사람이 읽을 표로 정리해서 보여준다. 그리고 어긋난 것이 있으면 짚는다.

- 종료 코드가 3이면 **레지스트리에 없는 레포**다. `registry/repos.json` 의 `repos` 에
  무엇을 더해야 하는지 알려준다 (필드 의미는 `rules/repo-registry.md`)
- 종료 코드가 4면 **docs 레포를 못 찾은 것**이다. `MOA_DOCS_ROOT` 를 주거나
  `team-minswon/docs` 를 형제 디렉터리로 클론하라고 알려준다
- `MOA_LINEAR_LABEL` 이 비어 있으면 그 레포는 라벨 없이 이슈를 만든다고 알려준다
- `MOA_NOTE` 가 있으면 그대로 전한다

값을 해석해서 고쳐 말하지 않는다. 레지스트리가 정본이고, 틀렸으면 레지스트리를 고친다.
