# Plan: 해보기 제안·저장·목록

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- review-look-back(#100~#107)가 `highlights`·`review_completed_at`·`idempotency_keys`(V9), `Highlights`, event의 `Idempotency`, `/library` `pending`의 review 줄을 만들었다. photo-capture가 `SessionsDeleting`·`photo_count`·`page_number`를 만들었다.
- `action` 모듈이 없다. `ErrorCode`에 `NO_HIGHLIGHTS`·`REGENERATE_LIMIT`·`SUGGESTION_IN_PROGRESS`·`RESTORE_EXPIRED`·`ACTION_UNAVAILABLE`가 있고, 정책 `max-action-suggestions`·`max-regenerations`·`action-restore-seconds`가 설정에 있다. 책 상세 `actionCount`는 0 고정.
- 열린 PR 없음. 먼저 머지돼야 하는 PR 없음.

## Shape

- `V10__action.sql`: `action_suggestion_states`, `action_items`, `action_sources`와 인덱스(spec "데이터"). 단위 1에서 모두 만든다.
- action(새 모듈): `ActionSuggester`(application)·`AnthropicActionSuggester`(infra), `SuggestionStates`(선점·저장·되돌리기 쿼리), `ActionSuggestionService`, `ActionService`, 컨트롤러 둘(`/sessions/{id}/action-suggestions…`·`/summary`, `/actions…`). 공개 `Actions.pending`·`pendingCount`·`countForBook`, `SessionsDeleting` 리스너.
- session 공개에 더함: `Sessions.reviewed(userId, sessionPublicId)`, `Sessions.ended(sessionIds)`. highlight 공개에 더함: `Highlights.confirmedOf`·`refs`·`firstConfirmedSessionId`. user 공개에 더함: `UserAccounts.notificationAsked`.
- 설정 더함: `action-llm-calls-max`, `action-generating-stale-after`, `action-llm-timeout`, `action-source-input-max`, `chaekmeokja.llm.api-key`·`action-model`. 의존성 `com.anthropic:anthropic-java`.
- 테스트 도우미: `acceptance.support`에 가짜 `ActionSuggester`(정한 답·기다림·실패·입력 기록)와 "표준 세션" 도우미(더하기만).
- 의존: action → session·highlight·book·user·event, library → action.

## Verify

- 전체: `cd server && ./gradlew test`
- 단위별: `./gradlew test --tests 'com.chaekmeokja.acceptance.actionsuggest.*'`, 단위 1·8은 `--tests 'com.chaekmeokja.ModularityTest' --tests 'com.chaekmeokja.ArchitectureRulesTest' --tests 'com.chaekmeokja.*DirectionTest'`도

## Units

### 1. 되짚어 보기를 마치면 이번 세션 문장으로 제안을 받는다
- Branch: action-suggest
- Depends on: none
- Done when: ACT-01(오래된 생성·호출 상한 빼고), ACT-04, ACT-07(다시 불러도 같은 제안)
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V17, V57, V58
- Touches: action(새 모듈 api·application·domain·infra), session·highlight 공개 인터페이스, 마이그레이션 V10, common 정책 설정, build 의존성, test support(가짜 LLM·표준 세션)
- Risk: 외부호출, 자원소모, 데이터노출, 동시성
- Size: L

### 2. 멈춘 생성은 다음 요청이 가져가고, 호출은 세션당 6번까지
- Branch: action-stale-cap
- Depends on: 1
- Done when: ACT-01(동시에 불러도 한 묶음, 오래된 `generating`), P-ACT-04
- Tests: V14, V15, V16
- Touches: action application·infra(선점·저장 조건)
- Risk: 동시성, 자원소모, 시간
- Size: S

### 3. 고르지 않은 것만 다시 제안받는다
- Branch: action-regenerate
- Depends on: 2
- Done when: ACT-02(다시 제안), P-ACT-02
- Tests: V18, V19, V20, V21, V22, V23, V24, V60
- Touches: action api·application
- Risk: 동시성, 자원소모
- Size: M

### 4. 골라 저장하거나 넘긴다
- Branch: action-finish
- Depends on: 3
- Done when: ACT-02(저장·넘기기), ACT-03
- Tests: V25, V26, V27, V28, V29, V30, V31, V32, V33, V34
- Touches: action api·application, event 공개 인터페이스(`Idempotency` 사용)
- Risk: 중복, 동시성, 부분실패
- Size: M

### 5. 저장한 해보기를 보고, 고치고, 완료 표시한다
- Branch: action-list
- Depends on: 4
- Done when: MY-06, MY-07, MY-08, LIB-04(`actionCount`)
- Tests: V40, V41, V42, V43, V44, V45, V46, V52
- Touches: action api·application, highlight 공개 인터페이스(`refs`), book 공개 인터페이스(소유 확인·제목), library application(`actionCount`)
- Risk: 권한, 자원소모
- Size: M

### 6. 해보기를 지우고 10분 안에 되살린다
- Branch: action-delete
- Depends on: 5
- Done when: MY-09, ACT-07(마친 뒤 제안 받기의 `result`)
- Tests: V35, V47, V48, V49, V55
- Touches: action api·application
- Risk: 권한, 시간
- Size: S

### 7. 오늘의 독서를 요약해 본다
- Branch: action-summary
- Depends on: 6
- Done when: ACT-05, ACT-06
- Tests: V36, V37, V38, V39, V54, V56
- Touches: action api·application, highlight 공개 인터페이스(`firstConfirmedSessionId`), user 공개 인터페이스(`notificationAsked`)
- Risk: 권한
- Size: M

### 8. 서재에서 고르다 만 제안을 이어서 고르고, 책을 지우면 해보기도 지운다
- Branch: action-library
- Depends on: 7
- Done when: ACT-07(`pending`), LIB-05(해보기)
- Tests: V50, V51, V53, V59
- Touches: library application·api, action 공개 인터페이스·`SessionsDeleting` 리스너, session 공개 인터페이스(`ended`), docs(common 문서, `.env.example`)
- Risk: 부분실패, 자원소모, 권한
- Size: M

## App-only

- 화면 동작: 체크, 취소선, 밀어서 삭제, 실행 취소 표시 시간, 알림 시간 묻기 화면(S10·S11·S14·S18)

## Rejected

- 표만, API만 만드는 단위: 혼자 테스트할 수 없다.
- 동시성(V12~V16)을 한 단위에: 선점은 첫 단위에 있어야 V12·V13이 맞고, 오래된 생성·시도 번호·호출 상한만 따로 떼야 V14~V16이 구현 전에 실패한다.
- 권한·401 Verify(V54·V55·V56)를 첫 단위에: 그 API가 모두 생기는 단위에 둬야 확인이 된다.

## Deferred

- spec Deferred 그대로(사용자별 LLM 요청 제한, 완전 삭제 예약 작업, 이벤트, "지운 문장" 표시, 계정 삭제 때 정리, 워커 미리 만들기, 실제 Anthropic API 테스트)
- 옛 폴더 `docs/work/2026-10-30-action` 지우기와 `work/README.md` 옛 형식 표의 줄: 다른 작업 폴더는 `/ship` 검사 3이 막는다. 줄에 "옮김"만 적는다
