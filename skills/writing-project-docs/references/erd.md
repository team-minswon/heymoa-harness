# 데이터 관계 변경 제안

## 다루는 데이터

데이터의 소유 서비스와 수명주기를 한 문단으로 적습니다.

## 관계

```mermaid
erDiagram
    <PARENT> ||--o{ <CHILD> : "<관계>"
    <PARENT> {
        uuid id PK
    }
    <CHILD> {
        uuid id PK
        uuid parent_id FK
    }
```

## 불변식

| 불변식 | 강제하는 곳 | 위반 감지 |
|---|---|---|
| | DB 제약·애플리케이션 중 하나 | |

## 생성·변경·삭제

각 행을 누가 만들고, 갱신하고, 지우는지 적습니다.

## 기존 데이터

마이그레이션이 필요하면 `migration.md`를 링크합니다.
