# Linear 이슈 양식

## 필드

- team: `<MOA_LINEAR_TEAM>`
- title: `<명사형 제목>`
- project: `<부모 또는 PRD의 Linear 프로젝트>`
- labels: `[<이슈 대상 레포의 linearLabel>]` — `null`이면 생략
- assignee: `me`
- state: `Todo` / 선행 이슈가 있으면 `Backlog`
- parentId: `<부모 APP 번호>` — 서브이슈일 때만

## 본문

```markdown
왜 지금 이걸 하나. 무엇이 없어서 무엇이 안 되는지 2~3줄.

## 할 일

- [ ] 결과 하나. 커밋 하나쯤의 크기

## 조심할 것

복구 비용이 큰 위험이 있을 때만 쓴다. 없으면 이 절을 뺀다.

## 성공 기준

- [ ] 사람이 관측할 수 있는 완료 조건
```

spec이 합의된 뒤에만 본문 끝에 다음 한 줄을 추가합니다.

```markdown
설계: docs `projects/PRO-N-<이름>/spec/APP-nnn/spec.md`
```

## 구조

- 한 이슈는 한 레포, 한 PR, 한 리뷰, 한 되돌림 단위입니다.
- 설계 근거와 구현 코드는 각각 spec과 plan에 둡니다.
- 상태·날짜·진행률은 본문에 쓰지 않습니다.
