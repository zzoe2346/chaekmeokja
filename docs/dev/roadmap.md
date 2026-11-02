# 개발 순서와 진행 상황

## 구현하는 방법 (2026-10-30)

| 단계 | 시키는 법 |
| --- | --- |
| 0단계 뼈대 (한 번) | 새 세션에서 "`docs/dev/roadmap.md`의 0단계대로 진행해줘. 먼저 계획부터 보여줘." 기능 ID가 없는 기반 공사라 아래 체크리스트로 진행해요 |
| 기능 문서마다 | ① `/spec-tests <기능 문서>` → ② 사람이 인수 테스트 PR을 검토해 머지 → ③ `/build-stage <기능 문서>`(편집을 묻지 않는 모드, 예: `claude --permission-mode acceptEdits`) → ④ 머지 대기 목록을 보고 사람이 깊이에 맞게 확인해 머지("직접 읽기"는 설명 확인 뒤). 기능 문서마다 새 세션을 여는 게 좋아요 |

모두 로컬(Docker 켠 상태)에서 해요. 테스트와 실행 확인에 Docker가 필요해요.

## 0단계: 뼈대

브랜치 `chore/skeleton`. 계획을 먼저 보여 주고 승인받은 뒤 구현한다.

1. `server/`에 Spring Boot 4.1.x 프로젝트 (Java 21, Gradle Kotlin DSL, ADR 0009). 시작 전에 4.1 릴리스 노트를 확인하고, `server/CLAUDE.md` "Spring Boot 4 주의"를 따른다
   - 의존성: webmvc, validation, data-jpa, postgresql, flyway, actuator, security(지금은 전부 허용), testcontainers-postgresql(Testcontainers 2), junit, assertj (Boot 4의 기술별 starter 이름으로)
   - 모듈 경계 검사(ADR 0008): Spring Modulith 2.1.x(core, test, docs), ArchUnit
   - 패키지 루트 `com.chaekmeokja`, `server/CLAUDE.md`의 기능별 패키지 중 `common`만 실제로 만든다
2. 루트에 `docker-compose.yml`: `pgvector/pgvector:pg16`, S3 호환 저장소(SeaweedFS, ADR 0018. MinIO는 이미지가 더 나오지 않음). `.env.example` 포함
3. Flyway `V1__init.sql`: `CREATE EXTENSION IF NOT EXISTS vector;`와 `users` 테이블만. 나머지 테이블은 각 기능 작업 때 추가한다
4. `common` 모듈
   - `ErrorCode` enum: docs/dev/api/conventions.md의 "에러 코드" 표 전체를 옮긴다(HTTP 상태, code, 기본 message)
   - `BusinessException`, 전역 예외 처리기 → `{ code, message, details }` 응답, `X-Request-Id` 헤더
   - 공개 ID 생성기(접두어 + 임의 문자열)
   - `chaekmeokja.policies.*` 설정 바인딩(`@ConfigurationProperties`): 문서 "GET /app-config"의 policies 값 전부
5. `GET /app-config` 엔드포인트(인증 없음) — 설정 값을 그대로 내려준다
6. 모듈 경계 검사 (ADR 0008)
   - `common/package-info.java`에 `@ApplicationModule(type = Type.OPEN)` (공용 모듈이라 하위 패키지까지 공개)
   - `ModularityTest`: `ApplicationModules.of(...).verify()`와 `Documenter`로 모듈 관계도 생성
   - `ArchitectureRulesTest`: domain은 infra를 모른다, api는 Repository를 직접 쓰지 않는다, 엔티티에 public setter 없음, `common`은 다른 기능 모듈을 참조하지 않는다, `acceptance` 테스트는 `acceptance.support` 밖의 서버 클래스를 import하지 않는다. 인수 테스트 규칙 셋(끝까지 가는 단언 하나 이상, `@DisplayName` 필수, 건너뛰기 금지)도 여기서 본다(바이트코드로 보는 편이 정확해서)
   - 둘 다 `./gradlew test`에 포함
7. 테스트
   - Testcontainers로 컨텍스트가 뜨고 Flyway가 적용되는 통합 테스트
   - 없는 경로 → 404 `NOT_FOUND` 형식 확인
   - `/app-config`가 정책 값을 돌려주는지

8. `.github/workflows/server-ci.yml`: PR과 `main` 푸시에서 `server/` 변경이 있으면 JDK 21로 `./gradlew test`를 돌린다(Testcontainers가 GitHub Actions의 Docker로 동작하는지 확인)
   - 기본 `./gradlew test`는 `@Tag("pending")`을 뺀다. pending만 돌리는 방법(예: `-PincludePending`)도 둔다
   - "인수 테스트 불변" 검사: PR에서 `src/test/java/com/chaekmeokja/acceptance/` 아래 변경이 `@Tag("pending")` 삭제뿐인지 확인하고, 아니면 실패. PR에 `tests-approved` 라벨이 있으면 통과
   - "검토표" 검사(`acceptance/<기능>/`이 바뀐 PR만): 기능 문서의 기능 ID가 모두 `REVIEW.md` 대조표나 "앱 확인 대상"에 있는지, 대조표의 테스트 클래스가 실제로 있는지, `@DisplayName`의 ID가 대조표에 있는지, 테스트에 쓴 에러 `code` 값이 `conventions.md` 에러 코드 표에 있는지. 하나라도 아니면 실패
   - "pending은 모두 실패" 검사(인수 테스트 내용이 바뀐 PR, 곧 `/spec-tests` PR): `-PincludePending`으로 그 기능의 pending 테스트를 돌려 통과하거나 건너뛴 테스트가 있으면 실패. 구현 없이 통과하는 테스트는 아무것도 확인하지 않는다. 태그만 뗀 구현 PR에서는 돌리지 않는다(남은 pending이 우연히 통과해도 그 PR의 잘못이 아니라서)
   - `tests-approved` 라벨은 새 커밋이 올라오면 CI가 뗀다. 사람이 본 커밋에만 효력이 있다
9. 인수 테스트 지원 코드 `acceptance/support/`: Testcontainers DB로 서버를 띄우고, 테스트 사용자로 HTTP 요청을 보내는 짧은 도우미. 인증이 없는 지금은 틀만 둔다
10. 머지 뒤 GitHub 설정(사람이 함): `main` 브랜치 보호, 필수 검사(`server-ci`의 `changes`, `server-test`, `acceptance-lock`, `review-sheet`, `pending-fail`), "Automatically delete head branches". "Allow auto-merge"는 켜지 않는다(자동 머지를 여는 조건은 `git.md` "리뷰 깊이", ADR 0015)

**완료 조건**

- `docker compose up -d` 후 `./gradlew test` 통과
- README의 로컬 실행 방법이 실제로 동작
- PR에서 CI가 초록색

## 구현 순서

기능 문서 단위로, 위에서부터. "시작 전에"가 끝나지 않은 기능은 `/build-stage`가 멈추거나 그 기능 ID를 건너뛴다.

| 순서 | 기능 문서 | 범위 메모 | 시작 전에 |
| --- | --- | --- | --- |
| 1 | `auth` | AUTH-01·02·04와 `GET /me`, `POST /me/agreements`. 공급자 토큰 검증은 `ProviderTokenVerifier` 인터페이스로 감싸고, 애플(서명 검증 + 코드 교환·저장)만 실제로, 카카오·구글·네이버는 틀만. AUTH-03(계정 연결)은 두 번째 공급자를 붙일 때. 실제 키는 `.env.example`에 이름만 | 0단계 |
| 2 | `settings` | 나머지 SET(`PATCH /me/settings`, `DELETE /me`, 기기 등록) | |
| 3 | `library` | LIB. 커서 페이지네이션 공통 도구(`?cursor&limit`, 최대 50)를 여기서 만든다. `GET /library`의 다른 기능 값(`openSession`, `pending`, `todayReview`, `recentHighlights`)은 그 기능 때 채우고, 해당 인수 테스트도 그때 pending을 뗀다 | |
| 4 | `session-capture` | SES 먼저(세션 시작·끝·자동 종료). CAP(사진 등록·업로드·작업 큐)는 그다음 | CAP 전에 ADR 0011·0012 채택 |
| 5 | `review` | 워커 결과(페이지 문장, 표시)는 인수 테스트 지원 코드로 흉내 낸다 | ADR 0013 채택 |
| 6 | `action` | 해보기 제안·저장·목록 | ADR 0014 채택 |
| 7 | `highlights` | MY-04 비슷한 문장과 임베딩은 개인화 때 | 임베딩 모델(D21)은 MY-04 전에 |
| 8 | `reminder` | 오늘의 복습, 푸시 | |

워커(Python)는 별도 트랙이다. OCR 비교와 영역→문장 규칙(아래 "다음 단계")을 먼저 하고, ADR 0011·0012가 채택되면 큐 연동을 만든다.

## 전체 일정

8단계로 진행하며 전체 5\~7주를 목표로 합니다. 3\~4번까지 끝나면 이력서에 쓸 수 있으니, 그 시점에 프로젝트를 공개하고 지원과 병행합니다.

1. **핵심 검증 (3\~5일)**: 책 사진 20\~30장으로 형광펜·밑줄 구간 추출이 되는지 스크립트로 실험합니다. 가장 큰 불확실성이라 제일 먼저 합니다.
2. **설계 문서 (2\~3일)**: 요구사항, ERD, 아키텍처 그림, API 명세를 작성합니다. 이것도 포트폴리오 산출물입니다.
3. **백엔드 핵심 (1.5\~2주)**: 인증, 업로드 API, 비동기 처리 파이프라인, DB, 테스트 코드를 만듭니다.
4. **LLM 레이어 (1주)**: 핵심 문장 추천, 해보기 제안, 사용자가 누를 때만 하는 AI 오타 교정(MY-05)을 붙이고 평가셋과 비교 기록을 시작합니다. 태깅은 MVP에서 뺐습니다.
5. **개인화 (1주)**: 임베딩 기반 유사 문장 추천과 복습 문장 선정 로직을 넣습니다.
6. **배포·운영 (3\~5일)**: Docker, CI/CD, 모니터링, 부하 테스트를 갖춥니다.
7. **iOS 앱**: 1차로 핵심 루프(S03, S05, S06, S08, S10, S11)와 S04 책 추가를 디자인 시스템과 시안대로 만들고, 나머지 화면은 그 뒤에 하나씩 붙입니다(결정 D22). 디자인 시스템과 앱 뼈대는 지금부터 백엔드와 병행합니다(D23). 단계와 확인 방법은 [`ios-plan.md`](ios-plan.md).
8. **(MVP 밖) 마케팅 자동화**: 주간 하이라이트 카드로 SNS 게시글 초안을 만드는 스케줄러는 다음 버전 후보로 둔다. SNS 공유는 MVP에서 하지 않기로 했고(`product/concept.md`), 사용자가 남긴 문장은 책 본문이라 게시하려면 저작권과 사용자 동의를 먼저 정해야 한다.


## 다음 단계

기획(컨셉, 화면 목록·시안, 기능 명세·정책, 성공 지표)과 설계 문서(API 명세, ERD, 아키텍처)를 마쳤고, 디자인 시스템과 화면 시안도 저장소로 옮겼습니다(2026-10-30). 이제 개발 단계이며, 아래 남은 항목은 개발하며 진행합니다.

- [x] 형광펜·밑줄 사진 확보
- [x] 사용자 플로우, 아키텍처, ERD 초안
- [x] 컨셉, 화면 목록, 디자인 시스템
- [x] 사진 6장으로 형광펜·밑줄 1차 검증
- [x] 기획 마무리: 화면 시안, 기능 명세·정책서, 성공 지표
- [x] 설계 문서: API 명세(`dev/api/`), ERD(`dev/data-model.md`), 이벤트 정의
- [x] 디자인 시스템·화면 시안을 저장소로 옮김(`docs/design/`, 2026-10-30)
- [ ] (개발 단계) 칠해진 영역을 문장으로 바꾸는 규칙 정하기
- [ ] (개발 단계) 한국어 OCR 후보 비교: Apple Vision, CLOVA OCR 등을 같은 사진으로. 앱이 기기 OCR 결과(clientOcr)를 함께 보내는 하이브리드 실험 포함(API 명세 열린 질문)
- [ ] (개발 단계) 밑줄의 LLM 보조 판별 실험과 비용·정확도 비교
