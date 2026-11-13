# Spec: 해보기 제안의 LLM 비용 줄이기와 끄는 스위치 (ACT-08)

intent: [intent.md](intent.md) · previous: [`2026-11-05-action-suggest`](../2026-11-05-action-suggest/spec.md)
depends: none
roadmap: 6
linear: SEO-85

## Design

### 스위치 (ACT-08)

- 설정 `chaekmeokja.llm.action-suggest-enabled`(환경변수 `ACTION_SUGGEST_ENABLED`, 기본 `true`). `LlmProperties`에 더한다.
- 꺼져 있을 때:
  - `POST /sessions/{id}/review/complete`(REV): 응답 `next`가 남긴 문장 수와 상관없이 `summary`. 나머지 응답과 저장은 그대로.
  - `POST /sessions/{id}/action-suggestions`: 세션 검사(404, 409 `INVALID_STATE`, 409 `NO_HIGHLIGHTS`)는 지금 순서대로 한 뒤, 이미 만든 제안(`generated`)이 있으면 그 제안을 그대로 준다. 만들 차례면 LLM을 부르지 않고 503 `ACTION_UNAVAILABLE`. `llm_calls_used`는 늘지 않고 상태 행은 `none` 그대로.
  - `POST /sessions/{id}/action-suggestions/regenerate`: 409 검사(`INVALID_STATE`, `REGENERATE_LIMIT`, `SUGGESTION_IN_PROGRESS`)와 422 검사 뒤, LLM을 부르지 않고 503 `ACTION_UNAVAILABLE`. 제안 행과 `regenerations_used` 그대로.
  - 저장(`finish`), 해보기 목록, 서재의 "이어서 하기" 해보기 줄은 그대로. 이미 만든 제안은 LLM 없이 읽기만 하므로 막지 않는다.
- 켜고 끄기는 서버 재시작으로 반영된다. 끈 동안 남긴 세션은 다시 켜도 해보기 화면으로 가지 않는다(`next`는 완료 때 한 번만 준다).

### 정책 값 (바뀜)

| ID | 이름 | 값 | 이유 |
| --- | --- | --- | --- |
| P-ACT-02 | 다시 제안 횟수 | 세션당 **1회**(전 3회). 실패는 세지 않는다 | 무료 크레딧 기간의 비용 상한 |
| P-ACT-04 | LLM 호출 상한 | 세션당 실제 호출 **3번**(전 6번), 실패 포함 | 첫 제안 1 + 다시 제안 1 + 실패 여유 1 |

- `application.yml`: `max-regenerations: 1`, `action-llm-calls-max: 3`.
- `GET /app-config` `policies.maxRegenerations`는 1. 앱은 이 값과 응답의 `regenerationsLeft`를 따르므로 바꾸지 않는다.
- 같이 고칠 문서: `docs/common/conventions.md`의 `maxRegenerations` 예시와 `REGENERATE_LIMIT` 줄("3회 초과"), `.env.example`에 `ACTION_SUGGEST_ENABLED` 설명 줄.

### API 계약

- 필드·에러 코드를 더하거나 바꾸지 않는다. `next: summary`와 503 `ACTION_UNAVAILABLE`은 이미 있는 값이다. 나간 앱이 깨지지 않는다.

## Decisions

- 스위치를 끄면 앱이 해보기 화면을 건너뛴다(사용자 결정 2026-11-13). 서버가 `next`를 `summary`로 주는 방식으로 한다. 앱은 이미 `next`로 갈 곳을 정하므로(`ReviewModel.complete`) 앱도 `app-config`도 바꾸지 않는다. 버린 것: `app-config`에 `actionSuggestEnabled`를 더해 앱이 건너뛰기(API·iOS 둘 다 바뀜), 서버만 503(세션마다 안내 화면이 뜸).
- 스위치는 환경변수다. DB 값으로 재시작 없이 바꾸는 것은 Out of scope (사용자 결정).
- 꺼져 있어도 이미 만든 제안은 보여 준다 (LLM 비용이 없고, "이어서 하기"에서 연 세션이 빈 화면이 되지 않게).
- 스위치를 `LlmProperties`(`common/config`)에 둔다 (review·action 두 모듈이 읽고, 둘 다 이미 `common`에 기댄다. review가 action에 기대지 않는다).
- 머지된 action 인수 테스트는 정책 값 3·6을 숫자로 판정한다. 그 테스트들은 정책 값이 아니라 동작(상한에 닿으면 막음)을 본다. 그래서 고치지 않고, 준비만 바꿔 테스트 설정에서 그 값을 3·6으로 고정한다. 새 값 1·3은 이 폴더의 Verify가 본다.
  - 고칠 머지된 테스트(준비만): `server/src/test/java/com/chaekmeokja/acceptance/actionsuggest/` 아래 `Act01SuggestTest`, `Act02RegenerateTest`, `PAct04LlmCallCapTest`, `PAct04RegenerateCapTest`가 쓰는 테스트 설정에 `chaekmeokja.policies.max-regenerations=3`, `chaekmeokja.policies.action-llm-calls-max=6` (새 동작: V2, V3, V4, V11)
- 위험: 자원소모. 꺼진 상태의 요청이 상한을 쓰지 않는지(V6)와, 켜진 상태에서 새 상한이 지켜지는지(V3·V4)를 짝으로 본다 (위험: 자원소모, 묻지 않음).
- Dependencies: none

## Verify

- V1 (ACT-08) 스위치 꺼짐, 문장 2개를 남기고 되짚어 보기 완료 → 200 `next: summary`, `next` 밖의 응답 필드·세션 상태·저장된 문장은 켜짐일 때와 같음 / 대조: 스위치 켜짐, 같은 입력 → `next: action`
- V2 (ACT-02) 기본 설정에서 `GET /app-config` → `policies.maxRegenerations` 1, `maxActionSuggestions` 3 그대로
- V3 (ACT-02) 기본 설정, 제안을 받은 세션에서 다시 제안 → 200 `regenerationsLeft` 0 / 한 번 더 → 409 `REGENERATE_LIMIT`, LLM 호출 수 그대로
- V4 (ACT-01) 기본 설정, LLM이 계속 실패 → 제안 요청 3번은 LLM을 부르고 503, 네 번째는 LLM을 부르지 않고 503, `llm_calls_used` 3 / 대조: 두 번 실패 뒤 세 번째 성공 → 200
- V5 (ACT-08) 스위치 꺼짐, 제안이 없는 완료 세션에 제안 요청 → 503 `ACTION_UNAVAILABLE`, LLM 호출 0, 상태 `none`, `llm_calls_used` 0 / 대조: 스위치 켜짐 → 200
- V6 (ACT-08) 스위치 꺼짐, 같은 세션에 제안 요청 5번 → 모두 503, `llm_calls_used` 0 (상한을 쓰지 않음)
- V7 (ACT-08) 스위치 꺼짐, 이미 `generated`인 세션에 제안 요청 → 200 같은 제안, LLM 호출 0 / 다시 제안 → 503 `ACTION_UNAVAILABLE`, 제안 행 그대로, `regenerations_used` 그대로
- V8 (ACT-08) 스위치 꺼짐, `generated` 세션의 제안을 저장(finish) → 201, 해보기 목록에 보임 (지금도 맞음: finish는 LLM을 부르지 않음)
- V8b (ACT-08) 스위치 꺼짐, `generated` 세션 → `GET /library` 이어서 하기에 해보기 줄이 나옴 (지금도 맞음: 서재는 스위치를 보지 않음)
- V9 (ACT-08) 스위치 꺼짐, 남긴 문장 0개로 완료 → `next: summary` (지금도 맞음: 문장이 없으면 원래 summary)
- V11 (ACT-01) 기본 설정, 첫 제안 성공(호출 1) → 다시 제안 성공(호출 2, `regenerationsLeft` 0) → 남은 호출 1. 첫 제안이 두 번 실패한 세션(호출 2)에서 세 번째 성공 → 200, 그 뒤 다시 제안 → 503 `ACTION_UNAVAILABLE`, LLM 호출 0, `llm_calls_used` 3 (다시 제안 성공도 상한에 셈)
- V12 (ACT-08) 스위치 꺼짐, 검사 순서: 완료 전 세션 → 409 `INVALID_STATE` / 문장 0개 세션 → 409 `NO_HIGHLIGHTS` / 남의 세션 → 404 / 다시 제안을 다 쓴 세션 → 409 `REGENERATE_LIMIT` / 잘못된 `keepIds` → 422 `VALIDATION_FAILED` / `generating` 세션 → 409 `SUGGESTION_IN_PROGRESS` (모두 503 아님) / 대조: 검사를 모두 통과한 세션 → 503
- V10 (ACT-08) `ACTION_SUGGEST_ENABLED`가 없음 → 켜짐으로 동작(V1 대조와 같음)

## Deferred

- 재시작 없이 바꾸는 스위치(DB 값, 관리 API).
- 스위치를 끈 동안 남긴 세션에 나중에 해보기를 열어 주는 길. 지금은 없다.
- 크레딧 잔액을 보고 스위치를 저절로 끄기.
