# PRO-N — 계약 제안

> 이 문서는 **제안**이다. 정본은 `docs/contracts/specs/*.yml`이다.
> 여기에 스키마 전문을 베끼지 않는다 — 바뀌는 자리만 적고 나머지는 가리킨다.

- 정본 파일: `contracts/specs/openapi3-server.yml` · `contracts/specs/asyncapi-web-server.yml`
- 영향받는 레포: heymoa-server(발행) · heymoa-web(소비) · heymoa-ai(소비)

## 무엇이 바뀌나

| 방향 | 무엇 | 어떻게 |
|---|---|---|
| web → server | `POST /v1/…` | 신설. 요청에 `…` 추가 |
| server → ai | `…` | 응답 필드 `…` 를 optional 로 |

**호환을 깨나**: 예/아니오. 깬다면 누가 먼저 배포돼야 하는지.

## 왜 이 모양인가

읽는 쪽이 "왜 이렇게 안 하고 저렇게 했나"를 물을 자리에 미리 답한다.

| 대안 | 왜 안 골랐나 |
|---|---|
| | |

## 오류와 경계

- 실패 코드와 그때 상대가 무엇을 해야 하는지
- 멱등성이 필요한 자리
- 식별자·시간 표기는 `contracts/common-conventions.md` 를 따른다. 여기서 다시 정하지 않는다

## 누가 먼저 가나

```mermaid
flowchart LR
    C["계약 합의<br/>(이 PR)"] --> S["server 구현"]
    S --> W["web 반영"]
    S --> A["ai 반영"]
```

순서가 있으면 이슈에 `blocks` 로 겁니다. 댓글로만 남기면 아무도 못 읽습니다.

## 정본에 반영할 것

합의된 뒤 사람이 할 일. 계약 정본은 코드에서 생성되는 것과 손으로 쓰는 것이 섞여
있으니, 어느 쪽인지 함께 적는다.

- [ ] `contracts/specs/openapi3-server.yml` — server 코드에서 생성 후 반영
- [ ] `contracts/specs/openapi3-ai.yml` — 수기 원본. 직접 고침
