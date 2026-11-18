# 화면

화면 ID는 S01~S19이지만, 그중 S07(소화 중)·S09(직접 선택)는 S08(되짚어 보기) 안으로 합쳐져 **실제로 만드는 화면은 17개**입니다. 따로 들어가는 화면만 ID를 주고, 시트·펼침 영역은 부모 화면의 "주요 요소"에 적습니다. 독서 세션 흐름(S05~S11)이 핵심이고, 나머지는 쌓인 문장과 해보기를 다시 보는 화면입니다.

- **모양은 시안, 동작은 기능 명세**(그 기능의 작업 폴더). 둘이 다르면 기능 명세를 따르고 시안을 고친다.
- 시안에 없는 상태는 "공통" 보드와 기능 명세의 완료 기준, [`../design/design-system.md`](../design/design-system.md)의 컴포넌트로 만든다.

## 탭과 흐름

앱은 서재(S03)·문장(S12)·해보기(S14) 3개 탭과, 탭 없이 띄우는 독서 세션 한 바퀴로 구성됩니다. 설정(S17)은 서재 우측 상단에서 들어갑니다. 독서 세션 화면(S05\~S11)은 탭을 숨긴 전체 화면으로 띄워 독서에 집중하게 합니다. 세션은 서재에서 시작해 독서 중 ↔ 촬영을 오가다 되짚어 보기, 해보기 제안, 완료 요약을 거쳐 서재로 돌아오고, 복습 카드는 푸시 알림으로만 들어옵니다.

- 로그인은 소셜 로그인만. 이메일 직접 가입은 받지 않는다. 지금은 애플만 만든다(`work/2026-10-30-auth/spec.md` "단계"). 카카오·구글·네이버와 계정 연결은 SEO-16.
- 처음 서재에서 사용자 가이드 시트(S02)를 한 번 띄우고, 서재 ? 버튼으로 다시 본다. 첫 독서 팁(SES-02)은 그대로.
- 직접 선택(S09)은 되짚어 보기 안의 펼침 영역. 텍스트가 길어 불편하면 별도 화면으로 바꾼다.
- 소화 중(S07)은 되짚어 보기 상단 진행 표시. 남은 사진은 처리가 끝나는 대로 채워진다.
- 움직이는 화면 흐름: [화면 흐름 애니메이션](https://claude.ai/artifact/GuCTGkVmXpNDTkU5e1ZnFG)(claude.ai, 비공개). 화면 이동 그림은 아래 "화면 이동".

## 화면 이동

- 화살표 글자는 그 화면에서 하는 동작이다. 점선은 근거가 약한 이동이고, 그림 아래 "확실하지 않은 이동"에 적는다.
- 근거는 위 화면 표와 각 기능의 최근 작업 폴더 spec(완료 기준, 화면 동작 표)이다.

### 탭 구조

```mermaid
flowchart TD
    Open([앱 열기]) -->|최소 버전보다 낮음| S19[S19 업데이트 필요]
    Open -->|로그인 안 됨| S01[S01 로그인]
    Open -->|로그인됨| S03
    Open -->|열린 세션 있음| SES
    S01 -->|로그인, 첫 가입은 약관 확인| S03

    subgraph Tabs[탭 막대]
        S03[S03 서재]
        S12[S12 내 문장]
        S14[S14 해보기]
    end

    S03 -->|설정| S17[S17 설정]
    S03 -->|책 추가| S04[S04 책 추가]
    S03 -->|다 읽은 책| S15[S15 책 상세]
    S03 -.->|읽는 중인 책| S15
    S04 -.->|이미 있는 책| S15
    S03 -->|독서 시작, 이어서 하기| SES[[독서 세션 S05~S11]]
    S03 -->|첫 책 카드에서 추가하고 독서 시작| SES
    S04 -->|추가하고 바로 시작| SES
    S15 -->|독서 시작| SES
    SES -->|완료 요약 확인, 닫기| S03

    Push([푸시 알림]) --> S16[S16 복습 카드]
    S16 -->|확인| S03
    S16 -->|연관 있는 문장| S13[S13 문장 상세]
    S12 -->|문장 누르기| S13
    S03 -->|최근 문장| S13
    S03 -->|오늘의 문장| S16
    S14 -->|해보기 누르기| S18[S18 해보기 상세]
    S18 -->|출처 문장| S13
    S13 -.->|이 문장의 해보기| S18
    S15 -.->|이 책의 문장| S13
    S15 -.->|이 책의 해보기| S18
    S17 -.->|로그아웃, 계정 지우기| S01
```

- 앱 열기: S19는 `GET /app-config`의 최소 버전, 열린 세션은 `GET /library`의 `openSession`(book-library), 인증 갱신에 실패하면 S01(AUTH-02). 처음 가입했거나 약관·처리방침이 바뀐 사용자(`GET /me`의 `agreements`가 `null`이거나 두 버전 중 하나라도 `/app-config`와 다름)는 동의 화면(`v2-Agreement`)을 거친다(AUTH-04).
- S01 → S03: 첫 가입은 같은 S01에서 이용약관·개인정보 처리방침 동의(AUTH-04, `v2-Agreement`)를 거친다. 계정 연결을 거절하면 S01에 남는다(AUTH-03).
- S04 → 독서 세션: 책이 하나도 없을 때 독서 시작을 누르면 S04로 가고, 추가하면 곧바로 시작한다(SES-01).
- 서재 → S15는 "다 읽은 책 N"을 펼쳐 누를 때(LIB-01). S14 → S18, S18 → S13은 MY-07. S16의 두 이동은 RVW-03, 서재 → S16은 RVW-04.

### 독서 흐름

```mermaid
flowchart LR
    S03[S03 서재] -->|독서 시작| S05[S05 독서 중]
    S15[S15 책 상세]
    S15 -->|독서 시작| S05
    S05 -->|촬영| S06[S06 촬영]
    S06 -->|완료| S05
    S05 -->|독서 끝, 사진 있음| S08[S08 되짚어 보기]
    S05 -->|독서 끝, 사진 없음| S11[S11 독서 완료 요약]
    S08 -->|마치기, 남긴 문장 있음| S10[S10 해보기 제안]
    S08 -->|마치기, 남긴 문장 없음| S11
    S08 -->|닫기| S03
    S03 -->|이어서 하기: 되짚어 보기| S08
    S03 -->|이어서 하기: 해보기 고르기| S10
    S10 -->|저장, 건너뛰기| S11
    S10 -->|제안을 만들지 못함| S11
    S11 -->|확인| S03
    S08 -->|다시 찍기| S06
    S10 -->|나가기| S03
```

- S05에서는 독서 끝 말고 나가는 방법이 없다(session-reading). 6시간이 지나 자동으로 닫힌 세션은 앱을 열 때 서재로 온다(SES-04).
- S06 → S05: 찍은 사진의 확인 카드에서 "완료"를 누르면 돌아온다. "다시 찍기"와 "다음 쪽"(이어 찍기), 원본 보기, 흐림 경고(P-CAP-02)는 S06 안에서 끝난다. 동작 기준 [`ios-capture-confirm`](../work/2026-11-12-ios-capture-confirm/spec.md).
- S05 → S11(사진 없음): 옛 SES-03은 "요약 후 서재"였지만 action-suggest가 "사진 없이 끝내도 S11"로 정했다. 이쪽을 따른다.
- S08 → S10·S11: `POST …/review/complete`의 `next`가 `action`이면 S10, `summary`면 S11(review-look-back).
- S08 닫기와 S10 이어서 하기: REV-13, ACT-07. S07(소화 중)과 S09(직접 선택)는 S08 안에 있어 따로 그리지 않는다.
- S10 → S11: 저장과 건너뛰기는 ACT-02, 만들지 못함은 ACT-04. S11 확인은 ACT-05.

### 확실하지 않은 이동

- S03 → S15(읽는 중인 책): LIB-01은 다 읽은 책만 S15로 간다고 적었다. 읽는 중인 책을 눌렀을 때는 적혀 있지 않다.
- S04 → S15(이미 있는 책): LIB-03은 "그 책으로 간다"고만 적었다. 책 상세인지, 책 고르기 시트에서 그 책을 고르는 것인지 정하지 않았다.
- S13 → S18, S15 → S13, S15 → S18: 화면 표에 "이 문장에서 나온 해보기", "이 책의 문장과 해보기"가 보인다는 것만 있고, 누를 때의 이동은 없다.
- S17 → S01: 로그아웃(SET-04)과 계정 지우기(SET-05) 뒤 어느 화면으로 가는지 적혀 있지 않다.

## 화면 목록

| ID | 화면 | 구분 | 주요 요소 | API |
| --- | --- | --- | --- | --- |
| S01 | 로그인 | 시작 | 서비스 소개 한 줄, 로그인 버튼. 계정 연결 안내(AUTH-03), 첫 가입 때 약관 동의(AUTH-04) | `POST /auth/{provider}/login`, `POST /auth/link`, `POST /me/agreements` |
| S02 | 사용자 가이드 | 시작 | S03 ? 버튼으로 여는 시트, 이 기기에서 서재가 처음 보이면 한 번 저절로. 카드 네 장(표시하며 읽기, 그 쪽 찍기, 남길 문장 고르기, 해보기와 오늘의 문장)을 옆으로 넘긴다(IOS-30, IOS-31). 알림 권한은 처음 문장을 남긴 세션의 완료 요약에서 요청(ACT-06) | — |
| S03 | 홈 (내 서재) | 메인 | 위에서부터 "이어서 하기"(끝내지 않은 되짚어 보기·고르지 않은 해보기, 있을 때만, 최근 2개 + 더 보기), "오늘의 문장"(있을 때만, 누르면 S16), "읽고 있는 책"(제목으로 만든 색 표지를 가로로 넘김, 큰 글자에서는 세로 줄), "최근 문장"(줄마다 "책 제목, N쪽", QA10-09), 접힌 "다 읽은 책 N권". 독서 시작 버튼(누르면 책 고르기 시트, SES-01). 툴바 오른쪽에 ?(가이드, 누르면 S02)와 설정 | `GET /library`(읽는 책은 최대 20권, `readingBookTotal`이 넘으면 `GET /books?status=reading`으로 모두), 책 고르기 시트 `GET /books`, `POST /sessions` |
| S04 | 책 추가 | 메인 | 제목·저자 입력 | `POST /books` |
| S05 | 독서 중 | 독서 세션 | 타이머, 찍은 사진 수, 촬영 버튼, 독서 끝 버튼. 닫기 없음. 독서 끝 말고는 나가는 방법이 없고, 세션이 열려 있으면 앱을 열 때 바로 이 화면으로 온다 | `GET /sessions/{id}`, `POST /sessions/{id}/end` |
| S06 | 촬영 | 독서 세션 | 카메라, 찍으면 사진과 확인 카드가 뜨고 "완료"(S05로), "다시 찍기", "다음 쪽"(카메라에 남음) 가운데 고른다. 사진을 누르면 원본 보기. 고를 때까지 저장하지 않는다([`ios-capture-confirm`](../work/2026-11-12-ios-capture-confirm/spec.md)). 기기에서 흐림을 검사해 기준보다 흐릴 때만 "다시 찍을까요?" 안내(P-CAP-02). 기준 [`photo-capture`](../work/2026-11-05-photo-capture/spec.md) | `POST /sessions/{id}/photos`, `POST /photos/{id}/uploaded` |
| S07 | 소화 중 | 독서 세션 | S08 상단 진행 표시. 처리 진행률, 남은 사진은 끝나는 대로 채움 | `GET /sessions/{id}/review`의 `progress` |
| S08 | 되짚어 보기 | 독서 세션 | 찍은 순서대로 사진 한 장씩, 썸네일(탭하면 원본), 표시한 문장(미리 선택)과 추천 문장(선택 안 됨), 선택한 것만 저장. 표시가 없는 사진은 추천 문장을 큰 카드로 위에. OCR 신뢰도가 아주 낮은 사진은 "글자를 잘 읽지 못했어요" 표시와 함께 다시 찍기·직접 입력하기·건너뛰기. 원본 사진 확대, 직접 입력 시트(REV-10), 쪽수 입력(CAP-06), 아직 안 올라간 사진의 "N장 올리는 중"(REV-15). 글자 고치기는 두지 않음 | `GET /sessions/{id}/review`, `PUT …/review/photos/{photoId}`, `POST …/review/complete`, `GET /photos/{id}/image`, 다시 찍기 `POST /sessions/{id}/photos` |
| S09 | 직접 선택 | 독서 세션 | S08 안 펼침 영역. 페이지 전체 텍스트에서 문장 탭으로 선택. 이어서 고른 문장은 자동으로 한 묶음, 사이의 나누기로 분리 | `GET /photos/{id}/sentences` |
| S10 | 해보기 제안 | 독서 세션 | 해보기 제안 최대 3개와 각 출처 문장. 원하는 것을 골라 한 번에 저장, 고르지 않은 것만 다시 제안받기, 건너뛰기 | `POST /sessions/{id}/action-suggestions`, `…/regenerate`, `…/finish` |
| S11 | 독서 완료 요약 | 독서 세션 | 읽은 시간, 찍은 사진 수, 먹은 문장 수, 저장한 해보기 | `GET /sessions/{id}/summary`, 알림 묻기 `PATCH /me/settings` |
| S12 | 내 문장 | 문장 | 책별 목록, 검색. 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | `GET /highlights` |
| S13 | 문장 상세 | 문장 | 문장, 출처 책·원본 사진(확대), 연관 있는 문장, 이 문장에서 나온 해보기. 문장 카드에는 문장만. 오른쪽 위 더 보기 메뉴에 문장 고치기, 쪽수 고치기(사진 있을 때), 문장 지우기(MY-05, [`ios-detail-tidy`](../work/2026-11-12-ios-detail-tidy/spec.md)). 기준 [`highlight-my-sentences`](../work/2026-11-05-highlight-my-sentences/spec.md) | `GET /highlights/{id}`, `…/similar`, `PATCH`·`DELETE /highlights/{id}`, `PATCH /photos/{id}`, `GET /photos/{id}/image` |
| S14 | 해보기 | 해보기 | 해볼 것·해본 것 목록과 출처 문장 | `GET /actions`, `PATCH /actions/{id}`, `DELETE /actions/{id}`, `POST …/restore` |
| S15 | 책 상세 | 메인 | 위 막대에 책 제목(QA10-06). 독서 기록(최신 3개, 나머지는 "기록 N개 더 보기", QA10-10), 이 책의 문장과 해보기. 제목·저자 고치기, 다 읽음·다시 읽는 중으로, 삭제(LIB-05, LIB-06). 아래 떠 있는 "이 책으로 독서 시작"(다 읽은 책은 "다시 읽기 시작")이 책 고르기 없이 S05로(LIB-07, [`ios-detail-tidy`](../work/2026-11-12-ios-detail-tidy/spec.md)) | `GET`·`PATCH`·`DELETE /books/{id}`, `GET /highlights?bookId=`, `GET /actions?bookId=`, `POST /sessions` |
| S16 | 복습 카드 | 알림 | 큰 시트(아래로 밀어 닫으면 X와 같음). 머리 "오늘의 문장", 알림으로 들어온 문장 하나, 연관 있는 문장 1개, 확인 버튼 | `GET /highlights/{id}`, `…/similar` |
| S17 | 설정 | 설정 | 오늘의 문장 알림 켜기·시간(30분 단위)·미리보기 숨김, 계정·로그아웃, 계정 지우기(사유 선택 입력), 약관·문의 | `GET /me`, `PATCH /me/settings`, `POST /auth/logout`, `DELETE /me`, `DELETE /me/devices/{deviceId}` |
| S18 | 해보기 상세 | 해보기 | 해보기 문구, 저장·완료 날짜, 출처 문장과 책·쪽수, "해봤어요" 또는 "해볼 것으로 되돌리기". 고치기와 지우기는 오른쪽 위 더 보기 메뉴: "해보기 고치기"는 고치기 시트, "해보기 지우기"는 확인 알림(MY-07, MY-08, QA8-01) | `GET`·`PATCH`·`DELETE /actions/{id}` |
| S19 | 업데이트 필요 | 시작 | 앱 버전이 최소 지원 버전보다 낮을 때만 이 화면만 보여 준다. 앱 스토어로 가는 버튼 | `GET /app-config` |

되짚어 보기(S08)의 세부 규칙(문장 단위, 나누기, 글자를 못 읽은 사진)은 [`work/2026-11-05-review-look-back/spec.md`](../work/2026-11-05-review-look-back/spec.md)에 있습니다.

## 시안

시안은 [캔버스](https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2)(claude.ai, 비공개) "작업 중" 페이지에 있다. 아래 "보드"는 그 페이지의 보드 파일 이름이고, 정확한 간격·크기·색 값은 보드 HTML에 있다. 읽는 법과 바꾸는 순서는 [`../design/README.md`](../design/README.md).

| 화면 | 상태 | 보드 | 동작 기준 |
| --- | --- | --- | --- |
| S01 로그인 | 첫 가입: 이용약관, 개인정보 처리방침 동의 | `v2-Agreement` | `work/2026-11-16-user-agreement-two-checks/spec.md` AUTH-04(시안의 나이·AI 처리 줄은 뺀다) |
| S01 로그인 | Apple 로그인 버튼 하나 | `v2-Login` | `work/2026-10-30-auth/spec.md` AUTH-01 |
| S01 로그인 | (보류) 같은 이메일로 다른 공급자 로그인: 계정 연결 묻기. 두 번째 공급자 때 쓴다 | `v2-AccountLink` | AUTH-03, SEO-16 |
| S02 사용자 가이드 | 카드 네 장(그림 1-B, 2-A, 3-B, 4-C, 앱 문구) | `GuideA` ([사용자 가이드 캔버스](https://claude.ai/artifact/KdW9ti7sG2zAhAf8bk9MVD)) | `work/2026-11-17-ios-user-guide/spec.md` IOS-30, IOS-31 |
| S03 서재 | 이어서 하기, 다 읽은 책이 있는 기본 상태 | `v2-Main` | `work/2026-11-04-book-library/spec.md` LIB-01 |
| S03 서재 | 이어서 하기 칩 문구: 남은 사진이 있으면 "N장 보기", 없으면 "마치기만 남음" | `A.dc.html` ([이어서 하기 칩 시안](https://claude.ai/artifact/FMffCWNebkVnH7nYvCWBaZ)) | `work/2026-11-19-ios-library-pending-chip/spec.md` LIB-09 |
| S03 서재·S12 내 문장 | 오늘의 문장 카드와 색 표지, 문장 카드(2026-11-10 새 모양) | `D-Merged`, `Quote-Mark` 1안 ([분위기 시안 캔버스](https://claude.ai/artifact/8xpAtRpFEheq53GFh1Wkny)) | `work/2026-11-10-ios-library-refresh/spec.md` IOS-19~IOS-21 |
| S03 서재 | 독서 시작: 책 고르기 시트 | `v2-BookPicker` | `work/2026-11-05-session-reading/spec.md` SES-01 |
| S03 서재 | 읽는 책이 없을 때: 본문 첫 책 카드(제목 칸 하나), 떠 있는 버튼이 "추가하고 독서 시작". 다 읽은 책만 있으면 "다음 책" 문구 | D안 ([빈 서재 시안](https://claude.ai/artifact/QcQ1YqmH7cWNdYkcjeQzF8)) | `work/2026-11-19-ios-library-first-book/spec.md` LIB-08 |
| S04 책 추가 | 제목과 저자 시트 | `v2-BookAdd` | `work/2026-11-04-book-library/spec.md` LIB-03 |
| S04 책 추가 | 이미 있는 책(`409 BOOK_DUPLICATE`) | `v2-BookAddDuplicate` | LIB-03 |
| S05 독서 중 | 타이머, 촬영 버튼 | `v2-Reading` | `work/2026-11-05-session-reading/spec.md` SES-01~04 |
| S06 촬영 | 찍은 직후 확인 카드 | `v2-Capture` | CAP-01~04, `work/2026-11-12-ios-capture-confirm` |
| S06 촬영 | 찍은 사진 원본 보기 | `v2-CaptureOriginal` | `work/2026-11-12-ios-capture-confirm` CAP-09 |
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
| S13 AI로 고치기 시트 | (앱에서 지움, MY-05 [`ios-detail-tidy`](../work/2026-11-12-ios-detail-tidy/spec.md)) | `v2-AIFix` | MY-05 |
| S13 문장 상세 | 더 보기 메뉴(쪽수 고치기, 지우기) | `v2-HighlightMenu` | MY-05, CAP-06 |
| S13 문장 상세 | 문장 지우기 확인 | `v2-HighlightDelete` | MY-05 |
| S13 문장 고치기 시트 | 글 고치기 | `v2-HighlightEdit` | MY-05 |
| S14 해보기 | 해볼 것, 해본 것, 밀어서 지우기 | `v2-MyActions` | `work/2026-11-05-action-suggest/spec.md` MY-06, MY-09 |
| S14 해보기 | 지운 뒤 실행 취소 | `v2-MyActionsUndo` | MY-09 |
| S14 해보기 | 해보기가 없을 때 | `v2-MyActionsEmpty` | MY-06 |
| S15 책 상세 | 독서 기록, 이 책의 문장과 해보기 | `v2-BookDetail` | `work/2026-11-04-book-library/spec.md` LIB-04 |
| S15 책 상세 | 더 보기 메뉴(고치기, 다 읽음, 지우기) | `v2-BookMenu` | LIB-05, LIB-06 |
| S15 책 상세 | 책 지우기 확인 | `v2-BookDelete` | LIB-05, P-DATA-02 |
| S16 복습 카드 | 연관 있는 문장 1개, 확인 | `v2-ReviewCard` | `work/2026-11-06-reminder-daily-review/spec.md` RVW-03 |
| S16 복습 카드 | 큰 시트로 띄우기 | `Decide-Sheet` (분위기 시안 캔버스) | `work/2026-11-10-ios-library-refresh/spec.md` IOS-22 |
| 공통 | 탭 안 아래 화면(S15, S17, 계정 지우기)에서도 탭 바 남김 | `Decide-TabBar` (분위기 시안 캔버스) | IOS-23 |
| S17 설정 | 오늘의 문장 알림, 계정, 도움말, 계정 지우기 | `v2-Settings` | `work/2026-11-04-user-settings/spec.md` SET-01~04, SET-06 |
| S17 설정 | 기기 알림 꺼짐, 올리는 중이라 로그아웃 막힘 | `v2-SettingsBlocked` | SET-01, SET-04 |
| S17 설정 | 알림 시간 고르기(30분 단위) | `v2-TimePicker` | SET-01 |
| S17 계정 지우기 | 1단계 사유 고르기 | `v2-DeleteReason` | SET-05 |
| S17 계정 지우기 | 2단계 마지막 확인 | `v2-DeleteConfirm` | SET-05 |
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
