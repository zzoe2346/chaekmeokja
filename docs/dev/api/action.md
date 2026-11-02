# 해보기 API

- 기획 문서: [`product/features/action.md`](../../product/features/action.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)


화면에서는 "해보기", API와 코드에서는 `action`입니다. 제안(`action-suggestion`)은 저장하기 전의 초안이고, 저장하면 해보기(`action`)가 됩니다. 한 세션에서 제안은 최대 3개가 한 묶음으로 나오고, 사용자는 그중 0\~3개를 골라 한 번에 저장합니다.

## POST /sessions/{sessionId}/action-suggestions

되짚어 보기를 마친 뒤 부른다. 이 세션에 제안이 이미 있으면 새로 만들지 않고 그것을 돌려준다(앱을 다시 열어도 LLM을 다시 부르지 않음).

```json
// 200
{
  "status": "proposed",
  "suggestions": [
    { "suggestionId": "ac_5q...", "content": "이번 주 회의가 끝나면 배운 점을 한 줄 적어 보기", "sources": [ { "highlightId": "hl_...", "text": "기록은 기억을 대신하지 않는다. 기록은 생각을 다시 시작하게 한다.", "bookTitle": "[책 제목]", "page": 171 } ] },
    { "suggestionId": "ac_5r...", "content": "자기 전에 오늘 떠오른 질문 하나를 메모에 남기기", "sources": [ { "highlightId": "hl_...", "text": "질문은 답보다 오래 남는다.", "bookTitle": "[책 제목]", "page": 132 } ] }
  ],
  "regenerationsLeft": 3
}
```

- 제안은 1\~3개. 남긴 문장이 적거나 서로 비슷해 억지스러운 제안만 나오면 3개를 채우지 않는다. 각 제안의 근거 문장은 이 세션에서 남긴 문장 중 1\~3개(P-ACT-01). 남긴 문장이 없는 세션이면 `409 NO_HIGHLIGHTS`.
- LLM 호출은 한 번에 묶음 전체를 만든다. 제한 시간(10초) 안에 못 받으면 `503 ACTION_UNAVAILABLE`. 앱은 "지금은 제안을 만들지 못했어요"와 함께 완료 요약으로 넘어간다(ACT-04). 나중에 다시 받는 길은 두지 않는다(결정 D16). 연기되면 워커 비동기로 바꾼다(열린 질문).
- 마친 뒤(`finish` 이후) 다시 부르면 새로 만들지 않고 `status: "finished"`와 각 제안의 결과(`todo` 또는 `dismissed`)를 돌려준다.
- S10에서 고르기 전에 나간 경우, 서재 "이어서 하기"(`GET /library`의 `pending`, `type: "action"`)에서 이 요청을 다시 불러 같은 제안을 받는다. 남은 다시 제안 횟수도 그대로다(ACT-07).
- 근거 문장은 같은 날 다른 세션의 문장을 섞지 않는다(P-ACT-01, 2026-10-30 확정).
- 세션당 `proposed` 상태는 최대 3개. 앱이 동시에 두 번 불러도 한 묶음만 생기도록, "생성 중" 표시를 먼저 차지한 요청만 LLM을 부른다. 만드는 중에 또 부르면 `409 SUGGESTION_IN_PROGRESS`이고, 잠시 뒤 다시 부르면 만든 제안을 받는다. 자리 번호 부분 유니크 인덱스가 3개를 넘지 못하게 막는다([ADR 0014](../decisions/0014-action-suggestion-concurrency.md), 잠정).
- 제안과 저장한 해보기는 같은 행이라 ID도 같다(`ac_`). 저장하면 `suggestionId`가 그대로 해보기 `id`가 된다(결정 D15).

## POST /sessions/{sessionId}/action-suggestions/regenerate

`{ "keepIds": ["ac_5q..."] }` → 새 묶음. 체크해 둔 제안(`keepIds`)은 그대로 두고 나머지만 새로 만들어, 합쳐서 최대 3개가 되게 한다. 바뀐 제안은 `replaced`. 세션당 3회를 넘으면 `409 REGENERATE_LIMIT`(P-ACT-02). LLM이 실패하면 `503 ACTION_UNAVAILABLE`이고 남은 횟수는 줄지 않는다(결정 D16). 남은 횟수는 세션 단위로 셈다.

## POST /sessions/{sessionId}/action-suggestions/finish

`Idempotency-Key` 필수. 저장과 넘기기를 하나로 처리한다.

```json
// 요청: 고른 제안만, 문구를 고쳤으면 content도
{ "accept": [ { "suggestionId": "ac_5q...", "content": "회의 끝에 배운 점 한 줄 적기" }, { "suggestionId": "ac_5r..." } ] }

// 201
{ "actions": [ { "id": "ac_...", "content": "회의 끝에 배운 점 한 줄 적기", "status": "todo" }, { "id": "ac_...", "content": "...", "status": "todo" } ] }
```

- 고른 제안은 해보기(`todo`)가 되고, 고르지 않은 제안은 `dismissed`. `accept`가 빈 배열이면 넘기기다(ACT-02).
- 고친 문구는 1\~200자. LLM이 만든 원래 문구는 `originalContent`로 따로 남긴다(ACT-03, MY-08).
- 정말로 넘긴 것과 에러로 못 받은 것을 구분해 저장률을 계산한다. 이미 마친 세션이면 첫 응답을 그대로 돌려준다(멱등). 멱등성 장부가 지워진 뒤나 다른 키로 와도 거절하지 않고 저장된 해보기로 같은 모양의 응답을 준다(ADR 0010).

## GET /sessions/{sessionId}/summary

```json
{ "readSeconds": 3480, "photoCount": 4, "savedCount": 3, "actions": [ { "id": "ac_...", "content": "..." } ], "askNotification": true }
```

`askNotification`은 이 세션의 `savedCount`가 1 이상이고, 이 세션이 그 사용자가 처음으로 문장을 남긴 세션이며, 아직 묻지 않았을 때(`notificationAsked: false`)만 `true`(ACT-05, ACT-06). 사진 0장 세션이나 문장 0개 세션에서는 항상 `false`다.

## GET /actions · GET /actions/{actionId}

- 목록: `?status=todo|done&bookId=...&cursor=...`. `todo`는 저장한 날짜 역순, `done`은 완료한 날짜 역순. 응답에 `counts: { "todo": 3, "done": 4 }`를 함께 주어 "해본 것 4"를 바로 그린다(MY-06).
- 상세: 문구, 저장·완료 날짜, 출처 문장(`highlightId`, 책, 쪽수)(MY-07).

```json
{ "id": "ac_...", "content": "회의가 끝나면 배운 점을 한 줄 적어 보기", "status": "todo", "createdAt": "...", "doneAt": null, "sources": [ { "highlightId": "hl_...", "text": "...", "bookTitle": "[책 제목]", "page": 171 } ] }
```

## PATCH /actions/{actionId}

`{ "content": "..." }`(1\~200자, 빈 문구는 `422`) 또는 `{ "status": "done" }` / `{ "status": "todo" }`. `done`이면 서버가 `doneAt`을 기록하고, `todo`로 되돌리면 지운다. 취소선과 "잠시 뒤 내려가기"는 앱의 표현이고 서버는 상태만 바꾼다(MY-06, MY-08).

## DELETE /actions/{actionId} · POST /actions/{actionId}/restore

- DELETE: `204`. 바로 지우지 않고 `deleted_at`만 찍는다(소프트 삭제). 목록에서는 즉시 빠진다.
- restore: 삭제 10분 안에만 `200`, 지나면 `410 RESTORE_EXPIRED`. 앱의 "실행 취소"는 몇 초만 뜨지만, 네트워크가 끊겨도 복구되도록 서버는 여유를 둔다. 10분이 지나면 배치가 완전히 지운다. 출처 문장은 지우지 않는다(MY-09).
