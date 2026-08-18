# 흐름

1. SessionStart 문맥에 표시된 상태 실행기 경로를 확인합니다.
2. 다음 작업 단계의 state와 scope를 결정합니다.
3. 아래 명령을 한 번 실행합니다. 새 state가 시작되면 이전 state의 계측이 저장됩니다.

```bash
<상태 실행기> start --state <state> --scope <scope>
```

4. 상태 전환이 성공한 뒤 다음 단계의 작업을 시작합니다.
