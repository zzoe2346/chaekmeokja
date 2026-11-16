# Report: 화면 문구와 배치 다듬기 (QA13 낮음 11개, 보통 6개)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 로그·이벤트에 문장 본문을 남기는 곳이 없고 21은 이미 받은 값을 화면에만 그린다고 정함 (spec Decisions, 위험: 데이터노출, 묻지 않음)
- slice: 단위가 8개다. 서버 상한(18)과 설정 화면(07·19·20·23)은 따로 기다릴 필요가 없어 폴더를 둘로 나눴어야 했다

## Assumptions

- slice: 문서 고침(06과 08·09·10·15 규칙, `screens.md`, `conventions.md`)을 마지막 단위 하나에 모음 (V32가 문서 전체를 한 줄로 봄)
- slice: 서재 오늘의 문장 카드(IOS-19)를 출처 줄 단위 3에 넣음 (spec Decisions가 같은 SentenceCard 규칙으로 봄)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
