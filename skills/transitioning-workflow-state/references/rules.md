# 규칙

- 단계형 작업에만 상태를 만듭니다. 단순 질의와 읽기는 계측하지 않습니다.
- 다음 단계의 실제 작업을 시작하기 직전에 전환합니다.
- skill 이 frontmatter 에 `state` 를 선언했으면 그 값을 그대로 씁니다.
- 선언한 skill 이 없으면 `registry/states.json` 의 canonical 이름에서 고릅니다 — `implementing`, `testing`, `reviewing`, `debugging`, `verifying`, `writing-a-pr` 가 여기 있습니다.
- 사전에 없는 이름도 거부하지 않습니다. 다만 집계에서 갈리므로 먼저 사전을 봅니다.
- 개발 레포가 `AGENTS.md` 에 정의한 상태는 자유 형식입니다. 하네스가 이름을 거부하지 않습니다.
- scope는 가능한 한 `PRO-N`, `APP-N`처럼 단계가 바뀌어도 추적 가능한 식별자를 씁니다.
