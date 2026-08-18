# 외부 연동

## 역할과 경계

| 시스템 | 주고받는 것 | 인증 | 정본 |
|---|---|---|---|
| | | | |

## 호출과 복구

```mermaid
sequenceDiagram
    participant App as HeyMoa
    participant Vendor as <외부 시스템>
    App->>Vendor: <요청>
    alt 즉시 성공
        Vendor-->>App: <응답>
    else 지연·유실
        App->>Vendor: <조회 또는 멱등 재시도>
        Vendor-->>App: <최종 상태>
    end
```

## 실패 정책

| 실패 | 감지 | 재시도 | 최종 처리 |
|---|---|---|---|
| | | | |

## 운영 준비

- 키·webhook·네트워크·쿼터·비용에서 사람이 준비할 것을 적습니다.
