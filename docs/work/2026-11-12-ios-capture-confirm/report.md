# Report: 촬영 확인 카드 (찍은 사진을 보고 저장할지 고르기)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 확인 카드가 떠 있을 때 위 닫기는 사진을 저장하고 닫는다. 고르지 않은 사진은 메모리에만 두어 앱이 종료되면 그 한 장은 사라진다 (spec Decisions, 위험: 작업유실)
- design: "완료"·"다음 쪽"·위 닫기를 빠르게 두 번 눌러도 한 장만 저장한다 (spec Decisions, 위험: 중복, 묻지 않음)
- design: 외 2개는 spec Decisions (`thumbnailSeconds` 계약 삭제, 이어 찍기 한도)
- build: 먼저 머지할 #290은 머지된 테스트의 판정 줄(V20·V72 삭제, V21 대조군, V22 경계 한 줄, V28 확정 입력)을 바꾼다. 준비만 고쳐서는 새 동작과 맞출 수 없어 사람 "머지해"를 기다린다

## Assumptions
- slice: V12·V19는 지금 코드(`close()`가 썸네일을 저장, 흐림 카드에서 셔터 막힘)가 이미 같은 결과를 낸다. 처음 생기는 단위가 없어 새 이름을 거치는 단위 1에 둔다 (spec Verify)
- slice: V15(개인정보)는 원본 보기 상태(V9)를 포함하므로 단위 2에 둔다 (위험: 데이터노출)
- slice: 서버 V13 판정(응답에 칸 없음)은 서버 인수 테스트, `AppConfig` 디코딩 판정은 APIClient 테스트로 나눈다

- confirm-card: 확인 카드를 저장한 뒤 실패 문구(`message`)를 지운다. spec에 없지만 저장에 성공한 뒤에도 "사진을 저장하지 못했어요"가 남지 않게 한다
- confirm-card: 위 닫기를 "다음 쪽"·"완료" 저장 중에 누르면 저장이 끝난 뒤 닫는다. 실패하면 닫지 않고 카드와 문구를 남긴다 (위험: 작업유실)
- confirm-card: 저장 중에는 셔터를 막는다(`isSaving`). 카드를 먼저 지우므로 `card == nil`만으로는 저장 중 셔터가 켜졌다 (위험: 작업유실)
- confirm-card: 단위 1의 확인 카드 사진은 누를 수 없다. 원본 보기(CAP-09)는 단위 2에서 붙인다

## Changes


## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 저장 중 위 닫기가 저장 결과를 기다리지 않고 닫아, 쓰기가 실패하면 사진을 잃음 (리뷰 ①·②) | Medium | fixed | 저장 중이면 끝난 뒤 닫고, 실패하면 남는다. 데이터(사진)를 잃는 일이라 고친다 | confirm-card |
| 저장 중 셔터가 켜져 새 사진과 앞 사진이 섞임 (리뷰 ①·②) | Medium | fixed | `isShutterEnabled`가 저장 중을 본다. 한 장을 잃는 일이라 고친다 | confirm-card |
| `isClosing`이 다시 꺼지지 않음 (리뷰 ①·②) | Low | kept | 모델 하나가 화면 하나이고 `finish()` 뒤 화면이 사라진다. 닫지 못하는 경로가 생기면 다시 본다 | confirm-card |

## Not tested
- confirm-card: `CaptureView`의 연결(어느 버튼이 어느 함수를 부르는지, 위 X↔"완료" 전환)은 테스트하지 않는다. spec Deferred, 실기기 QA
