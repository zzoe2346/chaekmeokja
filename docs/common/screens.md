# 화면

화면 ID는 S01~S19이지만, 그중 S02(온보딩)는 MVP에서 빠지고 S07(소화 중)·S09(직접 선택)는 S08(되짚어 보기) 안으로 합쳐져 **실제로 만드는 화면은 16개**입니다. 따로 들어가는 화면만 ID를 주고, 시트·펼침 영역은 부모 화면의 "주요 요소"에 적습니다. 독서 세션 흐름(S05~S11)이 핵심이고, 나머지는 쌓인 문장과 해보기를 다시 보는 화면입니다.

- **모양은 시안, 동작은 기능 명세**(그 기능의 작업 폴더). 둘이 다르면 기능 명세를 따르고 시안을 고친다.
- 시안에 없는 상태는 "공통" 보드와 기능 명세의 완료 기준, [`../design/design-system.md`](../design/design-system.md)의 컴포넌트로 만든다.

## 탭과 흐름

앱은 서재(S03)·문장(S12)·해보기(S14) 3개 탭과, 탭 없이 띄우는 독서 세션 한 바퀴로 구성됩니다. 설정(S17)은 서재 우측 상단에서 들어갑니다. 독서 세션 화면(S05\~S11)은 탭을 숨긴 전체 화면으로 띄워 독서에 집중하게 합니다. 세션은 서재에서 시작해 독서 중 ↔ 촬영을 오가다 되짚어 보기, 해보기 제안, 완료 요약을 거쳐 서재로 돌아오고, 복습 카드는 푸시 알림으로만 들어옵니다.

- 로그인은 소셜 로그인만. 이메일 직접 가입은 받지 않는다. 지금은 애플만 만든다(`work/2026-10-30-auth/spec.md` "단계"). 카카오·구글·네이버와 계정 연결은 SEO-16.
- 온보딩(S02)은 별도 화면 없이 앱 자체를 직관적으로. 필요하면 첫 독서 시작 때 짧은 팁 한 번.
- 직접 선택(S09)은 되짚어 보기 안의 펼침 영역. 텍스트가 길어 불편하면 별도 화면으로 바꾼다.
- 소화 중(S07)은 되짚어 보기 상단 진행 표시. 남은 사진은 처리가 끝나는 대로 채워진다.
- 움직이는 화면 흐름: [화면 흐름 애니메이션](https://claude.ai/artifact/GuCTGkVmXpNDTkU5e1ZnFG)(claude.ai, 비공개). iOS 개발을 시작할 때 화면 이동 그림(Mermaid)을 새로 그린다.

## 화면 목록

| ID | 화면 | 구분 | 주요 요소 | API |
| --- | --- | --- | --- | --- |
| S01 | 로그인 | 시작 | 서비스 소개 한 줄, 로그인 버튼. 계정 연결 안내(AUTH-03), 첫 가입 때 나이 확인·약관 고지(AUTH-04) | `POST /auth/{provider}/login`, `POST /auth/link`, `POST /me/agreements` |
| S02 | 온보딩 | 시작 | MVP 제외. 알림 권한은 처음 문장을 남긴 세션의 완료 요약에서 요청(ACT-06) | — |
| S03 | 홈 (내 서재) | 메인 | 위에서부터 "이어서 하기"(끝내지 않은 되짚어 보기·고르지 않은 해보기, 있을 때만, 최근 2개 + 더 보기), 읽는 중인 책, 오늘의 복습 문장, 최근 문장, 접힌 "다 읽은 책 N권". 독서 시작 버튼(누르면 책 고르기 시트, SES-01) | `GET /library`(읽는 책은 최대 20권, `readingBookTotal`이 넘으면 `GET /books?status=reading`으로 모두), 책 고르기 시트 `GET /books`, `POST /sessions` |
| S04 | 책 추가 | 메인 | 제목·저자 입력 | `POST /books` |
| S05 | 독서 중 | 독서 세션 | 타이머, 찍은 사진 수, 촬영 버튼, 독서 끝 버튼. 독서 끝 말고는 나가는 방법이 없고, 세션이 열려 있으면 앱을 열 때 바로 이 화면으로 온다 | `GET /sessions/{id}`, `POST /sessions/{id}/end` |
| S06 | 촬영 | 독서 세션 | 카메라, 찍으면 썸네일이 잠깐(P-CAP-01) 떠 있다가 자동으로 S05로 복귀(그동안 다시 찍기 가능). 기기에서 흐림을 검사해 기준보다 흐릴 때만 "다시 찍을까요?" 안내(P-CAP-02). 기준 [`photo-capture`](../work/2026-11-05-photo-capture/spec.md) | `POST /sessions/{id}/photos`, `POST /photos/{id}/uploaded` |
| S07 | 소화 중 | 독서 세션 | S08 상단 진행 표시. 처리 진행률, 남은 사진은 끝나는 대로 채움 | `GET /sessions/{id}/review`의 `progress` |
| S08 | 되짚어 보기 | 독서 세션 | 찍은 순서대로 사진 한 장씩, 썸네일(탭하면 원본), 표시한 문장(미리 선택)과 추천 문장(선택 안 됨), 선택한 것만 저장. 표시가 없는 사진은 추천 문장을 큰 카드로 위에. OCR 신뢰도가 아주 낮은 사진은 "글자를 잘 읽지 못했어요" 표시와 함께 다시 찍기·직접 입력하기·건너뛰기. 원본 사진 확대, 직접 입력 시트(REV-10), 쪽수 입력(CAP-06), 아직 안 올라간 사진의 "N장 올리는 중"(REV-15). 글자 고치기는 두지 않음 | `GET /sessions/{id}/review`, `PUT …/review/photos/{photoId}`, `POST …/review/complete`, `GET /photos/{id}/image`, 다시 찍기 `POST /sessions/{id}/photos` |
| S09 | 직접 선택 | 독서 세션 | S08 안 펼침 영역. 페이지 전체 텍스트에서 문장 탭으로 선택. 이어서 고른 문장은 자동으로 한 묶음, 사이의 나누기로 분리 | `GET /photos/{id}/sentences` |
| S10 | 해보기 제안 | 독서 세션 | 해보기 제안 최대 3개와 각 출처 문장. 원하는 것을 골라 한 번에 저장, 고르지 않은 것만 다시 제안받기, 넘기기 | `POST /sessions/{id}/action-suggestions`, `…/regenerate`, `…/finish` |
| S11 | 독서 완료 요약 | 독서 세션 | 읽은 시간, 찍은 사진 수, 먹은 문장 수, 저장한 해보기 | `GET /sessions/{id}/summary`, 알림 묻기 `PATCH /me/settings` |
| S12 | 내 문장 | 문장 | 책별 목록, 검색. 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | `GET /highlights` |
| S13 | 문장 상세 | 문장 | 문장, 출처 책·원본 사진(확대), 연관 있는 문장, 이 문장에서 나온 해보기. 문장 아래 "AI로 고치기"와 "직접 고치기" 버튼(MY-05). 쪽수 고치기와 삭제는 오른쪽 위 더 보기 메뉴. 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | `GET /highlights/{id}`, `…/similar`, `PATCH`·`DELETE /highlights/{id}`, `POST …/ai-correction`, `PATCH /photos/{id}`, `GET /photos/{id}/image` |
| S14 | 해보기 | 해보기 | 해볼 것·해본 것 목록과 출처 문장 | `GET /actions`, `PATCH /actions/{id}`, `DELETE /actions/{id}`, `POST …/restore` |
| S15 | 책 상세 | 메인 | 독서 기록, 이 책의 문장과 해보기. 제목·저자 고치기, 다 읽음·다시 읽는 중으로, 삭제(LIB-05, LIB-06) | `GET`·`PATCH`·`DELETE /books/{id}`, `GET /highlights?bookId=`, `GET /actions?bookId=` |
| S16 | 복습 카드 | 알림 | 알림으로 들어온 문장 하나, 연관 있는 문장 1개, 확인 버튼 | `GET /highlights/{id}`, `…/similar` |
| S17 | 설정 | 설정 | 복습 알림 켜기·시간(30분 단위)·미리보기 숨김, 계정·로그아웃, 계정 삭제(사유 선택 입력), 약관·문의 | `GET /me`, `PATCH /me/settings`, `POST /auth/logout`, `DELETE /me`, `DELETE /me/devices/{deviceId}` |
| S18 | 해보기 상세 | 해보기 | 해보기 문구(눌러서 고치기), 저장·완료 날짜, 출처 문장과 책·쪽수, "해봤어요" 또는 "해볼 것으로 되돌리기", 삭제 버튼(MY-07, MY-08) | `GET`·`PATCH`·`DELETE /actions/{id}` |
| S19 | 업데이트 필요 | 시작 | 앱 버전이 최소 지원 버전보다 낮을 때만 이 화면만 보여 준다. 앱 스토어로 가는 버튼 | `GET /app-config` |

되짚어 보기(S08)의 세부 규칙(문장 단위, 나누기, 글자를 못 읽은 사진)은 [`work/2026-11-05-review-look-back/spec.md`](../work/2026-11-05-review-look-back/spec.md)에 있습니다.

## 시안

시안은 [캔버스](https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2)(claude.ai, 비공개) "작업 중" 페이지에 있다. 아래 "보드"는 그 페이지의 보드 파일 이름이고, 정확한 간격·크기·색 값은 보드 HTML에 있다. 읽는 법과 바꾸는 순서는 [`../design/README.md`](../design/README.md).

| 화면 | 상태 | 보드 | 동작 기준 |
| --- | --- | --- | --- |
| S01 로그인 | 첫 가입: 나이 확인과 약관 | `v2-Agreement` | `work/2026-10-30-auth/spec.md` AUTH-04 |
| S01 로그인 | Apple 로그인 버튼 하나 | `v2-Login` | `work/2026-10-30-auth/spec.md` AUTH-01 |
| S01 로그인 | (보류) 같은 이메일로 다른 공급자 로그인: 계정 연결 묻기. 두 번째 공급자 때 쓴다 | `v2-AccountLink` | AUTH-03, SEO-16 |
| S03 서재 | 이어서 하기, 다 읽은 책이 있는 기본 상태 | `v2-Main` | `work/2026-11-04-book-library/spec.md` LIB-01 |
| S03 서재 | 독서 시작: 책 고르기 시트 | `v2-BookPicker` | `work/2026-11-05-session-reading/spec.md` SES-01 |
| S03 서재 | 읽는 책이 없을 때 | `v2-LibraryEmpty` | LIB-01 |
| S04 책 추가 | 제목과 저자 시트 | `v2-BookAdd` | `work/2026-11-04-book-library/spec.md` LIB-03 |
| S04 책 추가 | 이미 있는 책(`409 BOOK_DUPLICATE`) | `v2-BookAddDuplicate` | LIB-03 |
| S05 독서 중 | 타이머, 촬영 버튼 | `v2-Reading` | `work/2026-11-05-session-reading/spec.md` SES-01~04 |
| S06 촬영 | 찍은 직후 썸네일 | `v2-Capture` | CAP-01~04 |
| S06 촬영 | 흐린 사진 경고 | `v2-CaptureBlur` | `work/2026-11-05-photo-capture/spec.md` P-CAP-02 |
| S06 촬영 | 카메라 권한 꺼짐 | `v2-CameraDenied` | CAP-01 |
| S06 촬영 | 사진 한도(`409 PHOTO_LIMIT_REACHED`) | `v2-PhotoLimit` | `work/2026-11-05-photo-capture/spec.md` P-CAP-04 |
| S08 되짚어 보기 | 표시한 문장 + 추천, 소화 중 | `v2-Review` | `work/2026-11-05-review-look-back/spec.md` REV-01~06, REV-12 |
| S08 되짚어 보기 | 표시 없는 사진(핵심 문장이 주인공) | `v2-ReviewNoMark` | REV-06 |
| S08 되짚어 보기 | 이 페이지의 다른 문장 펼침(S09) | `v2-ReviewMore` | REV-14 |
| S08 되짚어 보기 | 3문장 이상 묶음 나누기 | `v2-ReviewSplit` | REV-04, REV-05 |
| S08 되짚어 보기 | 글자를 거의 못 읽은 사진 | `v2-ReviewLowOCR` | REV-08 |
| S08 되짚어 보기 | 아직 안 올라간 사진, 마치기 잠김 | `v2-ReviewUpload` | REV-15, CAP-05 |
| S08 직접 입력 시트 | 원본 보며 입력 | `v2-ManualInput` | REV-10 |
| S10 해보기 제안 | 3개 중 2개 고름 | `v2-Action` | `work/2026-11-05-action-suggest/spec.md` ACT-01~03 |
| S10 해보기 제안 | 만들지 못함(`503 ACTION_UNAVAILABLE`) | `v2-ActionUnavailable` | ACT-04 |
| S10 해보기 제안 | 다시 제안을 다 씀 | `v2-ActionRegenUsed` | ACT-02, P-ACT-02 |
| S11 독서 완료 요약 | 읽은 시간, 사진, 문장, 해보기 | `v2-Summary` | `work/2026-11-05-action-suggest/spec.md` ACT-05 |
| S11 독서 완료 요약 | 첫 문장 세션의 알림 시간 묻기 시트 | `v2-SummaryNotify` | ACT-06 |
| S12 내 문장 | 최근 순 목록, 검색 | `v2-MySentences` | `work/2026-11-05-highlight-my-sentences/spec.md` MY-01, MY-02 |
| S12 내 문장 | 책 고르기 시트(채택, `GET /highlights?bookId=`) | `v2-MySentencesA` | MY-01 |
| S12 내 문장 | 남긴 문장이 없을 때 | `v2-MySentencesEmpty` | MY-01 |
| S13 문장 상세 | 연관 있는 문장, 해보기 | `v2-HighlightDetail` | `work/2026-11-05-highlight-my-sentences/spec.md` MY-03~05 |
| S13 AI로 고치기 시트 | 미리 보기와 적용 | `v2-AIFix` | MY-05, P-MY-02 |
| S13 문장 상세 | 더 보기 메뉴(쪽수 고치기, 지우기) | `v2-HighlightMenu` | MY-05, CAP-06 |
| S13 문장 상세 | 문장 지우기 확인 | `v2-HighlightDelete` | MY-05 |
| S13 직접 고치기 시트 | 글 고치기 | `v2-HighlightEdit` | MY-05 |
| S14 해보기 | 해볼 것, 해본 것, 밀어서 삭제 | `v2-MyActions` | `work/2026-11-05-action-suggest/spec.md` MY-06, MY-09 |
| S14 해보기 | 지운 뒤 실행 취소 | `v2-MyActionsUndo` | MY-09 |
| S14 해보기 | 해보기가 없을 때 | `v2-MyActionsEmpty` | MY-06 |
| S15 책 상세 | 독서 기록, 이 책의 문장과 해보기 | `v2-BookDetail` | `work/2026-11-04-book-library/spec.md` LIB-04 |
| S15 책 상세 | 더 보기 메뉴(고치기, 다 읽음, 지우기) | `v2-BookMenu` | LIB-05, LIB-06 |
| S15 책 상세 | 책 지우기 확인 | `v2-BookDelete` | LIB-05, P-DATA-02 |
| S16 복습 카드 | 연관 있는 문장 1개, 확인 | `v2-ReviewCard` | `work/2026-11-06-reminder-daily-review/spec.md` RVW-03 |
| S17 설정 | 복습 알림, 계정, 도움말, 계정 삭제 | `v2-Settings` | `work/2026-11-04-user-settings/spec.md` SET-01~04, SET-06 |
| S17 설정 | 기기 알림 꺼짐, 올리는 중이라 로그아웃 막힘 | `v2-SettingsBlocked` | SET-01, SET-04 |
| S17 설정 | 알림 시간 고르기(30분 단위) | `v2-TimePicker` | SET-01 |
| S17 계정 삭제 | 1단계 사유 고르기 | `v2-DeleteReason` | SET-05 |
| S17 계정 삭제 | 2단계 마지막 확인 | `v2-DeleteConfirm` | SET-05 |
| S18 해보기 상세 | 해볼 것 상태 | `v2-ActionDetail` | `work/2026-11-05-action-suggest/spec.md` MY-07, MY-08 |
| S18 해보기 상세 | 출처 문장을 지웠을 때 | `v2-ActionDetailDeleted` | MY-05 |
| S19 업데이트 필요 | 최소 버전보다 낮을 때 | `v2-UpdateRequired` | 위 표 S19 |
| 공통 | 인터넷 연결 없음(서재 예) | `v2-Offline` | 각 기능 명세 |
| 공통 | 불러오지 못함(내 문장 예) | `v2-LoadError` | 각 기능 명세 |
| 공통 | 불러오는 중(서재 예) | `v2-Loading` | 각 기능 명세 |

`v2-MySentencesB`~`D`는 S12에서 보류한 대안이다. 따르지 않는다.

### 시안이 없는 것

- 앱 아이콘(`design/design-system.md` "아직 정하지 않은 것")
- 다른 화면의 빈 상태, 로딩, 에러는 위 "공통" 보드의 모양을 따르고, 문구는 각 기능 명세의 완료 기준을 쓴다.
