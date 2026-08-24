# docs 레포를 읽는 법

docs 레포는 `scripts/docs-read.sh`로만 읽습니다. Read 도구로 `../docs` 아래의 파일을
직접 열지 않습니다.

아래 절차는 공유 체크아웃과 오래된 원격 ref를 근거로 사용하는 일을 방지합니다.

## 표준 절차

1. 현재 레포와 docs 위치를 확인합니다.

   ```bash
   $HOME/.heymoa/moa/scripts/repo-context.sh
   ```

   `exit 3`은 현재 레포가 레지스트리에 없다는 뜻이고, `exit 4`는 docs 레포를 찾지
   못했다는 뜻입니다. 두 경우 모두 경로를 추측하지 말고 멈춥니다.

2. 목적에 맞는 명령 하나로 읽습니다.

   ```bash
   $HOME/.heymoa/moa/scripts/docs-read.sh --sha [경로]
   $HOME/.heymoa/moa/scripts/docs-read.sh --ls [경로/]
   $HOME/.heymoa/moa/scripts/docs-read.sh --cat <파일>
   $HOME/.heymoa/moa/scripts/docs-read.sh --project PRO-15
   $HOME/.heymoa/moa/scripts/docs-read.sh --prd PRO-15
   $HOME/.heymoa/moa/scripts/docs-read.sh --spec APP-123
   $HOME/.heymoa/moa/scripts/docs-read.sh --spec-path APP-123
   $HOME/.heymoa/moa/scripts/docs-read.sh --ref docs/pro-31/<slug> --prd PRO-31
   ```

3. stderr에 출력된 `docs <ref> @ <SHA>`를 확인합니다. spec과 plan처럼 나중에 원문과
   대조해야 하는 문서에는 ref와 SHA를 앞부분에 기록합니다.

4. `exit 5`는 요청한 문서가 없다는 뜻입니다. 빈 문서로 처리하거나 다른 ref를 임의로
   검색하지 말고, 현재 단계의 중단 조건을 따릅니다.

5. 여러 문서를 읽을 때도 각 요청을 이 스크립트로 처리합니다. 공유 docs 체크아웃의
   브랜치와 워킹트리 파일은 읽지 않습니다.

`--ref`는 이 플러그인이 `docs-commit.sh --checkpoint`로 만든 브랜치를 다음 세션에서 이어
읽을 때만 사용합니다. ref는 세션 인계에 기록된 값을 그대로 쓰며 추측하지 않습니다.

## 공유 worktree를 읽지 않는 이유

공유 `docs` 폴더는 다른 작업 브랜치를 체크아웃한 상태일 수 있습니다. 이 파일을 직접
읽으면 `main`에 병합된 계약 변경을 놓칠 수 있으므로, 레지스트리가 지정한 원격 ref에서
읽습니다.

## 매번 fetch하는 이유

로컬의 `origin/main`은 마지막 fetch 시점의 상태입니다. `docs-read.sh`는 읽기 전에 fetch하여
병합된 변경을 반영합니다. 별도 캐시는 두지 않습니다.

## `core.quotepath=false`가 필요한 이유

docs의 프로젝트 폴더 이름에는 한글이 포함됩니다 (`PRO-15-관측-스택-Grafana-이관`).
이 옵션이 없으면 Git이 경로를 `"projects/PRO-15-\352\264\200..."`처럼 이스케이프하여
출력합니다. 실제 저장소에서 확인한 값입니다.

```
git ls-tree -r --name-only origin/main | grep -c '^projects/'                       →   1
git -c core.quotepath=false ls-tree -r --name-only origin/main | grep -c '^projects/' → 144
```

명령은 성공하지만 경로 필터가 한글 경로를 찾지 못합니다. `ls-tree`뿐 아니라
`diff --cached --name-only`에도 같은 옵션을 적용합니다.

## ref 선택

읽을 ref는 `registry/repos.json`의 `docs.refs`가 정합니다. 요청 경로와 일치하는 항목이
여럿이면 접두사가 가장 긴 항목을 사용합니다. 현재 설정은 `architecture/`에
`origin/refactor/tech`, 나머지 경로에 `origin/main`을 지정합니다.

ref 값을 skill이나 rule에 복사하지 않습니다. 값은 레지스트리에서만 관리합니다.

## 읽은 버전을 기록합니다

`docs-read.sh`는 읽은 ref와 SHA를 **항상 stderr로** 출력합니다.

```
docs origin/main @ 3627661
```

이 값을 spec과 plan 앞부분에 기록합니다. 이후 원문이 바뀌었을 때 작성 당시 읽은 버전과
현재 버전을 대조할 수 있습니다.

## 쓰기는 읽기와 다릅니다

읽기는 `docs-read.sh`, 쓰기는 `docs-commit.sh`로 처리합니다. `docs-commit.sh`는 스테이징
목록을 검사하고 `projects/` 밖의 변경을 거부합니다. `product/`, `architecture/`,
`contracts/`, `adr/`의 정본은 이 하네스에서 수정하지 않습니다.
