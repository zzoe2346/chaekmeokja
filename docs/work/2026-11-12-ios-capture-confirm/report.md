# Report: 촬영 확인 카드 (찍은 사진을 보고 저장할지 고르기)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: build: 먼저 머지할 PR #290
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

## Changes


## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
