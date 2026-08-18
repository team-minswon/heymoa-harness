---
description: 이슈·프로젝트별로 들어간 시간과 토큰을 봅니다
argument-hint: "[APP-번호 | PRO-번호]"
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/metrics.sh:*), Bash(${CLAUDE_PLUGIN_ROOT}/scripts/monitor.sh:*)
---

## 할 일

`$1` 에 따라 아래 중 하나를 돌리고, 결과를 사람이 읽을 형태로 정리한다.

| `$1` | 명령 |
|---|---|
| 비었음 | `${CLAUDE_PLUGIN_ROOT}/scripts/metrics.sh` |
| `APP-<번호>` | `${CLAUDE_PLUGIN_ROOT}/scripts/metrics.sh --issue $1` |
| `PRO-<번호>` | `${CLAUDE_PLUGIN_ROOT}/scripts/metrics.sh --project $1` |
| `--rollup` | `${CLAUDE_PLUGIN_ROOT}/scripts/metrics.sh --rollup` |
| `--status` | `${CLAUDE_PLUGIN_ROOT}/scripts/monitor.sh --status` |

훑는 데 몇 분 걸린다. 한 번만 돌린다.

## 읽는 법

- **초는 사람이 기다린 시간이 아니다.** 파일별 (마지막 − 첫) 을 더한 것이라
  동시에 돈 세션이 있으면 벽시계보다 크다. "들어간 시간"이다
- 캐시읽기가 압도적으로 큰 것은 정상이다. 비용을 볼 때는 **입력·출력**을 본다
- 이슈가 `·` 로 나오면 그 파일의 브랜치에 `app-<번호>` 가 없었다는 뜻이다.
  브랜치 이름 규칙을 안 지킨 작업이다
- 프로젝트가 `·` 로 나오면 그 이슈의 spec 이 docs 에 없어서 PRO 를 못 붙인 것이다

**지표의 목적** — 설계를 구체화하면 구현 비용이 줄어드는지 확인합니다.
그래서 총합만 보지 말고 `--issue`로 레포·직군을 나눠 확인한다. 총합만 보면
한쪽으로 옮긴 것을 아낀 것으로 착각한다.
