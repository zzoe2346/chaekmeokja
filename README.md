# 책먹자

책을 읽다가 좋은 페이지를 찍으면 표시한 문장과 AI가 고른 핵심 문장을 정리해 쌓아 주고, 해볼 일과 복습으로 이어 주는 iOS 독서 앱입니다. 이 저장소에 서버, 분석 워커, iOS 앱, 문서를 함께 둡니다.

- **먹는다**: 독서 중 페이지 촬영 → 백그라운드 업로드
- **소화한다**: OCR + 형광펜·밑줄 판별 + AI 핵심 문장 추천 → 되짚어 보기
- **영양이 된다**: 해보기 제안, 비슷한 문장, 복습 알림

## 구조

```
chaekmeokja/
├── server/   Spring Boot API (Java 21)
├── worker/   Python 분석 워커 (OCR, OpenCV, LLM)
├── ios/      SwiftUI 앱 — 디자인 시스템부터 백엔드와 병행 (docs/dev/ios-plan.md)
└── docs/     기획·설계 문서. 개발 순서는 docs/dev/roadmap.md
```

## 로컬 실행

JDK 21과 Docker가 필요합니다.

```bash
cp .env.example .env          # 값을 바꿀 때만. 없어도 기본값으로 뜬다. compose와 bootRun이 같이 읽는다
docker compose up -d          # PostgreSQL(pgvector), S3 호환 저장소(SeaweedFS)
cd server
./gradlew test                # 전체 테스트. Testcontainers가 테스트용 DB를 따로 띄운다
./gradlew bootRun             # http://localhost:8080
curl localhost:8080/v1/app-config
```

자세한 설계는 [docs/README.md](docs/README.md)부터 보세요. 브랜치·커밋·PR 규칙은 [docs/dev/git.md](docs/dev/git.md).
