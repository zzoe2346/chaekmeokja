# Git 규칙

혼자 하는 프로젝트지만 PR과 커밋이 설계 기록이 되도록 최소한의 규칙을 둔다. Claude Code도 이 규칙을 따른다.

## 저장소

- 한 저장소(모노레포)에 `server/`(Spring Boot), `worker/`(Python), `ios/`(SwiftUI), `docs/`를 둔다. 기능 하나가 서버·iOS·문서를 함께 바꾸면 한 PR로 묶는다.
- GitHub 비공개 저장소. 공개로 바꿀 때는 비밀 값과 개인 데이터가 없는지 다시 확인한다.

## 브랜치

- `main`은 항상 빌드와 테스트가 통과하는 상태. 직접 푸시하지 않고 PR로만 머지한다(브랜치 보호 + CI 통과 필수).
- 작업 브랜치: `종류/이름`(예: `chore/skeleton`, `docs/decisions`). 작업 폴더의 스택 층은 `work/<폴더>/<층>`(예: `work/2026-12-10-reminder-30min/intent`, `…/spec`, `…/plan`, `…/tests`, `…/api`).
  - `feat/03-books-sessions`, `fix/session-auto-end`, `docs/no-middle-dot`, `chore/ci`
- 종류: `feat`(기능), `fix`(버그), `docs`(문서만), `chore`(설정·빌드·의존성), `refactor`(동작이 같은 구조 변경), `test`(테스트만)

## 커밋 메시지

한국어로 쓴다. 형식은 Conventional Commits에 기능 ID를 붙인다.

```
종류(모듈): 무엇을 했는지 (관련 ID)

- 왜 이렇게 했는지, 주의할 점 (필요할 때만)
```

- 모듈: `CLAUDE.md`의 패키지 이름(auth, book, session, photo, job, review, highlight, action, reminder, event, common) 또는 `worker`, `ios`, `docs`.
- 첫 줄은 50자 안팎, 끝에 마침표를 찍지 않는다. "~함", "~추가"처럼 짧게.
- 관련 기능·정책 ID(`SES-04`, `P-SES-02`)를 괄호에 넣는다. `git log --grep SES-04`로 기능의 변경 이력을 찾을 수 있다.

예:

```
feat(session): 시작 후 6시간 자동 종료 스케줄러 (SES-04, P-SES-02)
fix(review): 늦게 올라온 사진이 찍은 순서 자리에 들어가지 않던 문제 (REV-15)
docs(product): 화면 문구에서 중앙점 빼기
chore: GitHub Actions에 테스트 작업 추가
```

## PR

- 작업 폴더 하나는 스택 하나다(`gh stack`, ADR 0024). 먼저 `intent` → `spec` → `plan` 층을 올리고 사람이 아래부터 머지하면 채택과 승인이다(`/work`). plan이 `main`에 들어간 뒤 `tests` 층과 구현 층을 쌓는다(`/build-stage`). 층 하나는 한 문장으로 설명되는 관심사 하나이고, 테스트를 뺀 변경이 400줄을 넘지 않게 **plan에서** 나눈다.
- 폴더 없이 하는 것(문서 오타, 주석, CI·도구 손질, 의존성 패치 버전)은 `종류/이름` 브랜치로 바로 PR을 낸다.
- 설명은 `.github/pull_request_template.md`를 채운다. Claude Code에서는 `/pr`이 만든다.
- 머지는 **Squash merge**(`gh stack merge <PR> --yes --squash`, 그 PR과 아래 층 전부). PR 제목이 `main`의 커밋 메시지가 되므로 PR 제목도 위 커밋 형식으로 쓴다.
- 기획·API는 작업 폴더의 spec 층에서 먼저 바꾸고 머지한 뒤, 그 위에 코드를 쌓는다.
- 작업 범위 밖의 모듈이 바뀌었으면 이유를 PR에 적는다(`common/architecture.md` "모듈 경계").
- 머지한 뒤 `docs/dev/roadmap.md`의 진행 상황을 체크한다.

## 리뷰와 머지

AI가 짠 코드를 사람이 전부 읽지는 않는다. 사람은 **작업 폴더의 intent·spec·plan**, **관문 PR**, **위험 라벨이 붙은 층**만 보고, 나머지는 사람이 승인한 증명을 옮긴 인수 테스트와 CI가 확인한다. 머지는 모든 PR을 사람이 한다([ADR 0023](decisions/0023-review-by-stack-and-risk.md)).

- **관문**: 기준을 정하는 파일(CI, 검사 규칙, AI 작업 규칙, `risk.md`, 의존성, API 계약, 인수 테스트). 목록은 [`.github/gate-paths.txt`](../../.github/gate-paths.txt)이고 머지된 마이그레이션 수정도 관문이다. CI `gate-check`가 `main`의 목록과 워크플로로 판정해 `위험:관문`을 붙인다(이름을 바꾼 파일은 옛 경로도 본다). 사람은 코드 전부를 읽고 기준이 느슨해진 곳이 없는지 본다. 관문으로 보지 않는 것: 구현 PR이 인수 테스트에서 `@Tag("pending")`만 뗀 것(`acceptance-lock`이 확인한다), tests 층의 새 인수 테스트(`acceptance/<기능>/*Test.java`, 빈 어노테이션 없음. 사람은 plan의 증명을 이미 승인했다), 작업 브랜치가 계획에서 벗어나 고친 자기 폴더의 `plan.md`(reviewer가 본다).
- **관문 변경은 기능 코드와 다른 층으로, 아래에 둔다.** 예: 기능에 라이브러리가 필요하면 `build.gradle.kts`만 바꾼 층(`chore(deps): …`, 이유와 대안은 그 PR에)을 먼저 두고 기능 층을 그 위에 쌓는다. 공통 API 계약(`docs/common/conventions.md`)은 그 작업의 spec 층에서 고친다.
- **위험 라벨**: PR을 쓴 맥락이 없는 `reviewer`가 `main`의 [`risk.md`](risk.md) 기준으로 층마다 붙인다. 위험한 줄에는 질문과 답을 인라인 코멘트로 달고, 나머지 파일은 "안 봐도 될 곳"에 지켜 주는 테스트와 함께 적는다. 사람은 짚은 줄에서 AI의 답이 맞는지 본다.
- **라벨 없는 층**은 `gate-check`를 포함한 CI 필수 검사가 통과하고 `reviewer`의 "높음" 지적이 없으면 읽지 않고 머지해도 무방하다.
- **증명이 명세다.** 사람은 구현 전에 플랜 모드에서 `plan.md`의 증명(어떤 테스트가 어느 기능 ID의 무엇을 확인하나, 모양은 자유)을 승인한다. AI가 테스트와 구현을 둘 다 쓰면 틀린 테스트에 구현이 맞춰질 수 있어서, 무엇을 확인할지를 사람이 먼저 확정한다. AI는 빌드 스택의 맨 아래 `tests` 층에서 그 증명을 HTTP 수준 인수 테스트로 옮긴다.
- **테스트 코드는 기계와 독립 에이전트가 대조한다.** CI `plan-check`는 spec이 선언한 기능 ID마다 그 ID로 시작하는 `@DisplayName`의 인수 테스트가 있는지 보고, `spec-auditor`는 테스트가 증명의 뜻을 정확히 옮겼는지 본다. 사람은 plan의 "코드까지 읽을 테스트"(사람이 설계하는 영역, 인증·권한, 동시 요청)만 코드를 읽는다([ADR 0024](decisions/0024-work-folders.md)).
- **인수 테스트는 잠긴다.** 위치는 `server/src/test/java/com/chaekmeokja/acceptance/<기능>/`. 새 인수 테스트는 `@Tag("pending")`을 달고 들어와 CI에서 빠지고, 구현 스택은 그 기능 ID의 맨 위 층에서 태그만 뗀다. 새 파일 추가는 통과하고, 머지된 테스트의 다른 변경은 CI가 실패시킨다. 사람이 `tests-approved` 라벨을 붙여야 통과한다. 라벨은 새 커밋이 올라오면 CI가 떼므로 사람이 본 커밋에만 효력이 있다. AI는 이 라벨을 붙이지 않는다.
- **머지는 사람이 한다**: CI 필수 검사(`gate-check`의 `gate`, `server-ci`의 `changes`, `server-test`(전체 테스트와 모듈 경계 검사), `acceptance-lock`(인수 테스트 불변), `review-sheet`(plan.md 증명 검사), `work-index`(기능 ID 색인), `plan-first`(계획 없이 코드 없음), `pending-fail`(pending은 모두 실패))가 통과한 PR을 사람이 squash merge한다. AI는 머지하지 않고 자동 머지를 켜지 않는다. `/build-stage`는 끝날 때 머지 대기 층을 아래부터 라벨과 함께 보여 주고, 사람은 몰아서 머지해도 된다.
- 머지한 뒤 고칠 문제가 나왔는데 라벨이 빠져 있었으면 `risk.md` "놓친 기록"에 적는다.

## 하지 않는 것

- 비밀 값(API 키, `.env`, 인증서 `.p8`·`.pem`)과 실제 사용자 사진을 커밋하지 않는다. 예시 값은 `.env.example`에.
- `main`에 강제 푸시하지 않는다.
- 생성 파일(빌드 결과, IDE 설정)을 커밋하지 않는다(`.gitignore`).
