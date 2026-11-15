# Spec: 개인정보 처리방침·이용약관·지원 페이지 (AUTH-05 다시 적기, LEGAL-01~04)

intent: [intent.md](intent.md) · previous: 2026-11-13-user-ai-consent (AUTH-05 동의 화면)
depends: none
roadmap: none
linear: SEO-76
screens: `v2-Agreement` (화면 모양은 그대로. AI 줄 "보기"가 여는 주소만 바뀐다)

이 문서와 `docs/legal/`의 페이지 글은 법률 자문이 아니다. 개인정보보호법 조항은 2026-11-14에 사람과 정한 해석(SEO-77)을 따른다.

## Design

### AUTH-05 (다시 적음)

`2026-11-13-user-ai-consent`의 AUTH-05 완료 기준(intent 21행)과 Outcome(intent 13행), spec 73행의 AI 줄 문구, V17(154행)의 문구 줄을 아래가 대신한다. 머지된 폴더는 고치지 않는다. 서버 쪽(버전 기록, 422)은 그대로다.

| ID | 사용자 스토리 | 완료 기준 |
| --- | --- | --- |
| AUTH-05 | 사용자는 문장이 외부 AI로 가기 전에 보내는 것과 목적을 보고 따로 동의하고, 업체 이름은 처리방침의 AI 절에서 본다 | AI 처리 줄 설명은 "사진에서 뽑은 문장을 외부 AI 서비스로 보내 추천 문장, 연관 문장, 해보기를 만들어요"이고 업체 이름이 없다(PR #359). AI 줄 "보기"는 `PrivacyURL`에 조각 `#ai`를 붙인 주소를 연다. 처리방침 줄 "보기"와 설정의 처리방침은 `PrivacyURL` 그대로다. `POST /me/agreements`의 `aiProcessingVersion` 검사는 그대로다 |

### iOS

- `AgreementModel.openAIProcessing()`: `AppLinks.url(forInfoKey: "PrivacyURL")`에 조각 `ai`를 붙여 `urlOpener.open`. `PrivacyURL`이 없으면 아무것도 하지 않는다(지금 `openPrivacy()`와 같음).
  - 조각은 `URLComponents`로 붙인다. 문자열 더하기로 하면 `PrivacyURL`에 이미 조각이 있을 때 `##`가 된다.
- `AgreementView`: AI 줄의 `viewButton(action: model.openPrivacy)`를 `model.openAIProcessing`으로. 처리방침 줄은 그대로.
- `openPrivacy()`의 주석("AI 처리 줄의 "보기"도 여기로 온다")을 지운다.
- 주소 값(`project.pbxproj`의 `PRIVACY_URL` 등)은 #361 그대로다. 고치지 않는다.

### 페이지 원본 (`docs/legal/`)

| 파일 | 사이트 주소 | 내용 |
| --- | --- | --- |
| `privacy.md` | `https://jeongseonghun.com/chaekmeokja/privacy` | 아래 "처리방침 목차" |
| `terms.md` | `https://jeongseonghun.com/chaekmeokja/terms` | 서비스 내용, 계정, 이용자의 의무와 금지 행위, 내 문장과 사진의 권리, AI 결과의 한계, 서비스 변경·중단, 책임 한계, 약관 변경, 문의 |
| `support.md` | `https://jeongseonghun.com/chaekmeokja/support` | 문의 이메일, 자주 묻는 것(계정 지우기, AI 처리, 사진 보관, 문장 고치기), 처리방침·약관 링크 |

- 머리에 `시행일`과 "법률 자문이 아님" 줄. 시행일은 사이트에 올리는 날로 바꾼다(자리 값 `YYYY-MM-DD`).
- 연락처: 보호책임자 "책먹자 운영자", `chaekmeokja@gmail.com`. 세 파일이 같은 값을 쓴다.
- AI 절 앞에 `<a id="ai"></a>` 한 줄을 둔다. Markdown 변환기마다 제목 id 규칙이 달라 제목에 기대지 않는다. 사이트는 이 줄을 그대로 HTML로 내야 한다(LEGAL-04).

### 처리방침 목차

1. 모으는 개인정보와 목적 (표: 항목, 언제, 목적)
   - 애플 로그인 식별자, 애플이 주는 이메일(가린 주소일 수 있음): 가입할 때, 로그인과 계정 구분
   - 책 정보(제목, 저자, 표지), 책 사진, 사진에서 뽑은 문장과 고친 문장, 남긴 해보기, 복습 기록: 쓸 때, 서비스 제공
   - 알림 설정, 시간대, 기기 푸시 토큰, 앱 버전: 설정·알림을 켤 때, 복습 알림
   - 이용 기록(화면 이벤트, 문장 본문 없음), 계정 삭제 사유(선택): 서비스 개선
   - 만 14세 미만은 가입하지 않는다(AUTH-04 나이 확인)
2. 보유 기간과 파기
   - 원본 사진: 계정이 있는 동안. 책을 지우면 그 책의 사진도, 다시 찍으면 바뀐 사진도 지운다(P-DATA-02, `2026-11-04-book-library`).
   - 그 밖의 데이터: 계정이 있는 동안. 사용자가 지운 문장·해보기는 바로 보이지 않게 한다.
   - 계정을 지우면 바로 로그인이 끊기고, 7일 안에 모든 데이터를 완전히 지운다(P-DATA-01, `chaekmeokja.policies.account-purge-within=7d`).
   - 법이 따로 보관하라고 하는 항목은 없다.
3. 처리위탁과 국외 이전 (`#ai`) — 아래 "AI 절"
4. 제3자 제공: 하지 않는다. 처리위탁(3)만 있다.
5. 이용자의 권리와 행사 방법: 앱에서 문장 고치기·지우기(MY), 알림 끄기(SET), 계정 지우기(SET-05). 그 밖의 열람·정정·삭제·처리정지 요구는 이메일로 하고 10일 안에 답한다.
6. 안전성 확보 조치: 전송 구간 HTTPS, 접근 토큰, 로그에 문장 본문·토큰·이메일을 남기지 않음(루트 `CLAUDE.md`), 사진은 앱 전용 폴더(P-CAP-05).
7. 개인정보 보호책임자: 책먹자 운영자, `chaekmeokja@gmail.com`. 침해 신고 기관(개인정보침해신고센터 118, 개인정보분쟁조정위원회 1833-6972).
8. 처리방침 변경: 바꾸면 이 페이지에 시행일과 함께 알린다.

### AI 절 (28조의8② 항목)

받는 곳마다 한 표. 모두 "서비스 제공을 위한 처리위탁(28조의8①3호)"이고 별도 동의는 받지 않는다. 동의 화면의 AI 처리 체크는 App Store 심사 지침 5.1.2(i)를 위한 것이라고 적는다.

| 항목 | Anthropic | Voyage AI | Apple(APNs) |
| --- | --- | --- | --- |
| 받는 자 | Anthropic PBC | Voyage AI Innovations, Inc. (2025년 MongoDB 인수) | Apple Inc. |
| 연락처 | 처리방침 링크(anthropic.com/legal/privacy) | legal@voyageai.com (FAQ에 적힌 주소) | 처리방침 링크(apple.com/legal/privacy) |
| 나라 | 미국(저장). 처리는 미국, 유럽, 아시아, 호주에서 될 수 있음 | 미국(약관의 준거법 캘리포니아. 처리 위치는 공식 문서에 없음) | 미국 |
| 보내는 것 | 사진에서 뽑은 문장 글자, 고칠 문장과 앞뒤 문장, 이미 남긴 해보기 글 | 문장 글자(고친 글이 있으면 그것) | 기기 푸시 토큰, 알림 문장 앞부분(미리보기 숨김이면 보내지 않음) |
| 보내지 않는 것 | 사진 파일, 이메일, 이름, 사용자 ID, 책 제목 | 같음 | 이메일, 이름 |
| 목적 | 추천 문장 고르기, 오타 고치기, 해보기 제안 | 연관 있는 문장 찾기(임베딩) | 오늘의 복습 알림 |
| 시기·방법 | 사진을 분석할 때, 문장을 고칠 때, 해보기를 만들 때. HTTPS로 API 호출 | 문장을 저장할 때. HTTPS로 API 호출 | 복습 시각에 하루 한 번. HTTPS(HTTP/2) |
| 보유 기간 | 30일 안에 삭제. 이용 정책 위반으로 표시되면 최대 2년. 학습에 쓰지 않음 | 처리 직후 삭제, 학습에 쓰지 않음(opt-out, SEO-89) | 기기가 꺼져 있으면 최대 30일, 앱마다 최근 1건 |
| 거부 방법과 결과 | AI 처리에 동의하지 않으면 가입할 수 없다(AI 없이 쓰는 길은 아직 없음). 철회는 계정 지우기나 이메일 | 같음 | 설정에서 알림을 끄거나 미리보기를 숨긴다. 알림이 오지 않을 뿐 다른 기능은 그대로 |

- 출처(2026-11-14 확인): Anthropic [보관 기간](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data), [학습](https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training), [서버 위치](https://privacy.claude.com/en/articles/7996890-where-are-your-servers-located-do-you-host-your-models-on-eu-servers), [Commercial Terms](https://www.anthropic.com/legal/commercial-terms). Voyage AI [ToS](https://www.voyageai.com/tos), [Privacy](https://www.voyageai.com/privacy), [FAQ](https://docs.voyageai.com/docs/faq). Apple [APNs](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns).
- 영어 요약 3~4줄을 AI 절 끝에 둔다(`Summary in English`): 보내는 것, 받는 곳 셋과 나라, 보관·학습, 거부 방법.
- 호스팅·객체 저장소 업체는 SEO-42에서 정한 뒤 이 표에 열을 더한다.

### 사이트에 올리기 (LEGAL-04)

- 개인 사이트 저장소: 로컬 `/Users/jeongseonghun/repo/jeongseonghun.com` (Next.js Pages Router, JavaScript, CSS Modules). 그 저장소의 `AGENTS.md`, `CONTRIBUTING.md`를 따른다.
- 그 저장소의 `docs/`는 `/docs/...` 경로로만 나가므로 쓰지 않는다. 경로 `/chaekmeokja/<이름>`은 `pages/chaekmeokja/[page].js` 하나가 만든다(정적 경로 셋: `privacy`, `terms`, `support`).
- 글은 그 저장소 `content/chaekmeokja/<이름>.md`에 이 저장소 `docs/legal/<이름>.md`를 그대로 복사한다. 고치는 곳은 늘 이 저장소이고, 그 저장소에서는 글을 고치지 않는다.
- 페이지는 `components/seo.js`의 `Seo`로 제목·설명·`path`를 넣는다. 검색에 노출하고 `scripts/generate-feeds.mjs`의 sitemap 목록에 더한다.
- 확인: `npm run check`, `npm run build`, 세 주소가 200이고 내용이 보임, `/chaekmeokja/privacy#ai`가 AI 절로 내려감, 모바일 폭에서 표가 잘리지 않음(가로 스크롤).
- **공개 조건**: SEO-89(Voyage opt-out)가 끝나기 전에는 올리지 않는다. 처리방침이 "학습에 쓰지 않음"이라고 하기 때문이다. SEO-90(7일 완전 삭제 구현)은 App Store 제출 전에 끝나야 한다.
- 그 저장소 PR은 이 폴더 스택이 머지된 뒤 사람이 위치를 확인하고 따로 연다. 2026-11-14에 그 저장소의 `claude/archive-dev-only` 브랜치에 커밋하지 않은 변경(`AGENTS.md`)이 있었다. 덮어쓰지 않는다.

### 같이 고칠 문서

- `docs/work/README.md` "기능 ID 읽는 법": 영역에 `LEGAL(처리방침·약관·지원 페이지 글)`.
- `docs/README.md` 지도: `legal/` 줄(사이트에 올리는 페이지 원본).
- `docs/common/screens.md` 시안 표 `v2-Agreement` 동작 기준에 이 폴더를 더한다(AUTH-05).

## Decisions

<!-- 읽음: 2026-11-13-user-ai-consent intent·spec·report (AUTH-05 원본), 2026-11-09-ios-settings spec (설정 링크), 2026-11-04-user-settings spec (P-DATA-01), 2026-11-04-book-library spec (P-DATA-02), ADR 0025·0026 (받는 곳), worker analysis/llm.py·analyzers.py, server AnthropicActionSuggester·AnthropicTextCorrector·ReviewPusher (실제로 보내는 필드), AgreementModel·AgreementView·URLOpening, AgreementFourChecksTests V16·SourceTests V17 (고칠 머지된 테스트 찾기), data-model.md (모으는 항목), jeongseonghun.com AGENTS.md·CONTRIBUTING.md (사이트 규칙) -->
- 페이지 원본은 이 저장소 `docs/legal/`, 개인 사이트는 복사본. 버린 것: 원본을 사이트 저장소에(보내는 필드가 바뀌는 PR에서 함께 고칠 수 없음). (사람과 정함 2026-11-14)
- 처리방침은 "계정 삭제 뒤 7일 안에 완전 삭제"라고 쓰고, 구현은 SEO-90이 한다. 버린 것: 이 폴더에서 구현(서버 여러 모듈로 커짐), 지금 동작에 맞춘 글(출시 전에 고칠 글을 쓰게 됨). (사람과 정함 2026-11-14)
- Voyage는 출시 전에 opt-out하고(SEO-89) 처리방침에 "처리 직후 삭제, 학습에 쓰지 않음"이라고 쓴다. 버린 것: opt-out 없이 학습 사용을 적기. (위험: 유료·상용, 사람과 정함 2026-11-14. opt-out에 결제 수단 등록이 필요)
- Anthropic 처리 위치는 기본값(전 세계 라우팅) 그대로, 처리방침에 나라 넷을 적는다. 버린 것: `inference_geo: "us"`(요금 1.1배, 서버·워커 호출 코드 변경). (위험: 유료·상용, 사람과 정함 2026-11-14)
- 보호책임자는 "책먹자 운영자", 연락처 `chaekmeokja@gmail.com`. 시행령 31조의 "성명 또는 부서 이름". (사람과 정함 2026-11-14)
- AI 줄 "보기"는 `PrivacyURL#ai`. 심사관이 업체 이름을 바로 본다. 버린 것: 처리방침 첫 화면(업체 이름을 찾아 내려가야 함). (사람과 정함 2026-11-14)
- 조각은 앱 코드에서 붙인다. 버린 것: Info.plist 키 `PrivacyAIURL`(빌드 설정이 하나 늘고 `PRIVACY_URL`과 어긋날 수 있음).
- 처리방침에는 사진이 AI로 가지 않는다고 쓴다. 워커 기본 분석기 `RuleFirstAnalyzer`(ADR 0032)는 사진을 보내지 않는다. 실험용 `LlmPickAnalyzer`는 사진을 Anthropic으로 보내므로, 운영에서 `WORKER_ANALYZER`를 LlmPick으로 바꾸려면 처리방침 AI 절을 먼저 고친다. 기본값이 바뀌면 V7이 실패한다. (위험: 데이터노출, 묻지 않음)
- `privacy-version`·`terms-version`·`ai-processing-version`은 올리지 않는다. 출시 전이라 옛 글로 동의한 실제 사용자가 없다(SEO-84 댓글 2와 같은 이유). 출시 뒤 처리방침을 바꾸면 `privacy-version`을, 받는 곳이 늘면 `ai-processing-version`도 올린다.
- 페이지 글 검사는 iOS 테스트가 `docs/legal/*.md`를 읽어서 한다(`#filePath`로 저장소 루트를 찾음, 지금 소스 검사 테스트와 같은 방식). 앱이 여는 조각 `#ai`가 처리방침에 있는지가 앱과 페이지의 계약이라 iOS에 둔다. 버린 것: 새 스크립트 검사(`/ship`은 서버·iOS·워커 테스트만 Verify로 센다).
- 페이지 문장을 통째로 비교하지 않는다. 필수 항목(제목, 받는 자 이름, 연락처, 7일, 앵커)만 센다. 글을 다듬을 때 테스트를 고치지 않게.
- 이용약관은 짧게 둔다. 법적 필수가 아니다(SEO-76 표).
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/AgreementFourChecksTests.swift` "AUTH-05 V16 이용약관 \"보기\" → TermsURL / 처리방침 \"보기\" → PrivacyURL / AI 처리 \"보기\" → PrivacyURL. …" (새 동작: V1). 본문은 `openPrivacy()`만 불러 지금도 통과하지만, 이름과 주석 "AI 처리 보기(개인정보 처리방침을 연다)"가 새 동작과 반대를 말한다. AI 단계를 `openAIProcessing()` → `PrivacyURL#ai`로 바꾸고 이름을 맞춘다
- 고칠 테스트 아님: `AgreementFourChecksSourceTests` V17. `model.openPrivacy`를 세지 않는다
- Dependencies: none

## Verify

iOS 앱 테스트

- V1 (AUTH-05) `openAIProcessing()` → 연 주소 1개, `scheme`·`host`·`path`가 Info.plist `PrivacyURL`과 같고 `fragment` "ai" / 대조군: `openPrivacy()` → `PrivacyURL`과 같고 `fragment` nil / 두 번 모두 네 체크 값은 그대로(켜짐·꺼짐 섞은 상태)
- V2 (AUTH-05) `PrivacyURL`이 이미 조각을 가진 번들(`https://example.com/p#top`)에서 `openAIProcessing()` → `fragment` "ai", 주소에 `#`가 1개 / `PrivacyURL` 키가 없는 번들 → 연 주소 0개
- V3 (AUTH-05) `AgreementView.swift` 소스(주석 줄 뺌): `viewButton(action: model.openAIProcessing)` 1번, `viewButton(action: model.openPrivacy)` 1번, `.accessibilityLabel("AI 처리 보기")` 1번, "사진에서 뽑은 문장을 외부 AI 서비스로 보내 추천 문장, 연관 문장, 해보기를 만들어요" 1번 / "Anthropic", "Voyage" 각 0번 / 대조군: `AgreementModel.swift`에 `func openAIProcessing` 1번, `func openPrivacy` 1번
- V4 (LEGAL-01) `docs/legal/privacy.md`: `<a id="ai"></a>` 1번, 그 뒤 첫 `## ` 제목에 "국외 이전" / AI 절 안의 `### ` 소절 중 받는 자 "Anthropic PBC", "Voyage AI Innovations, Inc.", "Apple Inc.", "Cloudflare, Inc."(SEO-92에서 더함)가 든 소절 넷 각각에 28조의8② 항목 줄 "받는 자", "나라", "보내는 것", "목적", "시기·방법", "보유 기간", "거부 방법"이 모두 있음 / 대조군: 항목 하나("나라")를 뺀 소절 글 → 검사 함수가 거름 / "Summary in English" 1번 / 대조군: `terms.md`, `support.md`에 `id="ai"` 0번 (지금도 맞음: 페이지 초안을 문서 층에서 씀)
- V5 (LEGAL-01) `privacy.md`: "7일" 1번 이상, "계정이 있는 동안" 1번 이상, "책먹자 운영자" 1번 이상, `chaekmeokja@gmail.com` 1번 이상, "법률 자문" 1번, "시행일:" 1번, "10일" 1번 이상, "118" 1번 이상, "1833-6972" 1번 이상, "사진 파일" 1번 이상(보내지 않는 것) / 대조군: `terms.md`에 "10일" 0번 / 출처 도메인 `privacy.claude.com`, `voyageai.com`, `developer.apple.com`, `developers.cloudflare.com`(SEO-92) 각 1번 이상 (지금도 맞음: 페이지 초안을 문서 층에서 씀)
- V6 (LEGAL-02, LEGAL-03) `terms.md`: "시행일" 1번, "법률 자문" 1번, `chaekmeokja@gmail.com` 1번 이상 / `support.md`: `chaekmeokja@gmail.com` 1번 이상, `https://jeongseonghun.com/chaekmeokja/privacy` 1번 이상, `https://jeongseonghun.com/chaekmeokja/terms` 1번 이상 / 세 파일 모두 "시행일" 줄의 값이 `YYYY-MM-DD`(자리 값) 또는 `\d{4}-\d{2}-\d{2}` 꼴. 대조군: 값이 "2026-11"인 글 → 검사 함수가 거름 (지금도 맞음: 페이지 초안을 문서 층에서 씀. 대조군은 검사 함수의 단위 확인)
- V7 (LEGAL-01) 워커 테스트: `WORKER_ANALYZER`가 없거나 빈 문자열이면 분석기는 `RuleFirstAnalyzer` / 대조군: `LlmPickAnalyzer` 경로를 주면 그것 (지금도 맞음: ADR 0032 기본값)
- V8 (LEGAL-04) Info.plist `PrivacyURL`, `TermsURL`, `SupportURL`이 각각 `https://jeongseonghun.com/chaekmeokja/privacy`, `/terms`, `/support`이고 `support.md`의 두 링크와 같다 (지금도 맞음: #361)

사이트(테스트 아님, report.md Not tested로)

- 세 주소가 200이고 본문이 보임. `/chaekmeokja/privacy#ai`가 AI 절로 내려감. 모바일 폭에서 표가 가로로 스크롤됨
- 앱(시뮬레이터)에서 AI 줄 "보기" → Safari가 AI 절에서 열림

## Deferred

- 사이트 저장소 PR(`pages/chaekmeokja/[page].js`, `content/chaekmeokja/`): 이 스택 머지 뒤, SEO-89 뒤 공개
- 이 저장소 원본과 사이트 복사본이 같은지 기계로 보는 검사: 두 저장소라 지금은 사람이 복사한다. 자주 어긋나면 사이트 빌드가 이 저장소의 raw 파일을 받게 바꾼다
- 호스팅·객체 저장소 업체의 처리위탁·국외 이전 항목: SEO-42
- Anthropic `inference_geo: "us"`: 처리방침 나라 줄을 줄이고 싶을 때 다시 본다
- AI 없이 쓰는 길(동의 거부 시): 출시 뒤 후보(`2026-11-13-user-ai-consent` Deferred)
- 시행일 값: 사이트에 올리는 날 정한다
- 법률 검토
- verify-reviewer 지적 중 "Apple 표의 보내지 않는 것 줄에 사진 언급이 없는 대조군"은 받지 않음: 초안은 업체별 "보내지 않는 것" 줄 대신 AI 절 머리에 한 번 적는다(V5가 "사진 파일"을 셈)
