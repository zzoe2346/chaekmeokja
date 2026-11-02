# 작업 폴더

동작을 바꾸는 일은 여기서 시작한다([ADR 0024](../dev/decisions/0024-work-folders.md)). 처음 만든 작업은 [`2026-11-02-sdlc-harness/`](2026-11-02-sdlc-harness/)다.

## 폴더

- 이름: `<YYYY-MM-DD>-<짧은 이름>`(예: `2026-12-10-reminder-30min`). 날짜는 intent를 쓰기 시작한 날.
- 파일은 셋. intent는 [`_template/intent.md`](_template/intent.md)를 따른다. spec과 plan은 템플릿 없이 쓰고, 아래 "필수 요소"만 지킨다(Claude 플레이북: intent만 합의된 템플릿을 두고, spec은 프롬프트로, plan은 플랜 모드의 결과를 그대로 남긴다).

| 파일 | 답하는 질문 | 사람이 머지하면 |
| --- | --- | --- |
| `intent.md` | 왜 하나, 무엇이 달라지면 되나 | 이 작업을 채택 |
| `spec.md` | 정확히 어떻게 동작해야 하나(요구사항과 API 설계) | 범위와 결정을 승인 |
| `plan.md` | 무엇을 어떤 순서로 바꾸고, 무엇으로 증명하나 | 계획을 승인, 빌드 시작 |

- 폴더 없이 하는 것: 문서 오타, 주석, CI·도구 손질, 의존성 패치 버전.

## 필수 요소

기계(CI)가 읽는 것만 정해져 있다. 나머지 모양은 자유다.

| 파일 | 필수 | 읽는 검사 |
| --- | --- | --- |
| `spec.md` | 머리의 `새로:` / `바꿈:` / `결번:` 선언, 첫 칸이 기능 ID인 요구사항 표(선언과 같은 ID) | `work-index` |
| `plan.md` | 층 목록(층마다 바꿀 파일), 증명 표(머리글에 `ID`와 `테스트` 칸, 줄마다 테스트 클래스) | `plan-check`, `plan-first` |

## 쌓기만 한다

- `main`에 들어간 폴더의 `intent.md`, `spec.md`는 고치지 않는다. 바꾸려면 새 폴더를 만든다. Flyway 마이그레이션과 같다.
- `plan.md`는 그 작업의 빌드가 끝날 때까지 같은 폴더의 브랜치(`work/<폴더>/*`)에서 고친다. 구현이 계획에서 벗어나면 같은 커밋에서 갱신한다.
- 날짜가 늦은 폴더가 최신이다.

## 기능 ID 선언

`spec.md` 머리에 이 작업이 다루는 ID를 적는다.

```
새로: SHARE-01~03, P-SHARE-01
바꿈: SET-01 (이전: 2026-10-30-settings)
결번: LIB-02
```

- **바꿈**으로 적은 ID는 바뀐 완료 기준을 전부 다시 쓴다. 그래야 한 ID의 현재 내용이 늘 한 폴더에 온전히 있다.
- 결번한 ID는 다시 쓰지 않는다. 테스트 이름에 ID가 들어가기 때문이다.
- "지금 이 ID가 어느 폴더에 있나"는 CI가 선언으로 만드는 색인이 답한다.

## 스택과 승인

```
(main) ← work/<폴더>/intent ← spec ← plan      사람이 읽고 아래부터 머지
       ‖ plan이 main에 들어간 뒤
(main) ← work/<폴더>/tests ← <구현 층들>         AI가 쌓고, 사람은 위험 라벨 층만
```

- 작은 작업은 세 파일을 한 층(`work/<폴더>/intent`)에 둘 수 있다.
- 공통 지침(`docs/common/`)은 고쳐 쓴다. 고쳤으면 `spec.md`의 "바뀐 공통 문서"에 한 줄 남긴다.

## 기능 ID 읽는 법 (옛 product/features/README.md)

- **ID**: `영역-번호`. AUTH(계정), LIB(서재·책), SES(독서 세션), CAP(촬영), REV(되짚어 보기), ACT(액션), MY(내 문장·내 액션), RVW(복습), SET(설정).
- **사용자 스토리**: "사용자는 \~할 수 있다" 한 문장. 화면 ID(S01\~S19)는 [`../screens.md`](../common/screens.md)와 같다.
- **완료 기준**: 그대로 테스트 케이스가 될 수 있게, 확인 가능한 동작으로 쓴다. 숫자는 정책 ID(`P-`)로 가리킨다.
- **결번**: 지운 ID는 표에 "(결번)"으로 남기고 다시 쓰지 않는다. 테스트 이름에 ID가 들어가기 때문이다.
- **범위**: MVP만 다룬다. 다음 버전 후보는 [`../concept.md`](../product/concept.md)의 "MVP에서 하지 않을 것"을 따른다.
- **화면 용어**: 앱 화면에서는 액션을 **해보기**라고 부른다(탭 "해보기", 제안 카드 "오늘 해볼 것", 목록 "해볼 것 / 해본 것", 모두 붙여 씀). 이 문서와 코드에서는 그대로 액션(ACT, `ACTION_ITEMS`)으로 쓴다.


책먹자 MVP의 기능을 사용자 스토리와 완료 기준으로, 예외와 숫자는 정책으로 정리한 문서입니다. 개발 단계에서 API 명세와 테스트 케이스는 이 문서의 완료 기준에서 바로 만듭니다. 정책의 숫자는 모두 초안이며, 정할 것은 [`open-questions.md`](../open-questions.md)에서 관리합니다.

## 기능 문서

| 파일 | ID | 내용 |
| --- | --- | --- |
| [`auth.md`](2026-10-30-auth/spec.md) | AUTH | 인증과 계정 연결 |
| [`library.md`](2026-10-30-library/spec.md) | LIB | 서재와 책 |
| [`session-capture.md`](2026-10-30-session-capture/spec.md) | SES, CAP | 독서 세션과 촬영 |
| [`review.md`](2026-10-30-review/spec.md) | REV | 되짚어 보기 |
| [`action.md`](2026-10-30-action/spec.md) | ACT, MY-06, MY-07, MY-08, MY-09 | 해보기 (액션) |
| [`highlights.md`](2026-10-30-highlights/spec.md) | MY-01, MY-02, MY-03, MY-04, MY-05 | 내 문장 |
| [`reminder.md`](2026-10-30-reminder/spec.md) | RVW | 복습 알림 |
| [`settings.md`](2026-10-30-settings/spec.md) | SET | 설정과 데이터 |
