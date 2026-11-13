# Plan: 해보기 제안의 LLM 비용 줄이기와 끄는 스위치 (ACT-08)

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- 정책 값은 `PolicyProperties`(`max-regenerations: 3`, `action-llm-calls-max: 6`)에서 읽고, `ActionSuggestionService`가 상한을 건다. 되짚어 보기 완료의 `next`는 `ReviewService.completeView`가 남긴 문장 수로 정한다.
- LLM 연결 값은 `LlmProperties`(`common/config`). 키가 비면 `LlmClient`가 빈 값을 주고 제안은 503이다.
- 먼저 머지: 고칠 머지된 테스트 `server/src/test/java/com/chaekmeokja/acceptance/actionsuggest/`의 `Act01SuggestTest`, `Act02RegenerateTest`, `PAct04LlmCallCapTest`, `PAct04RegenerateCapTest` (정책 값 3·6을 테스트 설정에 고정하는 준비 고침, 폴더 없는 PR)

## Shape
- `LlmProperties`에 `boolean actionSuggestEnabled`(`chaekmeokja.llm.action-suggest-enabled`, `${ACTION_SUGGEST_ENABLED:true}`)
- `ReviewService.completeView`: 스위치가 꺼져 있으면 `next`는 `summary`
- `ActionSuggestionService.suggest`/`regenerate`: 검사 뒤, LLM을 부를 차례에서 스위치가 꺼져 있으면 선점하지 않고 503 `ACTION_UNAVAILABLE`
- `application.yml`: `max-regenerations: 1`, `action-llm-calls-max: 3`. `docs/common/conventions.md`, `.env.example` 같이 고침

## Verify
- 전체: `cd server && ./gradlew test`
- 단위별: `./gradlew test --tests 'com.chaekmeokja.acceptance.actionsuggest.*'`, `--tests 'com.chaekmeokja.acceptance.reviewlookback.*'`

## Units

### 1. 다시 제안 1회와 세션당 호출 3번
- Branch: action-limits
- Depends on: none
- Done when: ACT-02, ACT-01
- Tests: V2, V3, V4, V11
- Touches: 설정(`application.yml`), 문서(conventions)
- Risk: 자원소모
- Size: S

### 2. 해보기 스위치
- Branch: action-switch
- Depends on: 1
- Done when: ACT-08
- Tests: V1, V5, V6, V7, V8, V8b, V9, V10, V12
- Touches: common config, review application(완료 응답), action application(제안·다시 제안), `.env.example`
- Risk: 자원소모
- Size: M

## App-only
none

## Rejected
- `app-config`에 `actionSuggestEnabled` 필드: API·iOS가 바뀐다(spec Decisions).
- 스위치 단위를 앞에 두기: 상한 값 바꾸기가 더 작고, 스위치 테스트가 새 상한 위에서 돌게 하려고 뒤에 둔다.

## Deferred
- spec Deferred와 같음.
