# Intent: 내 정보·설정·기기·계정 삭제와 가입 동의 기록

## Problem

- 로그인(AUTH-01·02)은 됐지만, 로그인한 사용자가 자기 계정으로 할 일이 서버에 없다.
  - 복습 알림 설정, 기기 등록·해제, 계정 삭제, 첫 가입 동의 기록
- `GET /me`는 있지만 `settings`·`onboarding`·`agreements`를 채우지 않는다.
- 근거: 옛 기획 [`2026-10-30-settings`](https://github.com/zzoe2346/chaekmeokja/blob/88ea99ea0a730da4da247c9806ae6c38a6310d2b/docs/work/2026-10-30-settings/spec.md) SET-01~05, [`2026-10-30-auth`](../2026-10-30-auth/spec.md) AUTH-04, 로드맵 2번과 1번의 AUTH-04 줄
- 옛 기획의 해석(2026-11-02 사람 답)을 기본으로 이어받는다. 위험 표에 걸리거나, 비어 있거나, 지금 코드·문서와 어긋나는 것만 다시 정한다.

## Outcome

- 앱이 설정 화면(S17)과 첫 가입 동의 화면(S01)에 필요한 서버 API를 모두 쓸 수 있다.
- 계정을 지우면 바로 접근이 막히고, 같은 공급자로 다시 들어오면 새 계정이 된다.
- 기기가 등록돼 있어 reminder가 푸시를 보낼 수 있다.

## Done when

| ID | 사용자 스토리 | 완료 기준 |
| --- | --- | --- |
| SET-01 | 사용자는 복습 알림을 켜고 끄고 시간과 시간대를 바꾼다 | `PATCH /me/settings`로 보낸 칸만 바뀌고 `GET /me`에 보인다. 시간은 30분 단위만 받는다 |
| SET-02 | 사용자는 알림 미리보기 숨김을 켜고 끈다 | 같은 API의 `hidePreview` |
| SET-03 | 사용자는 로그인한 계정과 공급자를 본다 | `GET /me`의 `providers`, 가린 이메일(`emailMasked`), 이메일이 없으면 `null` |
| SET-04 | 사용자는 로그아웃할 때 이 기기의 푸시를 끈다 | `DELETE /me/devices/{deviceId}`. 내 기기만 해제된다 |
| RVW-01 (등록만) | 앱은 이 기기의 푸시 토큰을 등록·갱신한다 | `PUT /me/devices/{deviceId}`. 푸시 발송은 reminder |
| SET-05 | 사용자는 계정을 지운다 | `DELETE /me`. 두 번 확인 값과 선택 사유를 받는다. 바로 모든 토큰이 막히고, 공급자 연결과 이메일이 지워지고, 애플 토큰이 해지된다. 사유는 익명으로 남는다 |
| ACT-06 (칸만) | 앱은 알림을 물어봤음을 남긴다 | `PATCH /me/settings`의 `notificationAsked`, `GET /me`의 `onboarding` |
| AUTH-04 | 처음 가입한 사용자는 나이 확인과 약관 고지를 거친다 | `POST /me/agreements`로 확인 시각과 두 버전을 이력으로 남기고, `GET /me`의 `agreements`가 가장 최근 기록을 보여 준다 |

## Out of scope

- SET-06(약관·문의 링크): 서버 API가 없다. 앱 몫
- 계정 삭제 뒤 "7일 안에 완전 삭제"의 실제 삭제: 지울 테이블(사진·문장·해보기)을 만드는 모듈이 붙인다. 이번에는 넘기는 약속만 정한다
- 푸시 발송, 알림 문구(RVW-01·02): reminder
- `notificationAsked`를 언제 보내는지(해보기 흐름): action
- 다른 공급자와 계정 연결(AUTH-03), 공급자가 여럿일 때 생기는 장면
- 로그아웃(`POST /auth/logout`): 이미 구현됨(AUTH-02)
- 앱 화면: 30분 선택기, 권한 안내, 업로드 중 로그아웃 막기, 삭제 확인 흐름
