# 디자인 시스템

> 원본: [디자인 시스템 아티팩트](https://claude.ai/artifact/DPMLTmthWJxxeQHC8McT7X)(claude.ai, 비공개)에서 2026-10-30에 옮겼다. **이 파일이 기준이다.** 원본과 다르면 이 파일을 따른다. 옮기면서 그 뒤 기획 변경(중앙점 규칙, 문구)을 반영했다.
>
> 값은 [`tokens.json`](tokens.json). 화면별 시안은 캔버스에 있고, 보드 지도는 [`../common/screens.md`](../common/screens.md) "시안".

찍고, 소화하고, 남기는 독서. 책먹자는 iOS 앱이고, 이 디자인 시스템은 Apple Human Interface Guidelines(HIG)를 기준으로 한다. **iOS가 이미 잘하는 건 그대로 쓰고, 책먹자만의 것은 본문 영역의 문장과 딥 그린 한 가지 색에 담는다.**

## 원칙

1. **두 개의 층.** 탭 바·툴바 같은 기능 층은 Liquid Glass 표준 컴포넌트가 맡고, 그 아래 본문 층에서 책먹자다움(문장, 색, 카드)을 표현한다. 브랜드 색은 바 배경이 아니라 본문에 둔다(HIG Color, WWDC26 "Communicate your brand identity on iOS").
2. **시스템 그대로.** 시스템 글꼴(문장 본문만 본명조, "글자" 참고), 시스템 시맨틱 색, SF Symbols, 표준 탭 바·내비게이션·시트를 쓴다. 이 문서의 색 값은 시안용 참고값이고, 코드에서는 각 토큰에 적힌 SwiftUI 색을 쓴다(HIG: 시스템 색 값을 하드코딩하지 말 것).
3. **문장이 주인공.** 장식 대신 크기·굵기·여백으로 문장을 돋보이게 한다. 형광펜 칠은 쓰지 않는다.
4. **회색 바탕, 흰 카드.** iOS 그룹 배경 위에 카드를 얹고, 카드 사이는 간격으로 나눈다.
5. **색은 아껴서.** 딥 그린은 앱 강조색(AccentColor)과 본문의 몇 자리에만. 유리 버튼에 색을 입히는 건 화면당 주요 동작 하나뿐이다.

## 결정 기록

| 항목 | 결정 | 근거 |
| --- | --- | --- |
| 글꼴 | 화면 글자는 시스템 글꼴, 문장 본문만 본명조(Noto Serif KR) | 문장이 화면 글자와 구분되어 책에서 옮긴 글로 읽힘. 시안 `Font-Compare`, `Font-Applied`에서 넷을 비교해 고름(2026-11-10). 무료(SIL OFL 1.1), 굵기 Regular·SemiBold 둘만 넣음(약 15MB). Dynamic Type은 `Font.custom(relativeTo:)`와 `UIFont.preferredFont`의 크기로 따름 |
| 바탕 | 그룹 배경 + 흰 카드 | iOS 그룹 배경 체계(system / grouped의 primary·secondary). 다크·대비 증가 자동 대응 |
| 문장 표현 | 형광펜 없음. 크기·굵기·큰따옴표 | 선택 상태는 체크 모양으로 구분(색에만 의존하지 않기) |
| 본문 주요 버튼 | (확정) 검정(label 색) 캡슐 | 딥 그린 비교안과 화면 시안으로 비교해 결정. 버튼까지 초록이면 탭·촬영·진행·액션과 겹쳐 색이 흔해지고 문장보다 장치가 먼저 보임. 딥 그린은 책먹자만의 순간에만 |
| 강조색 | 딥 그린을 AccentColor로 | 무채색 위주 앱에서는 브랜드 색을 강조색으로 쓰는 게 효과적(HIG Color) |
| Liquid Glass | 표준 컴포넌트 적극 사용, 커스텀은 최소 | 본문 층에는 쓰지 않음, 커스텀 컨트롤엔 아껴서(HIG Materials) |
| 테마 | 라이트, 다크, 각 대비 증가 | 커스텀 색은 라이트·다크·대비 증가 값을 모두 둘 것(HIG Color) |

## 색

테마는 네 가지: 라이트, 다크, 라이트·대비 증가, 다크·대비 증가. 각 토큰의 설명에 코드에서 쓸 SwiftUI 색을 적었다.

| 토큰 | 코드 | 역할 |
| --- | --- | --- |
| `bg` | `.systemGroupedBackground` | 화면 바탕 |
| `surface` | `.secondarySystemGroupedBackground` | 카드·셀 |
| `surface-sunken` | `.systemGray5` | 카드 안 자리 표시 |
| `separator` | `.separator` | 카드 안 행 구분선 |
| `ink` | `.label` | 본문, 고른 문장 |
| `ink-secondary` | 커스텀 | 카드 머리말, 추천 문장 |
| `ink-tertiary` | `.secondaryLabel` | 시간, 출처 같은 메타 |
| `control-off` | `.systemGray` | 선택 안 된 체크 테두리 |
| `action` / `on-action` | `.primary` / `.systemBackground` | 본문 주요 버튼, 선택된 체크 |
| `brand` | AccentColor(커스텀) | 딥 그린 |
| `danger` | `role: .destructive` | 삭제 |

**보조 글자 대비 규칙.** 시스템 `secondaryLabel`은 라이트 모드 흰 카드 위에서 약 3.4:1로, HIG가 권하는 글자 대비 4.5:1에 못 미친다. 그래서 꼭 읽어야 하는 보조 글자(카드 머리말, 추천 문장)는 4.5:1 이상인 커스텀 `ink-secondary`를 쓰고, `secondaryLabel`은 놓쳐도 되는 메타 정보에만 쓴다. `tertiaryLabel`은 글자에 쓰지 않는다. 컨트롤 테두리와 선택 표시는 3:1 이상.

**강조색(딥 그린)이 쓰이는 곳.** 선택된 탭, 유리 위 주요 동작 버튼의 틴트(촬영 버튼), 링크, 토글, 본문의 진행 표시와 액션 제안. 같은 색을 다른 뜻으로 쓰지 않는다. 딥 그린은 "책먹자의 주요 동작과 성장"만 뜻한다.

## 글자

화면 글자는 시스템 글꼴이고, SwiftUI 텍스트 스타일로 지정한다. 사용자가 먹은 문장 본문만 본명조다(아래 "문장 스타일"). 표의 크기는 HIG의 Large(기본) 설정 값이며, 사용자의 글자 크기 설정에 따라 시스템이 바꾼다.

| 스타일 | 크기/줄 높이 | 굵기 | 쓰는 곳 |
| --- | --- | --- | --- |
| `.largeTitle` | 34/41 | Bold(강조) | 탭 첫 화면 제목(내비게이션 바) |
| `.title2` | 22/28 | Bold(강조) | 완료 요약, 액션 제안 제목 |
| `.title3` | 20/25 | Semibold | 카드 안 큰 제목 |
| `.headline` | 17/22 | Semibold | 내비게이션 제목, 카드 제목, 버튼 |
| `.body` | 17/22 | Regular | 본문 |
| `.callout` | 16/21 | Regular | 안내 문장 |
| `.subheadline` | 15/20 | Regular | 셀 둘째 줄 |
| `.footnote` | 13/18 | Semibold(강조) | 카드 머리말 |
| `.caption` | 12/16 | Regular | 출처, 시간 |
| `.caption2` | 11/13 | Regular | 최소 크기. 이보다 작게 쓰지 않는다 |

- Light, Thin, Ultralight 굵기는 쓰지 않는다(HIG).
- **문장 스타일**은 본명조를 iOS 스타일 크기에 맞추고 한글 줄 간격을 더한다: `quote-hero`(본명조 SemiBold, .title2 크기 + 줄 간격 4), `sentence`(본명조 SemiBold, .body 크기 + 3), `sentence-muted`(본명조 Regular, .body 크기 + 3), `sentence-footnote`(본명조 Regular, .footnote 크기 + 2, 해보기 카드에 붙는 출처 문장). 문장 본문이 아닌 글자(해보기 문구, 출처, 제목)에는 쓰지 않는다.
- 본명조 파일은 SIL Open Font License 1.1이다. 앱에 `OFL.txt`를 같이 넣고, 글꼴 파일을 고치거나 잘라 쓰지 않는다.
- 글자 크기를 키웠을 때 문장은 잘리지 않고 여러 줄로 줄바꿈되게 한다(`.lineLimit(nil)`).
- 타이머는 48pt를 `@ScaledMetric(relativeTo: .largeTitle)`로 지정해 글자 크기 설정을 따르게 하고, 숫자는 `.monospacedDigit()`.

## 간격과 모양

- 화면 좌우 여백과 카드 안 여백 16pt, 카드 사이 8pt, 섹션 사이 24pt.
- 누를 수 있는 것은 모두 44×44pt 이상(HIG).
- **모양은 세 종류**(WWDC25 새 디자인 시스템): 고정(본문 카드 16pt), 캡슐(버튼, 떠 있는 버튼, 체크), 동심원(카드 안 썸네일처럼 바깥 모서리에서 안쪽 여백을 뺀 값).
- iPhone 화면 아래쪽 버튼은 캡슐로, 화면 가장자리와 여유를 둔다.
- 그림자는 쓰지 않는다.

## Liquid Glass

| 자리 | 쓰는 법 |
| --- | --- |
| 하단 탭 바(서재·문장·해보기) | 기본 `TabView`. 선택된 탭은 강조색(딥 그린) |
| 내비게이션 버튼(닫기, 1/3) | 기본 툴바 아이템. 바에 배경색을 넣지 않는다 |
| 독서 중 촬영 버튼 | `.glassEffect(.regular.tint(.accentColor).interactive())`. 화면의 유일한 색 입힌 유리 |
| 서재 "독서 시작" | 목록 아래에 떠 있는 `.buttonStyle(.glassProminent)`(`dsGlass(prominent: true)`), 왼쪽에 `book.fill` 아이콘. 서재의 유일한 색 입힌 유리(캔버스 `Start-Button` A안) |
| 되짚어 보기 "다음 사진" | `.buttonStyle(.glassProminent)` 또는 본문 검정 캡슐 중 하나만. 화면당 색 입힌 주요 동작은 하나 |
| 원본 사진 전체 화면 | 사진 위 컨트롤만 `.clear` 유리. 밝은 사진이면 35% 어두운 막을 깐다 |
| 카드, 목록 행, 문장 | 유리 쓰지 않음(본문 층) |

- 기본은 `regular` 유리. `clear`는 사진처럼 풍부한 배경 위에서만 쓰고, 둘을 섞지 않는다.
- 유리 위에 유리를 겹치지 않는다. 가까운 유리 버튼은 `GlassEffectContainer`로 묶는다.
- 첫 화면처럼 멈춰 있는 상태에서는 본문과 유리가 겹치지 않게 배치한다.
- 투명도 줄이기, 대비 증가, 동작 줄이기는 시스템이 자동 적용한다. 각 설정을 켜고 직접 확인한다.

## 아이콘

SF Symbols만 쓴다. 탭: `books.vertical`(서재), `quote.opening`(문장), `checklist`(해보기). 촬영 `camera`, 설정 `gearshape`, 선택 `checkmark.circle.fill` / `circle`, 경고 `exclamationmark.triangle`, 인식 실패 `eye.slash`. 심볼 굵기는 옆 글자 굵기에 맞춘다. 로고는 서재 화면 첫 진입에만 두고 다른 화면에선 반복하지 않는다.

### 앱 아이콘 (2026-11-11)

- 모양: 오른쪽 위 모서리를 크게 한 입 베어 문 딥 그린 책, 크림 바탕. 캔버스 "책먹자 앱 아이콘 시안"의 A2안.
- 원본: `ios/Chaekmeokja/Resources/AppIcon.icon`(Icon Composer). 전경은 책만 오려 낸 투명 PNG 한 장, 바탕은 크림 단색 fill이다.
- 유리 효과와 다크·투명·틴트 모양은 시스템이 만든다. 이미지에 유리·그림자를 그려 넣지 않는다.
- 전경 PNG는 Gemini로 만든 시안 `ios/Artwork/AppIcon/source-a2.png`에서 `cutout.py`로 배경을 떼고(Gemini 표시도 함께 지워진다), `retouch.py`로 손봐 만든다. 손보는 것: 오른쪽 책장 띠를 종이색으로 채움, 민트 쐐기와 연두빛 삼각형을 종이색으로, 초록과 종이 경계의 흰 줄 지우기.

## 말투

화면 문구의 기준은 이 절이다. 컨셉 문서(`product/concept.md` "톤")에는 원칙만 있다.

따뜻하고 가볍게, 재촉하지 않게. "먹는다·소화한다" 은유는 핵심 순간에만, 버튼은 동작을 그대로 말한다.

| 순간 | 문구 |
| --- | --- |
| 독서 시작 | 오늘은 어떤 책을 먹어 볼까요? |
| 촬영 직후 | 저장할게요 |
| 처리 중 | 소화 중이에요 |
| 독서 끝 | 오늘 먹은 문장 3개 |
| 추천 문장 (표시 있는 사진) | 이 문장도 함께 기억해 볼까요? |
| 추천 문장 (표시 없는 사진) | 이 페이지의 핵심 문장 |
| 흐린 사진 | 흐리게 찍혔어요. 다시 찍을까요? |
| 해보기 제안 | 오늘 먹은 문장으로 해볼 만한 것 |
| 복습 알림 | 예전에 먹은 문장, 다시 꺼내 볼까요? |

## 화면 표기 (2026-10-30)

화면 문구에서 중앙점(·)은 되도록 쓰지 않는다. 문서 본문의 중앙점은 그대로 둔다.

- 정보는 줄을 나누고, 같은 줄이면 쉼표로 잇는다: "같은 책, 171쪽"
- 날짜·쪽수·개수처럼 짧은 값은 같은 줄 오른쪽 끝에 둔다: 왼쪽 "132쪽", 오른쪽 "1번째 사진"
- 개수에는 단위를 붙인다: "1개 더 보기", "다 읽은 책 4권", "2문장 묶음"
- 상태를 강조할 때만 칩(작은 캡슐, `brand-tint` 면 + `brand` 글자)을 쓴다: "1장 남음", "제안 3개", "1곳 바뀜"

## 확인 체크리스트

- 라이트·다크 × 기본·대비 증가, 네 조합에서 모든 화면 확인
- 투명도 줄이기 켜고 끄고, 대비 증가와 함께 켜서 확인
- 가장 큰 글자 크기에서 버튼·문장이 잘리지 않는지
- 선택 상태가 색 없이도(체크 모양으로) 구분되는지

## 아직 정하지 않은 것

- 위젯·잠금 화면

## 참고한 공식 자료

- HIG Typography, Color, Materials (developer.apple.com/design/human-interface-guidelines)
- WWDC25 "Meet Liquid Glass", "Get to know the new design system"
- WWDC26 "Communicate your brand identity on iOS"
- App Store Connect "Sufficient Contrast evaluation criteria", Apple "UI Design Dos and Don'ts"

## 컴포넌트

화면 시안에서 반복되는 부품. iOS에서는 화면보다 이 부품을 먼저 만든다.

### Button

다음 동작을 실행하는 버튼으로, iPhone 기본 모양인 캡슐을 쓰고 본문 버튼과 떠 있는 유리 버튼 두 갈래로 나뉜다.

- **본문 주요 버튼**: `action` 면 + `on-action` 글자, `.headline`, 높이 50pt, 캡슐(`radius-full`). 화면당 하나(저장). 서재의 "독서 시작"은 떠 있는 유리 버튼이다. SwiftUI `.buttonStyle(.borderedProminent)` + `.tint(.primary)` + `.buttonBorderShape(.capsule)` + `.controlSize(.large)`.
- **본문 보조 버튼**: `surface` 면 + `ink` 글자, 캡슐. `.buttonStyle(.bordered)` 계열(다시 제안받기, 넘기기, 독서 끝).
- **떠 있는 유리 버튼**: 본문 위에 떠 있을 때만. 화면의 유일한 주요 동작이면 강조색 틴트(`.glassEffect(.regular.tint(.accentColor).interactive())` 또는 `.buttonStyle(.glassProminent)`), 나머지는 틴트 없는 `.buttonStyle(.glass)`. 색 입힌 유리는 화면당 하나.
- 화면 아래쪽 버튼은 가장자리와 여유를 둔다. 모든 버튼은 44×44pt 이상.
- 글자는 동작을 그대로 말한다("저장", "다시 찍기"). 비활성 버튼 대신 누른 뒤 이유를 안내한다. 예외: 되짚어 보기 "마치기"는 사진이 다 올라갈 때까지 잠그고, 버튼 바로 위에 이유를 늘 보여 준다(REV-15).

### SentenceCard

책 문장 하나를 보여주는 카드로, 서재의 오늘의 복습 문장과 복습 카드에 쓰며 문장 길이에 따라 글자 크기와 줄 수가 달라진다.

- `surface` 카드, `radius-lg`, 안쪽 여백 `space-4`(넓게 쓸 땐 20pt).
- 머리말은 `footnote` + `ink-secondary`("오늘의 복습 문장").
- 문장은 큰따옴표로 감싼다. 형광펜 칠은 쓰지 않는다.
- 출처는 `caption` + `ink-tertiary`. 왼쪽 "[책 제목] 132쪽", 오른쪽 "3일 전". 복습 카드처럼 넓을 땐 두 줄로 "[책 제목] 132쪽" / "3일 전에 먹음".

#### 문장 길이 규칙

| 길이(공백 포함 글자 수) | 스타일 | 서재 카드 | 복습 카드·문장 상세 |
| --- | --- | --- | --- |
| 40자 이하 | `quote-hero` (.title2 Bold + 줄 간격 4) | 전부 표시 | 전부 표시 |
| 41~90자 | `sentence` (.body Semibold + 줄 간격 3) | 전부 표시 | 전부 표시 |
| 90자 초과 | `body` + 줄 간격 3 | 최대 4줄, 끝에 "전체 보기" | 전부 표시, 길면 화면 스크롤 |

- **자르는 곳은 서재 카드뿐.** 문장 하나만 보는 화면(복습 카드, 문장 상세)에서는 어떤 길이든 자르지 않는다. 서재 카드도 탭하면 항상 전체 문장으로 간다(HIG: 큰 글자 크기에서는 자르지 말고 줄바꿈).
- **글자 크기 설정이 커지면** 서재 카드의 최대 줄 수도 늘린다. 접근성 크기(`dynamicTypeSize.isAccessibilitySize`)에서는 6줄.
- **한글 줄바꿈은 단어 단위로.** UIKit은 `lineBreakStrategy = .hangulWordPriority`, SwiftUI는 같은 설정의 텍스트를 쓴다. 단어 중간에서 줄이 끊기지 않게 한다.
- 40자·90자는 시작값이다. 서버에 쌓인 실제 문장 길이 분포를 보고 조정한다.
- 사용하는 쪽이 정하는 것: 문장, 출처, 놓일 화면(서재 카드인지 단독 화면인지), 탭했을 때 이동할 곳(문장 상세).

### SelectRow

되짚어 보기에서 남길 문장을 고르는 행으로, 원형 체크와 문장(또는 이어진 문장 묶음)으로 이뤄진다.

- 행 높이는 내용에 맞추되 최소 `tap-min`. 행 전체를 누를 수 있다.
- **선택됨**: `action` 원 안에 체크, 문장은 `sentence` + `ink`.
- **선택 안 됨**: `control-off` 테두리 원, 문장은 `sentence-muted` + `ink-secondary`.
- 표시한 문장은 미리 선택된 상태로, 추천 문장은 선택 안 된 상태로 시작한다.
- 같은 카드 안 행 사이는 0.5pt `separator`. 카드 머리말로 "표시한 문장", "추천 문장"을 나눈다.
- SwiftUI: `checkmark.circle.fill` / `circle` 심볼.

#### 문장 묶음 (합치기·나누기)

- **최소 단위는 문장.** 문장 일부만 고르는 상태는 없다.
- **묶음**: 같은 사진 안에서 이어진 문장 여러 개가 한 행이 된다. 체크는 첫 줄 옆에 하나, 문장은 줄바꿈으로 이어 쓰고, 아래에 `footnote` + `brand`로 "2문장 묶음"을 단다. 선택된 묶음의 바탕은 `brand-tint`.
- **자동 판별**: 형광펜·밑줄이 문장 경계를 넘어 이어지면 처음부터 묶음으로 보여준다.
- **직접 고르기**: 바로 옆 문장을 이어서 고르면 자동으로 묶음이 된다.
- **나누기**: 묶음 아래 "나누기" 캡슐 버튼(`footnote` + `brand` 테두리, 44pt 터치 영역).
    - 2문장 묶음: 누르면 바로 두 행으로 갈라진다.
    - 3문장 이상 묶음: 누르면 문장이 한 줄씩 펼쳐지고, 문장 사이마다 "여기서 나누기" 자리가 생긴다. 원하는 자리를 누르면 그 자리에서 갈라지고, 여러 곳을 눌러 세 조각 이상으로 나눌 수 있다. "완료"(`brand` 면 캡슐)로 원래 보기로 돌아간다.
    - 나눈 행은 모두 선택 상태를 유지한다. 특정 문장을 빼려면 나눈 뒤 그 행의 체크를 푼다. 묶음 안 문장 하나만 해제하는 동작은 없다.
    - 나눈 자리에는 점선과 "나눴어요" 표시, "다시 합치기" 버튼을 남겨 같은 자리에서 되돌릴 수 있게 한다.
- 묶음 길이에 상한은 없다. 표시는 SentenceCard의 문장 길이 규칙을 따른다.
- 떨어진 문장, 다른 사진의 문장은 합칠 수 없다.
- 접근성: 묶음은 VoiceOver에서 한 요소로 읽고, 나누기·합치기는 사용자 지정 동작(`accessibilityAction`)으로도 제공한다.

### PhotoCell

찍은 사진 한 장을 가리키는 셀로, 썸네일, 쪽수와 순서, 원본 보기 안내로 이뤄진다.

- `surface` 카드 안, 썸네일 40×52pt `radius-sm`(로딩 중엔 `surface-sunken`).
- 첫 줄 왼쪽 `body`("132쪽"), 오른쪽 `footnote` + `ink-secondary`("1번째 사진"). 둘째 줄 `subheadline` + `ink-tertiary`("탭하면 원본 보기", 되짚어 보기에서는 "탭해서 원본 보기, 쪽수 고치기").
- 오른쪽 끝 `chevron.right`는 `control-off`. 셀 전체가 원본 보기로 이동한다.

### ProgressBanner

독서 끝 직후 아직 처리 중인 사진이 있을 때 되짚어 보기 맨 위에 띄우는 진행 표시다.

- `surface` 카드, 글자 `footnote`, 왼쪽 "소화 중", 오른쪽 "3장 중 2장", 막대 높이 4pt, 빈 부분 `surface-sunken`, 찬 부분 `brand`.
- 모두 끝나면 사라진다. 남은 사진은 끝나는 대로 목록에 채워진다.

### ActionCard

그날 고른 문장에서 나온 액션 하나를 보여주는 카드로, 딥 그린이 면으로 쓰이는 몇 안 되는 자리다.

- `brand-tint` 면, 머리말 `footnote` + `brand`("오늘 해볼 것"), 액션 문구 `headline` + `ink`.
- 출처 문장은 `caption` + `ink-secondary`, 큰따옴표로 감싼다.
- 제안은 최대 3장까지 세로로 쌓고, 카드마다 체크(`checkmark.circle.fill` / `circle`)로 고른다. 고른 카드만 `brand-tint` 면, 고르지 않은 카드는 `surface` 면.
- 아래에 주요 버튼("N개 저장")과 보조 버튼(다시 제안받기, 넘기기)을 둔다. 다시 제안받기는 고르지 않은 카드만 바꾼다.
- 해보기 목록에서는 같은 카드를 `surface` 면으로 쓰고 머리말만 `brand`로 남긴다.

### WarningCard

흐린 사진이나 글자 인식 실패처럼 사용자가 한 번 더 손봐야 할 때만 쓰는 안내 카드다.

- `warning-tint` 면, 제목 `headline` + `warning`, 설명 `subheadline` + `warning`.
- 바로 아래에 해결 버튼을 둔다. 주요 버튼은 하나.
    - 흐린 사진(촬영 직후): 다시 찍기(주요) · 그대로 쓰기
    - 글자를 거의 못 읽은 사진(되짚어 보기): 다시 찍기(주요) · 직접 입력하기 · 건너뛰기. 고를 문장 목록이 없으므로 "직접 고르기"는 두지 않고, 독서 직후라 책이 곁에 있으므로 "나중에 다시 찍기"도 두지 않는다.
- 직접 입력하기는 시트로 띄우고, 위쪽에 확대 가능한 원본 사진, 아래에 여러 줄 입력칸과 저장 버튼을 둔다.
- 아이콘은 `exclamationmark.triangle`(흐림), `eye.slash`(인식 실패).
- 문제가 없을 땐 절대 띄우지 않는다. 괜찮은 사진은 확인 없이 지나간다.
