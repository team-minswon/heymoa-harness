---
name: writing-a-plan
state: writing-a-plan
description: Use when a HeyMoa issue has a spec in the docs repo and needs an implementation plan in the working repo. Reviews the spec against contracts and code, writes docs/issues/APP-nnn-slug/plan.md, then pushes it on the APP branch. Use after writing-a-spec and before implementation. Refuses to run without a spec.
---

# 계획을 쓰는 법

## 로딩 지침

1. spec 존재 여부와 작성 경계를 확인할 때 `references/rules.md`를 읽습니다.
2. plan 작성이 가능하면 `references/flow.md`를 읽습니다.
3. 파일을 쓰기 직전에 `$HOME/.heymoa/moa/rules/writing-style.md`와 `references/plan.md`를
   읽습니다.

spec이 없거나 실제 코드와 충돌하면 plan을 쓰지 않습니다.
