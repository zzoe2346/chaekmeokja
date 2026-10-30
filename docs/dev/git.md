# Git 규칙

혼자 하는 프로젝트지만 PR과 커밋이 설계 기록이 되도록 최소한의 규칙을 둔다. Claude Code도 이 규칙을 따른다.

## 저장소

- 한 저장소(모노레포)에 `server/`(Spring Boot), `worker/`(Python), `ios/`(SwiftUI), `docs/`를 둔다. 기능 하나가 서버·iOS·문서를 함께 바꾸면 한 PR로 묶는다.
- GitHub 비공개 저장소. 포트폴리오로 공개할 때 비밀 값과 개인 데이터가 없는지 다시 확인한다.

## 브랜치

- `main`은 항상 빌드와 테스트가 통과하는 상태. 직접 푸시하지 않고 PR로만 머지한다(브랜치 보호 + CI 통과 필수).
- 작업 브랜치: `종류/번호-이름`. 번호는 `docs/prompts/`의 프롬프트 번호(없으면 생략).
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

- 프롬프트 하나 = 브랜치 하나 = PR 하나. 크면 나눈다.
- 설명은 `.github/pull_request_template.md`를 채운다. Claude Code에서는 `/pr`이 만든다. "왜 이렇게, 다른 선택지"와 "누가 정했나"가 포트폴리오 기록이 된다.
- 설명은 선요약(3줄) → 그림 → 읽는 순서 → 사람이 꼭 볼 곳 순서다. 리뷰어가 의도를 먼저 알고, 위험한 곳부터, 의존 순서대로 읽게 하기 위해서다.
- 머지는 **Squash merge**. PR 제목이 `main`의 커밋 메시지가 되므로 PR 제목도 위 커밋 형식으로 쓴다.
- 기획·API가 바뀌면 문서(`docs/`)와 코드를 같은 PR에 넣는다.
- 리뷰는 바뀐 파일 목록부터 본다. 작업 범위 밖의 모듈이 바뀌었으면 이유를 PR에 적는다(`dev/architecture.md` "모듈 경계").
- 머지한 뒤 `docs/dev/roadmap.md`의 진행 상황을 체크한다.
- PR을 올리기 전에 `reviewer` 에이전트로 먼저 리뷰한다. 사람 리뷰는 "사람이 꼭 볼 곳"과 "누가 정했나"의 AI 판단부터 본다.

## 하지 않는 것

- 비밀 값(API 키, `.env`, 인증서 `.p8`·`.pem`)과 실제 사용자 사진을 커밋하지 않는다. 예시 값은 `.env.example`에.
- `main`에 강제 푸시하지 않는다.
- 생성 파일(빌드 결과, IDE 설정)을 커밋하지 않는다(`.gitignore`).
