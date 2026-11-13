# Intent: 디자인 시스템 컴포넌트와 토큰 정리

## Problem

2026-11-12 일관성 감사(코드 감사 + 시뮬레이터 QA)의 "묶음 C"다. 사용자가 보고서 캔버스(보드 `Components.dc.html`)를 보고 범위를 정했다.

- DS 컴포넌트를 만들어 두고 화면이 쓰지 않는다. 되짚어 보기(S08)와 촬영(S06)이 경고 카드, "소화 중" 띠를 직접 다시 그려 모서리·여백·색이 DS와 다르다.
- 카드 모서리가 20, 16(숫자), 12(`md`)로 섞였다. 디자인 규칙은 본문 카드 16pt(`radius-lg`)다.
- 상태 칩이 두 모양이다. 서재는 `brand-tint` 면 + 검정 글자 + 여백 8/4, 책 상세는 `accentColor` 12% 면 + 초록 글자 + 여백 10/3.
- 독서 완료 요약(S11)의 "1시간 16분"이 두 줄로 꺾여 세 칸의 라벨 높이가 어긋난다.
- 주요 버튼 몇 곳이 DS 버튼(`dsPrimary` 등) 대신 시스템 스타일을 직접 쓴다. 규칙은 "화면은 `dsPrimary`, `dsSecondary`, `dsText`, `dsGlass`만"(QA8-01).
- 두 줄 행의 둘째 줄이 `subheadline`·`footnote`로 섞였고 줄 간격도 2·4로 다르다.
- `Color.accentColor`, `.secondary`·`.primary`·`.tertiary`를 화면에서 직접 쓴다.
- 독서 중(S05)과 촬영(S06)의 떠 있는 유리 버튼에 큰 글자 상한이 없다(서재·책 상세에는 있다).
- 푸시로 연 해보기 목록·내 문장(한 책)의 제목 모양이 정해져 있지 않고, 닫기 버튼 몇 곳에 VoiceOver 이름 "닫기"가 없다.

## Outcome

- 되짚어 보기와 촬영의 경고 카드는 DS `WarningCard`, 되짚어 보기의 "소화 중"은 DS `ProgressBanner`다.
- 상태 칩은 DS `StatusChip` 하나(`brand-tint` 면 + `brand` 글자 + 여백 `s2`/`s1`)를 서재와 책 상세가 같이 쓴다.
- 화면의 본문 카드 모서리는 `DSRadius` 토큰, 색은 `DSColor` 토큰, 버튼은 DS 버튼만 쓴다.
- S11 통계 세 칸의 값은 한 줄이고 라벨이 같은 선에 선다.
- 두 줄 행 둘째 줄은 `.subheadline` + `ink-secondary`, 줄 간격 `DSSpacing.s1`.
- 떠 있는 유리 버튼은 모두 큰 글자 상한(`accessibility1`)이 있고, 닫기 버튼은 모두 VoiceOver에서 "닫기"로 읽힌다. 푸시 화면 제목은 작은(inline) 제목이다.

## Done when

| ID | 사용자 스토리 | 완료 기준 |
| --- | --- | --- |
| REV-08 | 사용자는 글자를 거의 못 읽은 사진에서 할 일을 고른다 (모양 바뀜) | S08의 인식 실패 카드가 `WarningCard(kind: .unreadable)`. 다시 찍기(주요), 직접 입력하기, 건너뛰기. 직접 입력 한도에 닿으면 직접 입력하기가 꺼진다 |
| CAP-03 | 사용자는 흐린 사진 경고를 보고 다시 찍거나 그대로 쓴다 (모양 바뀜) | S06 흐림 카드가 `WarningCard(kind: .blurry)`. 다시 찍기(주요), 그대로 쓰기 |
| REV-01 | 사용자는 처리 중인 사진 수를 본다 (모양 바뀜) | S08 위 "소화 중" 띠가 `ProgressBanner(done:total:)`. 문구 "N장 중 M장"은 그대로 |
| IOS-24 | 사용자는 같은 모양의 상태 칩을 본다 | DS `StatusChip`: `brand-tint` 면, `brand` 글자, `footnote` Semibold, 여백 `s2`/`s1`, 캡슐. 서재 "이어서 하기"와 책 상세 상태 칩이 이것을 쓴다 |
| ACT-05 | 사용자는 독서 완료 요약의 숫자를 한눈에 본다 (모양 바뀜) | 통계 값은 한 줄(넘치면 글자를 줄임), 세 칸의 라벨이 같은 선 |
| IOS-25 | 화면의 버튼은 DS 버튼이다 | 앱 화면 소스에 `.borderedProminent`, `.glassProminent`, `.buttonStyle(.bordered)`, 촬영 전용 버튼 스타일이 없다 |
| IOS-26 | 화면은 DS 토큰을 쓴다 | 본문 카드 모서리는 `DSRadius`, 색은 `DSColor`. 두 줄 행 둘째 줄은 `.subheadline` + `inkSecondary`, 줄 간격 `DSSpacing.s1` |
| IOS-27 | 큰 글자와 VoiceOver에서도 떠 있는 버튼과 닫기가 같다 | S05·S06 떠 있는 유리 버튼에 `accessibility1` 상한. 닫기 버튼은 `Button(role: .close)` + "닫기" 이름 |
| IOS-28 | 사용자는 푸시로 연 화면에서 작은 제목을 본다 | 책 상세에서 연 해보기 목록과 내 문장(한 책)이 inline 제목. 탭 첫 화면은 그대로 |

## Out of scope

- `SelectRow`, `PhotoCell`, `SentenceCard`, `ActionCard`를 화면에 쓰기(spec Deferred에 이유).
- 고치기 시트·오류 색·더 보기 메뉴·실행 취소 띠(`2026-11-13-ios-edit-flow`), 화면 문구(`2026-11-13-ios-copy-tidy`).
- 아래 단일 주요 버튼의 `fullWidth`와 `safeAreaBar`/`safeAreaInset` 섞임, 햅틱(감사 묶음 C의 나머지).
- 서버와 API.
