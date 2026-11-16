# Report: 되짚어 보기 문장 고르기·나누기·잇기 움직임

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- 2: 3문장 이상 묶음을 나눠 묶음 줄이 한 문장 줄로 바뀔 때 0.2초쯤 옛 모양과 새 모양이 겹쳐 보인다(시뮬레이터 녹화). 같은 줄 안에서 묶음 줄과 한 문장 줄을 `if`로 바꿔 끼우기 때문이다. 시제품도 같았다. 안쪽 애니메이션을 끄는 `.animation(nil, value:)`, `.transaction(value:)`로는 사라지지 않아 되돌렸다. 고르기·풀기·다시 잇기와 2문장 나누기는 겹치지 않는다. 한 문장 줄과 묶음 줄을 한 뷰로 합치는 일은 V18의 `rowLabel` 검사와 부딪혀 다음 일로 둔다

## Assumptions

- 2: 시제품 diff를 main 위에 옮기고 B안 분기(`showsCheck`, `SelectionCard`)를 지움. 고르지 않은 묶음 사이 칸 누름은 `ReviewCutTap`의 `switch`로 부름
- slice: 단위 2는 단위 1 위에 쌓는다 (V9의 C안 체크가 단위 1의 `DSCheckMark`에 기댄다)
- slice: V9, V11, V12는 main에서도 이미 맞는 줄이 섞여 있어 단위 2·1의 구현 전 실패를 기대하지 않는다 (spec "지금도 맞음"과 같은 처리)

## Changes

- 2: plan Touches 밖 없음. 시제품의 `rowLabel` 시그니처 줄바꿈이 함께 옮겨짐

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 문서는 동작 줄이기에서 크기 변화를 뺀다고 쓰는데 "나누기" 캡슐은 따르지 않음 | Medium | fixed | 문서를 고르기 표시에만 해당한다고 좁히고, 캡슐은 아직 그대로라고 적음. 캡슐을 따르게 하려면 V6의 `scaleEffect` 꼴과 부딪혀 다음 일 | 3 |
| `events.md`의 `group_split / group_rejoined` 설명이 "다시 합치기"로 남음 | Low | kept | spec 범위 밖. 이벤트 이름은 코드와 맞아야 해 설명만 갈지는 따로 | 3 |
| V13~V15는 문서 단어만 센다 | Low | kept | 문서 검사 테스트의 한계. 값과 코드 대조는 단위 1·2 테스트가 본다 | 3 |
| 같은 목록에서 줄 id(`range.start`)가 겹칠 수 있나 | Medium | kept | 고른 범위는 겹치지 않고 한 문장은 한 범위에만 든다(모델 불변식). 겹쳐도 그리기만 섞인다 | 2 |
| 숨긴 "다시 잇기" 칸이 눌리거나 VoiceOver에 잡히나 | Medium | kept | `allowsHitTesting(shows)`, `accessibilityHidden(!shows)`, 높이 0으로 막음. 소스 검사 V5 | 2 |
| 고르지 않은 묶음 사이 칸이 버튼이 되어 빗나간 탭으로 고르기가 바뀜 | Medium | kept | spec 결정(행 전체를 누를 수 있다). 묶음 전체가 한 VoiceOver 요소라 따로 읽히지 않음 | 2 |
| `ReviewRowRules.swift`가 추적되지 않음 | Medium | fixed | 구현 커밋에 넣음 | 2 |
| V2가 insertion·removal 시간 짝을 보지 않음 | Medium | kept | 테스트만 약함. 구현은 spec 값과 같음(리뷰 ①이 확인) | 2 |
| V17이 `.cut`·`.toggle`에 붙은 동작 짝을 보지 않음 | Medium | kept | 테스트만 약함. 구현은 `switch`로 짝지어 부름 | 2 |
| "다시 잇기" 칸 높이 44 고정과 `clipped()`로 큰 글자에서 잘림 | Low | fixed | 보일 때 높이를 `nil`(버튼의 최소 44를 따름)로 바꿈 | 2 |
| 고른 묶음 사이 칸 높이 44 고정으로 큰 글자에서 "나누기" 캡슐이 넘칠 수 있음 | Low | kept | V6이 `.frame(height: isSelected ? 44 : …)` 꼴을 본다. 큰 글자 확인은 Not tested | 2 |
| 알림 띠 overlay가 목록 아랫부분을 가림 | Low | kept | 띠는 "따로 두기"·시간으로 사라짐. spec 결정 | 2 |
| 줄 움직임과 "나누기" 캡슐 크기 변화에 동작 줄이기 분기가 없음 | Low | kept | 체크만 분기(V16). 캡슐 크기 식은 V6이 고정. 다음 일 | 2 |
| 연타 때 새 줄이 늦게 드러남 | Low | kept | 데이터는 바로 바뀜. 연출만 영향 | 2 |
| `rowLabel` 시그니처 줄바꿈만 바뀜 | Low | kept | 시제품 diff를 옮기며 생긴 포맷 | 2 |
| 체크 안에 애니메이션이 없어 부모가 애니메이션을 걸지 않는 화면(해보기 목록, 동의)에서는 곧바로 바뀜 | Low | kept | 이전 `contentTransition`도 같은 조건이라 퇴행이 아님. 화면마다 타이밍을 정하는 것은 부모 몫 | 1 |
| 공개 `symbol`·`color`와 `body`가 그리는 값이 따로 있음 | Low | kept | 지금은 같은 상수를 씀. 한쪽만 고칠 위험은 작음 | 1 |
| 빈 원 위에 채운 체크를 겹쳐 가장자리에 옅은 테가 보일 수 있음 | Low | kept | 두 기호 크기가 같아 가려짐. 단위 2 녹화로 눈 확인 | 1 |
| 새 소스 검사 파일이 테스트 타깃에 드는지 | Low | kept | 동기화 폴더라 자동으로 듦. 앱 테스트 수가 530에서 546으로 늘어 확인함 | 1 |

## Not tested

- 1: V11, V12는 구현 전에도 통과한다 (spec "지금도 맞음": 공개 값과 다른 화면은 이미 그대로). 구현 전 실패는 V16의 컴파일 실패와 V10
- 1: `body`가 `scale`·`opacity` 값을 실제로 쓰는지. `scaleEffect(1)`로 고정해도 V10·V16은 통과한다
- 1: 동작 줄이기 환경값이 `scale`에 전달되는지, 실제 움직임과 잔상(단위 2 녹화로 봄)
- 2: V7의 모델 부분(나눔·다시 잇기 결과)은 구현 전에도 맞다(spec "지금도 맞음"). 구현 전 실패는 `ReviewJoin`·`ReviewCutTap` 컴파일 실패
- 2: 잔상이 실제로 없는지는 시뮬레이터 녹화로 봤다. 고르기·풀기·다시 잇기는 체크 하나, 겹침 없음. 3문장 이상 묶음 나누기는 겹침이 남음(Read first)
- 2: 큰 글자·다크·대비 증가, 동작 줄이기, VoiceOver에서의 줄 사이 칸
- 2: 사이 칸 누름이 실제 버튼 동작(`model.cut`, `onToggle`)에 이어지는지는 소스 검사만 본다
- 3: 문서 문장이 앱 동작과 맞는지(44pt, 0.5 투명도, 0.3배). 테스트는 단어가 있는지만 본다
