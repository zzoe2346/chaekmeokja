# 작업 폴더

동작을 바꾸는 일은 여기서 시작한다. `/design <하려는 일>`로 사람과 같이 정해 intent와 spec을 남기고, 플랜 모드에서 이 폴더를 읽어 plan을 더한다.

## 폴더

- 일 하나에 폴더 하나, PR 스택 하나. 이름은 `<YYYY-MM-DD>-<도메인>-<짧은 이름>`(예: `2026-12-10-reminder-30min-notice`). 날짜는 시작한 날, 도메인은 서버 모듈 이름이나 `docs`, `tooling`, `ios`, `worker`.
- 파일은 셋.

| 파일 | 답하는 질문 |
| --- | --- |
| `intent.md` | 왜 하나, 무엇이 달라지면 되나 |
| `spec.md` | 정확히 어떻게 동작해야 하나(요구사항과 API 설계) |
| `plan.md` | 무엇을 어떤 단위로 나눠 만드나 |

- 같은 기능을 다시 바꾸면 새 폴더를 만든다. 머지된 폴더는 기록으로 두고, 새 spec 맨 위에 "이전:"으로 이어받는 폴더를 적는다.
- plan은 구현하는 동안 같은 브랜치에서 고친다.
- 폴더 없이 하는 것: 문서 오타, 주석, CI·도구 손질, 의존성 패치 버전.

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
