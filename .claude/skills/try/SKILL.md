---
name: try
description: iOS 화면 탐색. try/<짧은 이름> 워크트리에서 사람이 말하는 대로 고쳐 시뮬레이터에 띄우기를 반복한다. 테스트·PR 없음. "이걸로 하자"면 스크린샷을 대화에 보이고, Done when 초안, 브랜치 push.
argument-hint: "<하려는 화면 한 줄>"
disable-model-invocation: true
---

# /try $ARGUMENTS

화면은 보고 만져 봐야 정해진다. 그래서 먼저 고르고(이 스킬), 확정은 `/work`가 main에서 다시 만든다. 이 브랜치는 머지하지 않는다.

## 1. 시작

- 할 일에서 짧은 영어 이름을 하나 정한다(예: `home-card`). 이슈는 만들지 않는다.
- `git fetch origin` 뒤 `git worktree add .claude/worktrees/try-<짧은 이름> -b try/<짧은 이름> origin/main`. 이미 있으면 그대로 이어 간다.
- 빌드는 `.claude/rules/ios.md` "명령"의 빌드 명령에 `-derivedDataPath build/DerivedData`.
- 띄우기: iOS Simulator 도구로 패널을 먼저 열고(`attach`), 빌드한 `.app`을 설치한 뒤 `xcrun simctl launch booted com.chaekmeokja.app.dev -screen <case>`. `-screen`이 아직 없는 빌드면 그냥 실행하고 화면까지 찾아간다.

## 2. 반복 (자유)

- 사람이 말하는 대로 고치고 다시 띄운다. 테스트, 검사, 커밋 형식, 리뷰를 하지 않는다. 아무 파일이나 고쳐도 된다.
- 고칠 때마다 스크린샷을 찍어 보여 준다.
- "폰에도"면 실기기에 설치한다(`.claude/rules/ios.md` "띄워 보기").
- 커밋은 아무 때나 `wip` 한 줄로.

## 3. 끝 ("이걸로 하자")

1. 스크린샷 셋: 라이트, 다크(`xcrun simctl ui booted appearance dark`), 가장 큰 글자(`xcrun simctl ui booted content_size accessibility-extra-extra-extra-large`). 찍은 뒤 `light`, `large`로 되돌린다.
2. 셋을 대화에 보인다.
3. Change와 Done when 초안을 대화에 적는다. 화면에 보이는 것(문구, 버튼, 상태별 모습)을 한 줄씩.
4. `git push -u origin try/<짧은 이름>`. PR은 열지 않는다(hook이 막는다).
5. "`/work <할 일 한 줄>`이 이 브랜치를 참고해 다시 만든다"고 말한다. 시작하는 것은 사람이다.

## 하지 않는 것

- PR 열기, 머지, main에 넣기.
- 이 탐색 규칙을 `.claude/rules/ios.md`나 다른 문서에 옮기기.
