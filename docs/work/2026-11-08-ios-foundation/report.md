# Report: iOS 기반 결정과 빈 앱 뼈대

plan: [plan.md](plan.md) · Stack: #150~#151

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: 2026-11-17
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- ship: 스크립트 의심. FAIL 줄: `FAIL #151(app-skeleton) red 구현 전 실행이 안 됐다: iOS 테스트가 돌지 않았다: … xcodebuild: error: 'Chaekmeokja.xcodeproj' does not exist.` 근거: 테스트 커밋에는 앱 프로젝트가 없어 테스트를 빌드할 수 없다. spec·`red_check.py` 설명은 빌드가 안 되는 것도 실패로 친다. `run_ios`는 출력에 `BUILD FAILED`가 있을 때만 그렇게 본다. 구현 뒤 CI `ios-junit`에서 V1~V7 7개 통과(검사 V PASS)
- slice: 채점 파일 두 개(`ios/.swift-format`, `ios/Chaekmeokja.xctestplan`)를 spec은 이 폴더가 만든다고 봤지만 #148이 채점 파일로 정해 스택이 만들 수 없다. 폴더 없는 PR #149로 먼저 둔다(사람 머지)
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: 앱·앱 테스트 타깃 ID를 `CA…01`, `CA…02`로 고정한다 (#149 테스트 계획이 가리키는 값)
- slice: `Features/` 빈 폴더는 만들지 않는다 (git이 빈 폴더를 담지 않음, SEO-27이 만든다)
- slice: `.swift-format`은 기본값에서 들여쓰기 4칸, 줄 길이 120만 바꿨다 (Xcode 기본 들여쓰기와 맞춤)
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->

## Changes
- ship: 검사 red 오탐을 #153으로 고쳤다(프로젝트 없는 첫 iOS 층을 빌드 실패로 침). 스택은 그 위로 rebase
- 1: 결정 README의 "iOS 결정은 0019부터" 줄을 0027부터로 고쳤다 (spec Decisions의 번호 규칙과 맞춤)
- 1: `ios/CLAUDE.md`에 "테스트 명령은 `build/test.xcresult`가 있으면 실패" 줄을 더했다 (xcodebuild가 있는 결과 묶음을 덮지 않음)
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 앱 테스트 타깃이 패키지를 직접 링크하지 않고 `import`한다 | Medium | fixed | 호스트 앱이 링크한 모듈로 풀린다. 이 Mac의 `xcodebuild test`에서 V2·V3 통과로 확인했다 | 1 |
| 테스트 계획의 패키지 타깃이 못 풀리면 소리 없이 빠진다 | Low | kept | V4·V5와 검사 V가 잡는다. 채점 파일이라 이 층에서 고치지 않는다 | 1 |
| ADR 0028 "바뀌지 않는다"가 spec의 "거의"와 어긋남 | Low | fixed | 문구를 "거의 바뀌지 않는다"로 | 1 |
| ADR 0031의 근거 없는 요금 배수 | Low | fixed | "훨씬 비싸다"로 | 1 |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
- 1: V1은 앱의 `MinimumOSVersion`만 본다. 패키지 `platforms`가 어긋나도 통과한다
- 1: V2~V5는 상수 비교다. 패키지 동작은 보지 않는다(이번 단위 의도)
- 1: 빈 앱이 시뮬레이터에서 뜨고 제목 "책먹자"가 보이는 것은 테스트가 없다. 손으로 띄워 확인했다(App-only)
- 1: 포맷 검사가 규칙을 어긴 파일에서 실패하는지는 확인하지 않았다(App-only, ios-ci 첫 실행)
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
