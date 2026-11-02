# iOS 개발 계획

> 2026-11-02. 결정은 D22~D35([`decisions/README.md`](decisions/README.md))로 확정했다. iOS 작업 규칙은 [`../../ios/CLAUDE.md`](../../ios/CLAUDE.md), 전체 일정은 [`roadmap.md`](roadmap.md) 7.

## 목표와 전제

- 포트폴리오의 무게는 백엔드에 있다. iOS는 **백엔드의 핵심 흐름(찍기 → 업로드 → 작업 큐 → 되짚어 보기)을 실제 앱으로 보여 주는 것**이 목표다.
- 개발자는 Swift가 처음이다. 그래서 코드는 Claude가 짜되, 단계마다 "왜 이렇게 생겼는지" 설명을 남기고 사람이 읽고 설명할 수 있는 코드만 남긴다.
- 모양은 시안, 동작은 기능 명세, 데이터는 API 문서를 따른다. 볼 문서는 `ios/CLAUDE.md` "볼 문서".

## 정한 것

결정 D22~D35([`decisions/README.md`](decisions/README.md)). 요약하면 1차 범위는 핵심 루프와 S04 책 추가(D22), 탭 3개를 두고 범위 밖은 "준비 중"(D29), 알림 묻기는 1차에서 뺌(D30), 업로드 큐는 사람이 설계(D31), 머지는 다른 PR처럼 사람이(D32), 디자인 시스템과 뼈대는 지금부터 병행(D23), iOS 26(ADR 0019), 애플 로그인 먼저(D25), `@Observable` 화면 모델(ADR 0020), Xcode 기본 프로젝트 + 로컬 패키지 2개(ADR 0021), 무료 개발자 계정으로 시작(D28), 1차 로그인은 애플 버튼 하나만 임시로(D33), API 클라이언트는 손으로(ADR 0022), 포맷은 swift-format(D35).

## 폴더 구조

```
ios/
├── CLAUDE.md                 iOS 작업 규칙
├── Chaekmeokja.xcodeproj
├── Chaekmeokja/              앱 타깃
│   ├── App/                  진입점, 탭, 화면 이동
│   ├── Features/             화면별 폴더 (Library, Session, Review, Action ...)
│   │   └── Review/           ReviewView, ReviewModel(@Observable), 하위 뷰
│   └── Resources/            AccentColor, 에셋, 문구
└── Packages/
    ├── DesignSystem/         토큰(색·글자·간격·모양) + 컴포넌트 7종
    └── APIClient/            요청·응답 DTO(Codable), 에러 코드, 토큰 갱신
```

패키지를 나눈 이유는 ADR 0021, 화면 모델과 `APIClient` 프로토콜은 ADR 0020.

## 단계

| 단계 | 하는 일 | 서버 필요 | 끝났다는 기준 |
| --- | --- | --- | --- |
| I0 환경 | Xcode 설치와 iOS 26 시뮬레이터 런타임 추가(최소 버전에서 확인하려고, ADR 0019), 빈 프로젝트와 패키지 2개, swift-format 설정, 시뮬레이터에서 실행 | 아니요 | 빈 앱이 시뮬레이터에 뜬다 |
| I1 디자인 시스템 | `tokens.json` → 색·글자·간격 코드, 컴포넌트 7종(Button, SentenceCard, SelectRow, PhotoCell, ProgressBanner, ActionCard, WarningCard). 컴포넌트마다 `#Preview`(라이트·다크·대비 증가·큰 글자) | 아니요 | 컴포넌트 미리 보기가 시안과 맞고, `design-system.md` "확인 체크리스트" 통과 |
| I2 앱 뼈대 | 탭 3개(문장, 해보기 탭은 "준비 중", D29), 화면 이동, `APIClient` 프로토콜과 가짜 구현, S03 서재를 가짜 데이터로 | 아니요 | 서재가 시안(`S03-library`)처럼 보이고 빈 상태·로딩·에러가 있다 |
| I3 로그인·서재 연결 | 토큰 저장(키체인), 갱신, `GET /library`, 책 고르기 시트(`GET /books`), S04 책 추가(`POST /books`), `POST /sessions`. 로그인은 애플 버튼 하나만 임시로(D33). 애플 로그인은 유료 개발자 계정이 필요해 I3 전에 가입한다(D28) | 구현 순서 1 auth, 3 library, 4 session-capture의 SES | 실제 서버로 로그인하고 세션을 연다 |
| I4 독서 중·촬영 | S05 타이머, S06 카메라와 흐림 검사, presigned URL 업로드, 오프라인 보관과 재시도 | 구현 순서 4 session-capture의 CAP | 실기기에서 찍은 사진이 서버 작업 큐에 들어간다 |
| I5 되짚어 보기 | S08 6가지 상태, 진행 표시, 합치기·나누기, 직접 입력 시트, 완료 | 구현 순서 5 review | REV 완료 기준이 앱에서 재현된다 |
| I6 해보기·요약 | S10 제안 고르기·다시 제안, S11 완료 요약(알림 묻기 ACT-06 없이, D30) | 구현 순서 6 action | 세션 한 바퀴가 처음부터 끝까지 돈다 |
| 이후 | S01 로그인과 약관(TestFlight 전에, D33), S19, S12~S18, 다른 소셜 로그인, 푸시·복습 카드와 ACT-06 | 각 API | 화면마다 |

- 단계는 일의 묶음이고, 브랜치와 PR은 `docs/dev/git.md`대로 기능 ID 하나씩이다. 기능 ID가 없는 I0~I2는 단계 하나가 PR 하나. 커밋 모듈 이름은 `ios`, 예: `feat(ios): 디자인 시스템 컴포넌트 7종`.
- I4의 업로드 큐(오프라인 보관, 재시도, 앱이 꺼졌다 켜졌을 때 이어 올리기)는 **사람이 설계하는 영역**이다(D31). I4를 시작하기 전에 설계 질문과 선택지를 먼저 보고, 정한 것은 ADR로 남긴다.

## 확인 방법

- **컴포넌트**: `#Preview`로 상태별 모습을 띄운다. 시뮬레이터 스크린샷을 시안 PNG와 나란히 비교한다(Claude가 직접 찍어 비교할 수 있다).
- **화면 모델**: 분기(빈 상태, 에러 코드별 안내, 선택·합치기·나누기)를 테스트한다. 테스트 규칙은 `ios/CLAUDE.md` "정한 것".
- **화면**: 단계 끝마다 `design-system.md` "확인 체크리스트"를 돌리고, VoiceOver로도 읽어 본다.
- **시뮬레이터로 안 되는 것**: 카메라. 개발 중엔 사진 앨범에서 고르기로 대신하고, I4 끝에 실기기로 확인한다.

## Swift 배우는 방법

처음엔 개념 네 개면 된다. Java·Spring에 빗대면 이렇다.

| Swift | 비슷한 것 | 쓰는 곳 |
| --- | --- | --- |
| `struct ... : View`, `body` | 템플릿 + 값 객체. 상태가 바뀌면 다시 그린다 | 모든 화면과 컴포넌트 |
| `@State`, `@Observable` | 화면 하나의 지역 상태 / 상태를 가진 빈 | 화면 모델 |
| `async`/`await`, `Task` | `CompletableFuture`를 순서대로 읽히게 쓴 것 | API 호출, 업로드 |
| `Codable` | Jackson으로 직렬화하는 DTO | `APIClient` 요청·응답 |

- 단계마다 PR 설명에 "처음 나온 Swift 개념"과 "다른 선택지"를 적는다.
- 직접 짜 볼 곳: I1의 컴포넌트 한두 개(예: PhotoCell)를 직접 짜고 리뷰받는다. 작은 것부터 손에 익힌다.

## 위험과 대응

| 위험 | 대응 |
| --- | --- |
| iOS 일정이 백엔드를 밀어낸다 | 범위를 핵심 루프로 묶고(D22), I3 이후는 서버 API가 생긴 순서대로만(D23) |
| 시안이 그린 건 한 상태뿐 | 빈 상태·로딩·에러는 기능 명세 완료 기준으로 만든다(`design/README.md` 원칙) |
| Liquid Glass API를 Claude가 틀리게 쓴다 | 새 API는 Apple 문서를 확인하고, 시뮬레이터에서 직접 보고 넘어간다 |
| 소셜 로그인 SDK가 무겁다 | 다른 공급자는 1차 뒤(D25) |
