# 이벤트 정의

**원칙**: 결과(무엇이 저장됐나)는 서버 DB에서 계산하고, 저장되지 않는 행동(펼침, 경고 노출, 푸시 열기)만 클라이언트 이벤트로 보냅니다. 클라이언트 이벤트는 묶어서 `POST /events`로 보내고 PostgreSQL `events` 테이블(`user_id`, `name`, `props jsonb`, `occurred_at`)에 쌓습니다. 외부 분석 도구는 쓰지 않습니다.

| 이벤트 | 언제 | 주요 속성 | 출처 | 관련 ID |
| --- | --- | --- | --- | --- |
| session\_started / session\_ended | 세션 시작·종료 | `ended_reason`(user·auto), 읽은 시간, 사진 수 | 서버 | SES-01, SES-03, SES-04 |
| photo\_captured | 셔터 | `blur_warning`, `retaken` | 클라이언트 | CAP-01\~03 |
| photo\_uploaded | 서버 수신 | 촬영\~수신 시간, 재시도 여부 | 서버 | CAP-04, CAP-05 |
| job\_finished | 분석 작업 종료 | `status`, `duration_ms`, `attempts`, `ocr_confidence`, 감지한 표시 수 | 서버 | P-JOB-01\~03 |
| llm\_called | LLM 호출 | `purpose`(추천·AI 교정·액션), 모델, 프롬프트 버전, 토큰, 비용, 지연, 성공 여부 | 서버. 액션 호출은 아직 기록하지 않음(`work/2026-11-05-action-suggest` Deferred) | REV-06, ACT-01 |
| review\_photo\_viewed | 되짚어 보기에서 사진 한 장을 봄 | `shot_order`, 머문 시간 | 클라이언트 | REV-01, REV-12 |
| highlight\_saved | 되짚어 보기 완료 | `detected_by`, `mark_type`, 문장 수, 미리 선택 여부 | 서버(`HIGHLIGHTS`) | REV-02\~03 |
| preselect\_unchecked / recommendation\_accepted | 저장 시점 | — | 서버(`review_status`) | REV-02, REV-06 |
| more\_sentences\_opened | 다른 문장 펼침 | 펼친 뒤 더한 개수 | 클라이언트 | REV-14 |
| group\_split / group\_rejoined | 나누기·다시 합치기 | 묶음 문장 수, 나눈 조각 수 | 클라이언트 | REV-04, REV-05 |
| low\_ocr\_resolved | 낮은 인식 사진에서 선택 | `choice`(retake·manual·skip) | 클라이언트 | REV-08, REV-10 |
| action\_shown / saved / regenerated / skipped / completed | 액션 단계별 | `regenerate_count`(`ACTION_SUGGESTION_STATES.regenerations_used`), 문구 수정 여부 | 서버(`ACTION_ITEMS`, `ACTION_SUGGESTION_STATES`). 아직 기록하지 않음(`work/2026-11-05-action-suggest` Deferred) | ACT-01\~04, MY-06 |
| highlight\_edited | 문장 상세에서 글자 고침 | `edit_method`(manual·ai), AI 결과를 보고 적용했는지 | 서버(`HIGHLIGHTS`) | MY-05 |
| ai\_correction\_shown | AI 교정 결과를 봄 | `changed`, 적용·취소 | 클라이언트 | MY-05, P-MY-02 |
| notification\_permission | 처음 문장을 남긴 세션 완료 요약의 권한 응답 | `granted`, 고른 시간 | 클라이언트 | ACT-06 |
| review\_push\_sent / review\_opened | 푸시 발송·복습 카드 또는 서재 복습 문장 열기 | `entry`(push·library), 문장 나이(일) | 서버(`REVIEWS.push_sent_at`, 이벤트 표에 쓰지 않음) / 클라이언트(`review_opened`, 아직 수집하지 않음) | RVW-01, RVW-03, RVW-04 |
| settings\_changed | 알림·미리보기 설정 변경 | 바뀐 항목, 이전·이후 값 | 서버 | SET-01, SET-02 |

문장 본문은 이벤트에 넣지 않습니다. 이벤트에는 ID와 숫자만 남겨, 계정을 지울 때 같이 지우기 쉽게 합니다(P-DATA-01).


## API: 이벤트 수집

### POST /events

저장되지 않는 행동(다른 문장 펼침, 흐림 경고, 복습 카드 열기 등)만 앱이 모아서 보냅니다. 저장 결과로 알 수 있는 것은 서버가 직접 기록하므로 보내지 않습니다. 이벤트 이름과 속성은 위 표를 따릅니다.

```json
{
  "events": [
    { "eventId": "8b1e...", "name": "more_sentences_opened", "occurredAt": "2026-10-24T01:20:11Z", "sessionId": "se_...", "props": { "photoId": "ph_...", "addedCount": 1 } },
    { "eventId": "8b1f...", "name": "low_ocr_resolved", "occurredAt": "2026-10-24T01:21:40Z", "sessionId": "se_...", "props": { "choice": "manual" } }
  ]
}
```

- 한 번에 최대 100개. 앱은 30초마다, 또는 앱이 백그라운드로 갈 때 보낸다.
- `eventId`(앱이 만든 UUID)로 중복을 걸러, 재전송해도 한 번만 쌓인다.
- 응답은 `202 { "accepted": 2, "rejected": [] }`. 이름이 목록에 없거나 속성이 틀린 것은 `rejected`에 이유와 함께 돌려주고 나머지는 받는다.
- 문장 본문은 넣지 않는다. ID와 숫자만.
