# Plan: 개인정보 처리방침·이용약관·지원 페이지 (AUTH-05 다시 적기, LEGAL-01~04)

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- 동의 화면 AI 줄 "보기"는 `model.openPrivacy`(`PrivacyURL`)를 연다. `AppLinks.url(forInfoKey:in:)`가 Info.plist 주소를 읽는다. 주소 값은 #361에서 `jeongseonghun.com/chaekmeokja/…`로 바뀌었다.
- 페이지 초안 `docs/legal/{privacy,terms,support}.md`는 docs 층에 있다. 워커 기본 분석기는 `config.py`의 `WORKER_ANALYZER` 기본값 `RuleFirstAnalyzer`.
- 먼저 머지할 PR 없음. spec의 "고칠 머지된 테스트"(V16 이름·주석)는 판정이 반대가 되지 않아 스택 뒤 폴더 없는 PR로 한다(report.md Assumptions).

## Shape

- `AppLinks.url(_ base: URL, fragment: String) -> URL`: `URLComponents`로 조각을 바꿔 붙인다(이미 있는 조각은 갈아 끼움).
- `AppLinks.privacyAIURL(in bundle: Bundle = .main) -> URL?`: `PrivacyURL`이 없으면 nil, 있으면 조각 `ai`.
- `AgreementModel.openAIProcessing()`: `AppLinks.privacyAIURL()`을 `urlOpener.open`. `AgreementView` AI 줄이 이것을 부른다.
- 테스트 도우미: `ios/ChaekmeokjaTests`에서 `#filePath`로 저장소 루트를 찾아 `docs/legal/*.md`를 읽는 함수와, `### ` 소절마다 필수 항목 줄이 다 있는지 보는 함수.

## Verify

- 단위 1·2: `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트(`-derivedDataPath build/DerivedData`, `timeout 1800`)
- 단위 2: `cd worker && uv run ruff check . && uv run ruff format --check . && uv run pytest`

## Units

### 1. AI 줄 "보기"가 처리방침 AI 절을 연다
- Branch: ai-anchor
- Depends on: none
- Done when: AUTH-05
- Tests: V1, V2, V3
- Touches: iOS 앱 App(링크), Features/Agreement(모델, 뷰)
- Risk: none
- Size: S

### 2. 페이지 글과 앱·워커 동작이 맞는지 검사한다
- Branch: legal-page-checks
- Depends on: 1
- Done when: LEGAL-01, LEGAL-02, LEGAL-03
- Tests: V4, V5, V6, V7, V8
- Touches: iOS 앱 테스트(문서 읽기), 워커 테스트(설정 기본값), docs(`work/README.md` ID 영역, `README.md` 지도, `common/screens.md` 시안 표)
- Risk: 데이터노출(처리방침이 실제 보내는 것과 어긋남)
- Size: S

## App-only

- LEGAL-04: 개인 사이트 저장소에 세 페이지 올리기, 세 주소 200과 `#ai` 이동, 모바일 표 확인(spec "사이트에 올리기"). SEO-89 뒤
- 시뮬레이터에서 AI 줄 "보기" → Safari가 AI 절에서 열림

## Rejected

- 단위 하나로 합치기: 1은 앱 동작이 바뀌고 2는 글 검사뿐이라 리뷰 초점이 다르다.
- Info.plist 키 `PrivacyAIURL`: spec Decisions대로 버림.

## Deferred

- V16 이름·주석 고치기: 스택 머지 뒤 폴더 없는 PR
- 사이트 저장소 PR, 시행일 값: spec Deferred
