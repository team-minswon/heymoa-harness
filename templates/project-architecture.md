# PRO-N — 구조 제안

> 이 문서는 **제안**이다. 정본은 `docs/architecture/<축>/README.md`다.
> 합의된 뒤 정본을 갱신하는 것은 사람이 하는 별도 작업이고, 이 문서는 그때의 근거로 남는다.

- 닿는 축: system-architecture · application-architecture — 바꾸는 축만 적는다
- 정본: `docs/architecture/system-architecture/README.md`

## 지금 이렇다

바꾸려는 부분만. **전체 구조를 옮겨 적지 않는다** — 사본은 반드시 어긋난다.
정본에 이미 있는 것은 링크로 가리킨다.

```mermaid
flowchart LR
    A --> B
```

## 이렇게 바꾼다

무엇이 어디로 가고 무엇이 새로 생기는지. 위 그림과 **같은 모양**으로 그려서
무엇이 달라졌는지가 겹쳐 보이게 한다.

```mermaid
flowchart LR
    A --> C
    C --> B
```

## 왜 이 모양인가

| 대안 | 왜 안 골랐나 |
|---|---|
| | |

**이 표가 비어 있으면 구조를 정한 것이 아니라 첫 그림을 그린 것이다.**

## 무엇이 깨질 수 있나

이 변경이 닿는 자리를 센다. 호출자 몇 곳, 마이그레이션 몇 건, 테스트 더블 몇 개.
되돌리기가 비싼 지점(데이터가 이미 바뀐 뒤)이 있으면 여기 적는다.

## 정본에 반영할 것

합의된 뒤 `docs/architecture/` 의 어느 축을 어떻게 고쳐야 하는지 목록으로.
축별 규약은 `README.md`가 현재판, `YYYY-MM-DD.md`가 과거판이다.

- [ ] `architecture/system-architecture/README.md` — <무엇을>
