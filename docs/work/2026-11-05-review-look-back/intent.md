# Intent: 되짚어 보기 조회·임시 저장·완료

## Problem

- 사진을 찍고 세션을 끝내면 `reviewing`이 되지만, 그다음에 갈 곳이 없다.
  - 사진마다 표시한 문장·추천 문장을 볼 API가 없다.
  - 고른 것을 남길 API도, 내 문장으로 확정할 API도 없다.
- 워커가 쓸 페이지 문장 표(`page_sentences`)가 아직 없다. 스키마는 서버 Flyway가 맡는다.
- 되짚어 보기를 마친 세션과 사진 없이 끝난 세션을 서버가 구분하지 못한다. 마친 세션에도 사진이 들어온다.
- 근거:
  - 옛 기획 [`2026-10-30-review`](../2026-10-30-review/spec.md)의 REV-01~15·P-REV-01~07
  - CAP 설계(`2026-11-05-photo-capture`)의 Deferred
  - 로드맵 5번, [ADR 0013](../../dev/decisions/0013-review-complete-transaction.md)

## Outcome

- 앱이 세션의 사진을 찍은 순서대로 받아 표시한 문장(미리 선택)과 추천 문장을 보여 준다.
- 사진마다 고른 것을 임시 저장하고, 닫았다 와도 이어서 한다.
- 완료하면 고른 것이 내 문장(`confirmed`)으로, 보여 줬지만 고르지 않은 것이 `dismissed`로 남는다. 세션은 `done`이 되고 `ReviewCompleted` 이벤트가 기록된다.
- 두 번 눌러도 문장은 한 번만 생긴다.
- 워커 결과(페이지 문장, 표시, 추천 순위, 사진 상태)는 테스트 지원 코드가 워커처럼 DB에 써서 흉내 낸다.

## Done when

| ID | 사용자 스토리 | 완료 기준 |
| --- | --- | --- |
| REV-01 | 분석이 끝난 사진부터 바로 본다 | `GET /sessions/{id}/review`가 사진을 `shotOrder` 순으로 준다. 분석 중이면 `processing`과 다시 부를 간격을 준다 |
| REV-02·03 | 표시한 문장은 미리 골라져 있고, 이어 칠한 문장은 하나로 묶인다 | `marked`가 같은 사진의 `mark_group`대로 묶인 범위로 나온다 |
| REV-06 | 추천 문장을 본다 | `recommended`는 사진당 최대 2개, `marked`와 겹치는 것은 뺀다 |
| REV-14 | 표시하지 않은 문장도 고른다 | `GET /photos/{id}/sentences`가 페이지 문장 전체를 순서대로, 표시·추천 꼬리표와 함께 준다 |
| REV-07 | 원본 사진을 크게 본다 | `GET /photos/{id}/image`가 5분짜리 서명 주소를 준다 |
| REV-04·05·10·13 | 고른 것·나눈 것·직접 입력·건너뛰기를 남기고 이어서 한다 | `PUT …/review/photos/{photoId}`가 사진 한 장의 선택을 통째로 저장하고, 조회의 `draft`로 돌려준다. 틀린 범위는 `422 INVALID_SELECTION` |
| REV-12 | 마치면 고른 문장이 내 문장이 된다 | `POST …/review/complete`가 문장을 확정하고 세션을 `done`으로 한다. 응답은 `savedCount`, `next`(`action`, 0개면 `summary`) |
| REV-12 | 두 번 눌러도 한 번만 | 같은 `Idempotency-Key`나 이미 마친 세션에 다시 보내면 같은 응답, 문장은 그대로 |
| REV-01 | 분석이 안 끝났으면 마칠 수 없다 | 분석 중인 사진이 있으면 `409 REVIEW_NOT_READY` |
| REV-08 | 다시 찍으면 이전 사진의 결과가 남지 않는다 | 다시 찍기 등록 때 이전 사진의 페이지 문장·임시 저장이 지워진다 |
| CAP-05 | 마친 세션에는 사진이 들어가지 않는다 | 되짚어 보기를 마친 세션에 사진을 등록하면 `409 SESSION_CLOSED` |
| REV-13 | 서재에서 이어서 한다 | `GET /library`의 `pending`에 `reviewing` 세션이 최근 순으로 나온다 |
| — | 남의 세션·사진에는 닿지 않는다 | 남의 세션·사진에 다섯 API를 부르면 `404 NOT_FOUND` |

## Out of scope

- `ReviewCompleted`를 받는 쪽(임베딩 작업 등록, 해보기, 복습): 각 기능 폴더. 이번에는 내고 기록만 한다
- 내 문장 API(MY-01~05)와 책 상세 `highlightCount`, `/library`의 `recentHighlights`: highlights
- `pending`의 "`proposed` 해보기가 남은 `done` 세션" 부분: action
- 워커의 실제 분석과 큐 가져가기, 낮은 인식 판정(P-REV-03): 워커
- 화면 지표(펼침 비율, 해제율 화면): 앱 이벤트. 서버는 `dismissed`·`detectedBy`만 남긴다
- 화면 동작(나누기 버튼, 오프라인 안내, "N장 올리는 중"): 앱
