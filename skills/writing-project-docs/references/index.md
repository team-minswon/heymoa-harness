# PRO-N 프로젝트 문서

> PRD: [`../prd.md`](../prd.md)

## 문서

실제로 만든 문서만 적습니다.

| 문서 | 답하는 질문 |
|---|---|
| [`architecture.md`](architecture.md) | 서비스 책임이 어떻게 바뀌는가 |

## 관계

```mermaid
flowchart LR
    PRD["PRD · 제품 범위"] --> DOC["<실제로 만든 프로젝트 문서>"]
    DOC --> ISSUES["이슈 지도 · 구현 순서"]
```

프로젝트 문서가 없으면 `PRD --> ISSUES`만 남깁니다.

## 아직 정하지 않은 것

- 결정이 필요한 내용과 결정 시점을 적습니다. 없으면 이 절을 뺍니다.
