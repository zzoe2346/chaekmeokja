# 화면 시안 지도

화면마다 **시안(모양)**, **기능 명세(동작)**, **API(데이터)** 를 짝지은 표다. 시안은 한 상태만 그린 것이라, 빈 상태·로딩·에러·다른 분기는 기능 명세를 따른다.

- 이미지: `screens/*.png` (390×844pt를 2배로 찍음)
- 원본: `screens/*.html` (정확한 간격·크기·색 값을 읽을 때). 브라우저로 열면 그대로 보인다.
- 화면 ID와 이름은 [`../product/screens.md`](../product/screens.md)와 같다.

| 화면 | 상태 | 시안 | 동작 기준 | API |
| --- | --- | --- | --- | --- |
| S01 로그인 | 첫 가입: 나이 확인과 약관 | `S01-agreement` | `product/features/auth.md` AUTH-04 | `dev/api/settings.md` `POST /me/agreements` |
| S03 서재 | 이어서 하기, 다 읽은 책이 있는 기본 상태 | `S03-library` | `product/features/library.md` LIB-01 | `dev/api/library.md` `GET /library` |
| S03 서재 | 독서 시작: 책 고르기 시트 | `S03-book-picker` | `product/features/session-capture.md` SES-01 | `GET /books`, `POST /sessions` |
| S05 독서 중 | 타이머, 촬영 버튼 | `S05-reading` | SES-01~03 | `dev/api/session-capture.md` |
| S06 촬영 | 찍은 직후 썸네일 | `S06-capture` | CAP-01~04 | `dev/api/session-capture.md` 사진 등록 |
| S08 되짚어 보기 | 표시한 문장 + 추천, 소화 중 | `S08-review` | `product/features/review.md` REV-01~06, REV-12 | `dev/api/review.md` |
| S08 되짚어 보기 | 표시 없는 사진(핵심 문장이 주인공) | `S08-review-no-mark` | REV-06 | 〃 |
| S08 되짚어 보기 | 이 페이지의 다른 문장 펼침(S09) | `S08-review-more` | REV-14 | 〃 문장 목록 |
| S08 되짚어 보기 | 3문장 이상 묶음 나누기 | `S08-review-split` | REV-04, REV-05 | 〃 |
| S08 되짚어 보기 | 글자를 거의 못 읽은 사진 | `S08-review-low-ocr` | REV-08 | 〃 |
| S08 되짚어 보기 | 아직 안 올라간 사진, 마치기 잠김 | `S08-review-uploading` | REV-15, CAP-05 | 〃 |
| S08 직접 입력 시트 | 원본 보며 입력 | `S08-manual-input` | REV-10 | 〃 |
| S10 해보기 제안 | 3개 중 2개 고름 | `S10-action-suggestions` | `product/features/action.md` ACT-01~03 | `dev/api/action.md` |
| S13 문장 상세 | 연관 있는 문장, 해보기 | `S13-highlight-detail` | `product/features/highlights.md` MY-03~05 | `dev/api/highlights.md` |
| S13 AI로 고치기 시트 | 미리 보기와 적용 | `S13-ai-fix` | MY-05, P-MY-02 | `POST /highlights/{id}/ai-correction` |
| S14 해보기 | 해볼 것, 해본 것, 밀어서 삭제 | `S14-actions` | MY-06, MY-09 | `dev/api/action.md` |
| S16 복습 카드 | 연관 있는 문장 1개, 확인 | `S16-review-card` | `product/features/reminder.md` RVW-03 | `dev/api/reminder.md` |
| S18 해보기 상세 | 해볼 것 상태 | `S18-action-detail` | MY-07, MY-08 | `dev/api/action.md` |
| S19 업데이트 필요 | 최소 버전보다 낮을 때 | `S19-update-required` | (screens.md S19) | `GET /app-config` |

## 시안이 없는 화면

기능 명세와 [`design-system.md`](design-system.md)의 컴포넌트로 만든다. 필요하면 만들기 전에 시안을 먼저 그린다.

| 화면 | 참고 |
| --- | --- |
| S01 로그인 버튼 화면 | 소셜 로그인 버튼은 각 공급자 가이드를 따른다(AUTH-01) |
| S04 책 추가 | 제목·저자 입력(LIB-03) |
| S11 독서 완료 요약 | ACT-05, 첫 문장 세션의 알림 묻기 ACT-06 |
| S12 내 문장 | 책별 목록, 검색(MY-01, MY-02). 카드는 SentenceCard |
| S15 책 상세 | LIB-04~06 |
| S17 설정 | SET-01~06 |
| 빈 상태·로딩·에러 | 각 기능 명세의 완료 기준 문구 |
