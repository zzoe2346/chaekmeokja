# Report: 고치기·지우기 흐름 통일과 버그 2개

plan: [plan.md](plan.md) · Stack: #311~#315 (stack #316)

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: 2026-11-17
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->
- slice: V5(책·해보기 글자 수)와 V8(세 시트 소스 대조)은 해보기 시트가 생기는 단위 2에 둔다 (한 Verify ID를 둘로 나누지 않는다. 단위 2 구현 전에는 해보기 쪽이 실패한다)
- slice: V17(.red 0번)은 마지막으로 .red를 지우는 단위 4에 둔다 (앞 단위에서는 MySentences·Review가 남아 실패한다)

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->
- 2: 머지된 `CopyWordingTests` "MY-05 V12"가 "고친 내용 버리기"를 정확히 4번 세어 해보기 시트(5번째)에서 깨졌다. spec의 "고칠 머지된 테스트"에서 빠진 줄이라, 판정을 `>= 4`로 바꾸는 폴더 없는 PR #310을 스택보다 먼저 연다
- 2: 쓰지 않게 된 `ActionDetailModel.isDeleteEnabled`를 지웠다. 메뉴 전체가 `isMenuEnabled`로 꺼지고 `delete()`의 `!isEditing` 가드는 남는다
- 3: 원본 보기 쪽수 저장에 모델 쪽 요청 중 가드(`savingPagePhotoIds`)를 더했다. spec에 없던 것으로, 리뷰 ②(위험: 중복) 지적을 고쳤다
- 3: S13 `canSavePage`는 지금 쪽수와 글이 아니라 값으로 견준다("0132" = 132). `detail.photoId != nil`도 본다(사진 없는 문장은 쪽수 메뉴가 없다)
- 4: VoiceOver 안내를 띠 글이 아니라 새 `ActionListModel.bannerSerial`(띠마다 늚)의 바뀜에 건다. 같은 글의 띠가 이어져도 다시 읽는다(리뷰 ① 지적)
- 4: `BookAddModel`의 `canAdd` 주석이 새 `isDirty` 위로 밀린 것을 되돌렸다
- 3: 전체 테스트 한 번에서 `MySentencesFilterTests` "MY-02 V12"(요청 순서, 이 스택이 고치지 않은 화면)가 한 번 실패했고, 그 스위트만 두 번 다시 돌려 둘 다 통과했다. 흔들리는 테스트로 본다
- 1: 칸 아래 줄(오류 왼쪽, 글자 수 오른쪽)을 새 뷰 `HighlightDetail/EditFieldFooter.swift`로 모았다. 문장·책 시트가 쓰고 단위 2의 해보기 시트도 쓴다
- 1: `HighlightEditSheet`의 `.red`는 같은 줄을 고치는 김에 이 단위에서 `DSColor.warning`으로 바꿨다(spec "오류 글자 색"의 4곳 중 1곳)
- ship: 검사 6 PR #313 본문 `Changed expectations` 줄 뒤 괄호 설명을 다음 줄로 옮겨 `none`만 남겼다
- ship: 검사 6 옮긴 설명 줄이 Review focus의 미정 줄로 읽혀 지웠다. 같은 내용은 이 report Changes 단위 2 첫 줄에 있다

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->
| 1: 저장 요청이 끝나지 않으면 시트를 닫을 수 없음 | Low | kept | 요청 시간 초과는 API 클라이언트가 맡는다. 요청 중 닫힘을 막는 것이 spec 동작 | 1 |
| 1: 서버 제목에 앞뒤 공백이 있으면 공백만 지우는 고치기는 저장이 꺼짐 | Low | kept | 앱과 서버 모두 저장할 때 공백을 지워 이런 값이 생기지 않는다 | 1 |
| 1: 책 `editError`가 저자 칸 아래에만 보임 | Low | kept | 지금 자리를 유지했다. spec은 "칸 아래 footer"만 정한다 | 1 |
| 1: 책 글자 수·상한 넘음 판정에 이 층 테스트 없음 | Medium | kept | 책 글자 수는 단위 2의 V5가 본다. 넘음 경고색은 시뮬레이터 QA | 1 |
| 2: 해보기 저장이 404·그 밖의 오류면 시트가 열린 채 다시 하라는 문구만 보임 | Medium | kept | 이 층 전과 같은 동작이고 데이터는 상하지 않는다. 404 처리는 spec에 없다 | 2 |
| 2: 앞뒤 공백만 바꾸면 저장은 꺼지고 취소는 버리기 확인을 띄움 | Low | kept | 문장 시트와 같은 판정(원문 비교) | 2 |
| 2: 글자 수 셈이 서버와 다를 수 있음 | Low | kept | 넘으면 서버 422를 보인다 | 2 |
| 2: V6가 메뉴 순서와 시트 연결을 보지 않음 | Medium | fixed | 소스 대조 테스트 `ActionDetailEditWiringTests`를 더했다 | 2 |
| 2: V8이 `||`와 `.disabled(` 개수만 셈 | Medium | kept | 조건 모양은 리뷰로 확인했다. 동작은 시뮬레이터 QA | 2 |
| 2: 끌어 닫기는 확인 창 없이 막기만 함(intent "취소·끌어 닫기에 버릴까요?"와 문구 차이) | Low | kept | spec `interactiveDismissDisabled(isDirty || 요청 중)`대로. 문장·책 시트와 같다 | 2 |
| 3: 원본 보기 쪽수 저장이 시트를 닫았다 열면 요청 중에 다시 나감(카드와 서버 값이 어긋날 수 있음) | Medium | fixed | 모델이 사진별 요청 중을 기억해 막는다. `ReviewPageDuplicateTests`가 본다 (위험: 중복) | 3 |
| 3: "0132"처럼 같은 값을 다른 글로 적으면 같은 쪽수를 다시 보냄 | Low | fixed | 값으로 견준다 | 3 |
| 3: 원본 보기 422·409도 "잠시 뒤에 다시 해 주세요" | Low | kept | spec이 정한 문구 | 3 |
| 3: 잘못된 글로 부르면 앞선 `pageSaveError`가 남음 | Low | kept | 버튼이 꺼져 닿지 않는다 | 3 |
| 4: 같은 글의 띠가 이어지면 VoiceOver 안내가 다시 나오지 않음 | Medium | fixed | 띠 번호로 안다. `ActionUndoAnnounceTests`가 번호를 본다 | 4 |
| 4: VoiceOver 켜짐에서 10분 넘게 남은 띠의 "실행 취소"는 410을 받아 "되살리지 못했어요" | Medium | kept | 데이터는 상하지 않고 안내만 넓다. 410 문구는 spec 밖 | 4 |
| 4: VoiceOver 켜짐에서 띠가 화면에 머무는 동안 시간 제한이 없음 | Medium | kept | spec 동작. 닫기 버튼과 다음 띠·실행 취소로 사라지고, 화면을 떠나면 모델이 새로 생긴다 | 4 |
| 4: 책 추가 끌어 닫기는 묻지 않고 막기만 함(intent "닫기·끌어 닫기 → 묻는다"와 차이) | Medium | kept | spec `interactiveDismissDisabled(model.isDirty)`대로, 고치기 시트와 같다 | 4 |
| 4: "닫기" 보임(환경값)과 띠 붙들기(`UIAccessibility`) 판정이 다름 | Low | kept | 띠가 뜬 뒤 VoiceOver를 끄는 드문 경우만. 다음 띠나 화면 이동으로 사라진다 | 4 |
| 4: iPad 팝오버 위치, 경고색 대비 | Low | kept | 시뮬레이터 QA | 4 |
| 3: V10·V13 뷰 확인이 소스 개수만 셈 | Medium | kept | 자리·색은 시뮬레이터 QA. 메뉴 순서는 단위 2 `ActionDetailEditWiringTests`가 해보기만 본다 | 3 |

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- 1: `isEditOverLimit`·`isEditTitleOverLimit`·`isEditAuthorOverLimit`(넘으면 경고색)와 상한을 넘을 때 책 `canSaveEdit == false`
- 1: 저장 중 "취소" 꺼짐, `interactiveDismissDisabled`, 툴바 자리, footer 색 (뷰 코드. V8 소스 대조와 시뮬레이터 QA)
- 1: 저자가 nil인 책의 시작 직후 저장 꺼짐, 저자를 지우면 켜짐, `startEditing()`을 다시 부를 때 처음 값 갱신
- 2: 끌어 닫기를 막는 조건이 정확히 `isDirty || isSaving`인지, 취소가 꺼지는 조건이 정확히 `isSaving`인지
- 2: 버리기 확인 창이 실제로 뜨는지, 넘음 경고색, 시트가 열린 동안의 메뉴 상태 (시뮬레이터 QA)
- 3: 원본 보기 오류 문구가 쪽수 칸 위에 경고색·다크로 그려지는지, `onAppear`의 지우는 때 (시뮬레이터 QA)
- 3: 쪽수 알림 "저장"의 `.disabled(!model.canSavePage)`(지워도 `savePage()` 가드로 V11 통과), 문장·책 메뉴 항목 순서
- 3: "0132" 값 비교와 사진 없는 문장의 `canSavePage`
- 3: `ReviewPageDuplicateTests`는 가드를 넣은 뒤에 써서 구현 전 실패를 보지 못했다
- 4: 닫기 버튼이 실제로 눌려 `dismissBanner`로 이어지는지, `AccessibilityNotification`이 실제로 나가는지 (소스 글자만 본다)
- 4: 책 추가 닫기의 `if model.isDirty` 분기와 끌어 닫기 막기 (값과 글자만 본다)
- 4: `.foregroundStyle(.red)` 밖의 빨강(`Color.red`, `.foregroundColor(.red)`), 문서 줄의 내용
- 4: `ActionUndoAnnounceTests`는 번호를 넣은 뒤에 써서 구현 전 실패를 보지 못했다
