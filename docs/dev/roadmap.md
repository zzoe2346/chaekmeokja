# 개발 순서

다음에 할 일을 고를 때 본다. 고른 일은 `/design`으로 시작한다(`docs/work/README.md`). 머지한 PR 번호를 그 줄의 상태 칸에 적는다(스택은 `/build`가 맨 위 층에 미리 적는다).

기반 공사(서버 뼈대, 공통 모듈, `/app-config`, 모듈 경계 검사, CI)는 끝났다(#10). 모두 로컬에서 Docker를 켜고 한다. 테스트에 Docker가 필요하다.

## 서버 기능

위에서부터 한다. 기획은 `docs/work/2026-10-30-<기능>/`(옛 형식, `/design`으로 옮기는 중).

| 순서 | 기능 | 범위 메모 | 시작 전에 | 상태 |
| --- | --- | --- | --- | --- |
| 1 | `auth` | 애플 로그인과 첫 가입(AUTH-01), 토큰 갱신·로그아웃·탈취 감지(AUTH-02), `GET /me`. 공급자 검증은 `ProviderTokenVerifier`로 감싸고 애플만 있다. 컨트롤러가 아닌 핸들러도 기본 닫힘 | | 완료 #18 #19 #28 #29 |
|  |  | 나이 확인·약관 기록(AUTH-04, `POST /me/agreements`). settings와 함께 `2026-11-04-user-settings`에서 했다 | | 완료 #52 |
|  |  | 가입 동의 화면 AI 처리 동의(AUTH-04 바뀜, AUTH-05, SEO-84). 서버 버전 기록과 앱 네 체크를 `2026-11-13-user-ai-consent`에서 했다 | | 완료 #354~#357 (고칠 머지된 테스트 #353) |
|  |  | 가입 동의를 약관·처리방침 두 체크로 줄이기(AUTH-04 바뀜, AUTH-05 결번, SEO-97). 나이 확인·AI 처리 체크와 칼럼을 `2026-11-16-user-agreement-two-checks`에서 지웠다 | | 완료 #381~#385 (고칠 머지된 테스트 #380) |
|  |  | 다른 공급자(카카오·구글·네이버), 계정 연결(AUTH-03) | 두 번째 공급자를 붙일 때 | |
| 2 | `settings` | `PATCH /me/settings`, `DELETE /me`(애플 토큰 해지 포함), 기기 등록 | | 완료 #49 #50 #51 #53 #54 |
|  |  | 지운 계정의 데이터를 7일 안에 완전 삭제(SET-05, P-DATA-01, SEO-90). `2026-11-14-user-account-purge` | | 완료 #367~#368 |
|  |  | 지운 계정 완전 삭제를 하루 한 번(03:00 KST) 끝까지, `users` 부분 인덱스(P-DATA-01, SEO-93). `2026-11-15-user-account-purge-daily` | | 완료 #373~#374 (고칠 머지된 테스트 #371) |
| 3 | `library` | LIB. 커서 페이지네이션 공통 도구(`?cursor&limit`, 최대 50)를 여기서 만든다. `GET /library`의 다른 기능 값(`openSession`, `pending`, `todayReview`, `recentHighlights`)은 그 기능 때 채운다 | | 완료 #57 #58 #59 #60 #61 #62 |
| 4 | `session-capture` | SES 먼저(세션 시작·끝·자동 종료). CAP(사진 등록·업로드·작업 큐)는 그다음 | CAP 전에 ADR 0011·0012 채택 | SES 완료 #70 #71 #73~#76, CAP 완료 #90~#97 |
| 5 | `review` | 워커 결과(페이지 문장, 표시)는 인수 테스트 지원 코드로 흉내 낸다 | ADR 0013 채택 | 완료 #100~#107 |
| 6 | `action` | 해보기 제안·저장·목록 | ADR 0014 채택 | 완료 #110~#118, 비용 가드·스위치(ACT-08) 완료 #349~#351 (고칠 머지된 테스트 #344) |
| 7 | `highlights` | MY-04 비슷한 문장과 임베딩은 마지막에 | 임베딩 모델은 ADR 0025로 정함 | 완료 #122~#130 (워커 `embed_highlight`는 #196) |
| 8 | `reminder` | 오늘의 복습, 푸시 | | 완료 #133~#138 |

## 워커

서버와 따로 간다. 실험 결과는 `docs/dev/experiments.md`에 적는다.

- [x] 기반(큐 가져가기·결과 저장 뼈대, `embed_highlight`): `2026-11-05-worker-foundation` 완료 #192~#197

- [x] 칠해진 영역을 문장으로 바꾸는 규칙: [`2026-11-12-worker-mark-detection`](../work/2026-11-12-worker-mark-detection/spec.md) (WRK-10) 완료 #291~#292
- [x] 기기 OCR을 기본으로, 워커는 OCR 없이 분석: [`2026-11-11-worker-device-ocr`](../work/2026-11-11-worker-device-ocr/spec.md) (ADR 0032) 완료 #280~#285
- [x] Voyage 키 없이 워커 실행(임베딩 작업은 남김): [`2026-11-13-worker-embed-optional`](../work/2026-11-13-worker-embed-optional/spec.md) (WRK-11) 완료 #346~#347
- [ ] 밑줄의 LLM 보조 판별 실험과 비용·정확도 비교

## iOS

서버 API가 어느 정도 생긴 뒤 화면 16개(`docs/common/screens.md`)를 디자인 시스템과 시안대로 만든다. 기반 결정(최소 iOS 버전, 상태 관리, 프로젝트 구성, API 클라이언트)과 빈 앱 뼈대: 완료 #150~#151 (`docs/work/2026-11-08-ios-foundation/`, ADR 0027~0031). API 클라이언트 생성과 인증(IOS-11~16): 완료 #176~#181 (`docs/work/2026-11-08-ios-api-client/`, CI 플래그 #175). 앱 시작, 로그인, 약관, 서재, 책 추가(IOS-17·18, AUTH-01·02·04, LIB-01·03): 완료 #184~#190 (`docs/work/2026-11-08-ios-start-library/`). 해보기 목록·상세, 책 상세·고치기·지우기(MY-06~09, LIB-01·03~06): 완료 #210~#216 (`docs/work/2026-11-09-ios-actions-books/`). 독서 세션(SES-01~03, CAP-01~06, REV-01~15): 완료 #219~#232, #222는 스택 묶음 (`docs/work/2026-11-09-ios-reading-session/`). 설정, 로그아웃, 계정 삭제(SET-01~06): 완료 #235~#241 (`docs/work/2026-11-09-ios-settings/`). 해보기 제안과 독서 완료 요약(ACT-01~07): 완료 #244~#250 (`docs/work/2026-11-10-ios-action-summary/`, 고칠 머지된 테스트 #243).

## MVP 밖

- 주간 하이라이트 카드로 SNS 게시글 초안을 만드는 스케줄러. SNS 공유는 MVP에서 하지 않기로 했고(`product/concept.md`), 문장이 책 본문이라 게시하려면 저작권과 사용자 동의를 먼저 정해야 한다.
