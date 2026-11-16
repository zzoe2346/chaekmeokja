# Plan: 되짚어 보기 문장 고르기·나누기·잇기 움직임

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- main의 `ReviewView`는 "다시 잇기"와 사이 칸을 `if`로 넣고 빼고, 줄 움직임은 `.smooth` 기본값이다. `DSCheckMark`는 `.contentTransition(.symbolEffect(.replace))`로 기호를 바꿔 끼운다.
- 시제품은 로컬 `spike/ios-review-motion`(92a423f, `ReviewView.swift`만)에 있고 main 뒤에 있다. 옮겨 올 때 B안 분기는 버린다.
- 열린 PR은 #393(도구, 무관)뿐. 고칠 머지된 테스트 없음.

## Shape

- DS: `DSCheckMark.scale(isOn:reduceMotion:) -> CGFloat`, `DSCheckMark.opacity(isOn:) -> Double` (public static). `body`는 `ZStack` 두 겹.
- 앱: `ReviewJoin.shows(left:leftSelected:right:rightSelected:) -> Bool`, `ReviewCutTap.action(isSelected:) -> ReviewCutTap.Action { cut, toggle }` (internal, `Features/Review/`).
- `ReviewView`: `rowMotion`, `rowTransition`, `joinSlot(...)` (private).

## Verify

- 전체: `ios/CLAUDE.md` 테스트 명령(테스트 계획 `Chaekmeokja`)과 포맷 검사.
- 단위 1: `-only-testing:DesignSystemTests`와 `ChaekmeokjaTests`의 체크 검사 스위트.
- 단위 2·3: `-only-testing:ChaekmeokjaTests`.

## Units

### 1. 고르기 표시가 기호를 바꿔 끼우지 않고 커지며 나타난다
- Branch: check-mark-motion
- Depends on: none
- Done when: IOS-32 (체크)
- Tests: V10, V11, V12, V16
- Touches: DesignSystem 패키지 컴포넌트
- Risk: none
- Size: S

### 2. 되짚어 보기 줄이 잔상 없이 0.4초로 움직인다
- Branch: review-row-motion
- Depends on: 1
- Done when: REV-02~06·11, REV-14
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V9, V17, V18
- Touches: 앱 Features/Review 화면
- Risk: none
- Size: M

### 3. 디자인 문서가 지금 동작과 움직임 규칙을 적는다
- Branch: motion-docs
- Depends on: 2
- Done when: IOS-32 (문서)
- Tests: V13, V14, V15
- Touches: docs/design, docs/open-questions, 앱 문서 검사 테스트
- Risk: none
- Size: S

## App-only

- 잔상이 없는지 눈 확인: 시뮬레이터 녹화(고르기, 풀기, 나누기, 다시 잇기, 펼친 목록)를 0.1초 프레임으로 본다. 단위 2.
- 큰 글자·다크·대비 증가에서 "나누기" 캡슐과 이음 칸이 넘치지 않는지. 단위 2.

## Rejected

- 시제품 브랜치를 그대로 rebase: main 뒤에 있고 B안 분기가 섞여 있다. main에서 새로 만들고 diff를 옮긴다.
- 문서를 단위 2에 합치기: 문서 검사 테스트가 따로 돌고, 화면 리뷰와 섞이면 diff가 커진다.

## Deferred

- B1 묶기 규칙 통일(spec Deferred).
