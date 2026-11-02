# Spec: 내 문장

intent: [intent.md](intent.md) · 기준: [`conventions.md`](../../common/conventions.md), [`data-model.md`](../../common/data-model.md)

새로: MY-01, MY-02, MY-03, MY-04, MY-05, P-MY-01, P-MY-02

> 2026-10-30 기획을 옮긴 것이다([ADR 0024](../../dev/decisions/0024-work-folders.md)). 아래 두 절은 옛 `docs/product/features/highlights.md`와 `docs/dev/api/highlights.md`를 링크 대상만 고쳐 그대로 옮겼다.

## 요구사항 (옛 product/features/highlights.md)

# 내 문장

남긴 문장을 모아 보고, 검색하고, 고치고, 비슷한 문장으로 잇는다.

- 개발 문서: [`dev/api/highlights.md`](spec.md)
- ID와 표기 규칙: [`README.md`](../README.md)

## 사용자 스토리와 완료 기준

| ID | 화면 | 사용자 스토리 | 완료 기준 |
| --- | --- | --- | --- |
| MY-01 | S12 | 사용자는 남긴 문장을 모아 본다 | 최근에 남긴 순서로 보인다. 카드에는 문장(최대 4줄), 책 제목, 쪽수가 보인다. 책으로 거를 수 있다 |
| MY-02 | S12 | 사용자는 문장을 검색할 수 있다 | 문장 본문, 책 제목, 저자로 검색된다. 결과가 없으면 "찾는 문장이 없어요"가 보인다 |
| MY-03 | S13 | 사용자는 문장 하나를 자세히 본다 | 문장 전체, 원본 사진, 책·쪽수, 남긴 날짜, 이 문장에서 나온 액션이 보인다 |
| MY-04 | S13 | 사용자는 비슷한 문장을 함께 본다 | "연관 있는 문장" 영역에 의미가 가까운 내 다른 문장을 최대 3개 보여 준다. 다른 책의 문장도 포함한다. 가까운 문장이 없으면 영역을 숨긴다(P-MY-01) |
| MY-05 | S13 | 사용자는 문장을 고치거나 지울 수 있다 | 문장은 OCR 원문 그대로 보여 준다. 틀린 글자는 직접 고치거나 "AI로 고치기"를 누른다. AI로 고치기는 바뀐 글자를 강조한 결과를 먼저 보여 주고, "적용"을 눌러야 바뀐다(적용 뒤 다시 직접 고칠 수 있다). 고칠 글자가 없으면 "고칠 글자를 찾지 못했어요"만 보여 주고 적용 버튼은 없다. 원문은 따로 보관하고, 어떻게 고쳤는지(직접·AI)도 남긴다(P-MY-02). 되짚어 보기(S08)에서는 고치지 않는다. 지우면 확인 후 삭제되고 복습 대상에서도 빠진다. 이 문장에서 나온 해보기는 지우지 않고, 출처를 "지운 문장"으로 보여 준다 |

## 정책

숫자는 초안이며 개발하며 실제 데이터로 조정한다. 바꾸면 이 표를 먼저 고친다.

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-MY-01 | 비슷한 문장 | 임베딩 유사도 상위 3개, 기준 미만은 제외 | 억지로 채우지 않는다. 기준은 실제 데이터로 정한다 |
| P-MY-02 | 글자 고치기 | (확정, 2026-10-30) 자동 교정은 하지 않는다. 사용자가 누를 때만 AI 교정을 부르고, 결과는 미리 보고 적용한다. 고치기는 문장 상세에서만 | LLM 비용은 누를 때만 들고, AI가 뜻을 바꿔도 사용자가 보고 고른다. 문장 수정률(직접·AI)을 OCR 정확도 기준선으로 쓴다. 수정률이 높으면 되짚어 보기에서도 고치게 할지 다시 본다(`metrics.md` 검증할 가설) |

## 설계 (옛 dev/api/highlights.md)

# 내 문장 API

- 기획 문서: [`product/features/highlights.md`](spec.md)
- 공통 규칙·에러 코드·상태 값: [`conventions.md`](../../common/conventions.md)

## GET /highlights

`?bookId=&q=&cursor=&limit=`. 최근에 남긴 순서. `q`는 문장 본문(고친 글자가 있으면 그것)·책 제목·저자에서 찾는다(MY-01, MY-02). 첫 버전은 PostgreSQL `pg_trgm` 인덱스로 부분 일치 검색을 하고, 형태소 검색은 필요할 때 본다.

```json
{
  "items": [
    { "id": "hl_...", "text": "질문은 답보다 오래 남는다.", "sentenceCount": 1, "book": { "id": "bk_...", "title": "[책 제목]" }, "page": 132, "markType": "highlighter", "savedAt": "..." }
  ],
  "nextCursor": "eyJ..."
}
```

목록은 본문을 다 내려주고 4줄 자르기는 앱이 한다. `text`는 고친 글자가 있으면 그것, 없으면 원문.

## GET /highlights/{highlightId}

목록 항목 + `originalText`(OCR 원문), `editMethod`(`null`·`manual`·`ai`), `photoId`(원본은 `GET /photos/{photoId}/image`, 쪽수는 `PATCH /photos/{photoId}`로 고침), `actions`(이 문장에서 나온 해보기). 직접 입력한 문장은 `markType: "manual"`이고 `originalText`가 없다(MY-03).

## GET /highlights/{highlightId}/similar

`{ "items": [ { "id": "hl_...", "text": "...", "bookId": "bk_...", "bookTitle": "...", "page": 171, "score": 0.83 } ] }`. 앱은 `bookId`로 "같은 책"을 판단해 "같은 책, 171쪽"처럼 보여 준다(결정 D19). pgvector 코사인 유사도 상위 3개, 기준 미만은 빼고 빈 배열이면 앱이 영역을 숨긴다. 임베딩이 아직 없는 문장(방금 남긴 것)도 빈 배열(MY-04, P-MY-01).

## PATCH /highlights/{highlightId} · DELETE

- PATCH: `{ "editedText": "...", "editMethod": "manual" | "ai" }`. AI 교정 결과를 적용했으면 `ai`, 직접 고쳤거나 AI 결과를 다시 손봤으면 `manual`. 1자 이상, 빈 문구는 `422 VALIDATION_FAILED`. `editedText: null`이면 원문으로 되돌린다. 원문(`text`)은 바꾸지 않는다. 글자를 고치면 임베딩을 다시 만든다(MY-05, P-MY-02).
- DELETE: `204`. 소프트 삭제(`deleted_at`)라 목록·검색·비슷한 문장·복습 후보에서 빠지고, 계정 삭제 때 실제로 지워진다(결정 D17). 복습 대상에서 빠지고, 이 문장에서 나온 해보기는 남되 출처가 "지운 문장"으로 표시된다. 오늘의 문장(`REVIEWS`의 오늘 행)이면 그날은 복습 없음(서재 `todayReview: null`, 푸시 안 보냄, P-RVW-03).

## POST /highlights/{highlightId}/ai-correction

"AI로 고치기"(MY-05). 본문 없음. 지금 보이는 글자(고친 글자가 있으면 그것)를 LLM에 보내 고친 결과를 돌려주기만 하고 **저장하지 않는다.** 앱은 바뀐 부분을 강조해 보여 주고, 사용자가 "적용"을 누르면 위 PATCH(`editMethod: "ai"`)를 부른다.

```json
// 200
{ "suggestedText": "기록은 기억을 대신하지 않는다.", "changed": true, "promptVersion": "fix-v1" }
```

- 바꿀 것이 없으면 `changed: false`이고 `suggestedText`는 지금 글자와 같다.
- LLM에는 그 문장과 같은 사진의 앞뒤 문장(`PAGE_SENTENCES`)을 맥락으로 준다. 원문과 지나치게 다르면(글자 수 차이 등, 기준은 개발 중에 정함) 결과를 버리고 `changed: false`로 돌려준다. 뜻이 바뀌는 것을 막기 위해서다.
- 제한 시간 10초. 실패하면 `503 AI_CORRECTION_UNAVAILABLE`, 앱은 "지금은 고치지 못했어요"를 보여 준다. LLM을 부르는 요청이라 따로 요청 제한을 건다(`conventions.md`).
- 직접 입력한 문장(`markType: "manual"`)에도 쓸 수 있다.
