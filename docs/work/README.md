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

## 기능 ID 읽는 법

- **ID**: `영역-번호`. AUTH(계정), LIB(서재·책), SES(독서 세션), CAP(촬영), REV(되짚어 보기), ACT(해보기), MY(내 문장·내 해보기), RVW(복습), SET(설정). 정책은 `P-` 접두어(`P-SES-02`).
- **사용자 스토리**: "사용자는 \~할 수 있다" 한 문장. 화면 ID(S01\~S19)는 [`common/screens.md`](../common/screens.md)와 같다.
- **완료 기준**: 그대로 테스트 케이스가 될 수 있게, 확인 가능한 동작으로 쓴다. 숫자는 정책 ID로 가리킨다.
- **결번**: 지운 ID는 다시 쓰지 않는다. 테스트 이름에 ID가 들어가기 때문이다.
- **범위**: MVP만 다룬다. 다음 버전 후보는 [`product/concept.md`](../product/concept.md)의 "MVP에서 하지 않을 것"을 따른다.

## 옛 형식 폴더 (2026-10-30)

MVP 기획을 옮겨 둔 폴더다. intent는 링크뿐이고 요구사항과 설계가 spec 하나에 들어 있다. 기능마다 `/design`으로 다시 검토해 새 폴더로 옮기고, 새 폴더가 머지되는 PR에서 옛 폴더를 지운다. 옮기기 전까지는 이 spec이 그 기능의 기준이다.

| 폴더 | ID | 내용 | 도메인 |
| --- | --- | --- | --- |
| [`2026-10-30-auth`](2026-10-30-auth/spec.md) | AUTH | 인증과 계정 연결. AUTH-01·02 구현됨 | `auth` |
| [`2026-10-30-settings`](2026-10-30-settings/spec.md) | SET | 설정과 데이터 | `user` |
| [`2026-10-30-library`](2026-10-30-library/spec.md) | LIB | 서재와 책 | `book` |
| [`2026-10-30-session-capture`](2026-10-30-session-capture/spec.md) | SES, CAP | 독서 세션과 촬영 | `session`, `photo` |
| [`2026-10-30-review`](2026-10-30-review/spec.md) | REV | 되짚어 보기 | `review` |
| [`2026-10-30-action`](2026-10-30-action/spec.md) | ACT, MY-06~09 | 해보기 | `action` |
| [`2026-10-30-highlights`](2026-10-30-highlights/spec.md) | MY-01~05 | 내 문장 | `highlight` |
| [`2026-10-30-reminder`](2026-10-30-reminder/spec.md) | RVW | 복습 알림 | `reminder` |
