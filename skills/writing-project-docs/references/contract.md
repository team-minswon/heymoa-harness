# 계약 변경 제안

- 관련 정본: `<contracts/specs/...>`
- 발행자: `<서비스>`
- 소비자: `<서비스>`

## 바뀌는 약속

| 방향 | 경로·이벤트 | 변경 | 호환성 |
|---|---|---|---|
| | | | 호환·비호환 |

## 정상·실패 순서

```mermaid
sequenceDiagram
    participant Caller as <호출자>
    participant Owner as <발행 서비스>
    Caller->>Owner: <요청 또는 이벤트>
    alt 성공
        Owner-->>Caller: <성공 계약>
    else 실패
        Owner-->>Caller: <실패 계약과 재시도 조건>
    end
```

## 경계 조건

- 식별자, 시간, 멱등성, 순서 보장을 적습니다.
- 확인할 수 없는 필드나 코드는 `미확인`으로 남깁니다.

## 배포 순서와 정본 반영

```mermaid
flowchart TD
    CONTRACT["계약 합의"] --> STRATEGY{"혼합 버전이 호환되는가?"}
    STRATEGY -->|소비자 선호환| CONSUMER["소비자 선배포"] --> PRODUCER["발행자 전환"]
    STRATEGY -->|발행자 선호환| PRODUCER_FIRST["발행자 선배포"] --> CONSUMER_NEXT["소비자 전환"]
    STRATEGY -->|아니오| GUARD["버전·플래그로 동시 전환"]
```

- 선택한 순서와 다른 순서를 버린 이유를 적습니다.
- 각 단계에서 허용되는 구버전·신버전 조합과 되돌림 순서를 적습니다.
- [ ] 합의 뒤 갱신할 계약 정본과 생성 방식을 적습니다.
