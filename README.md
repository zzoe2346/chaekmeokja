# 책먹자

책을 읽다가 좋은 페이지를 찍으면 표시한 문장과 AI가 고른 핵심 문장을 정리해 쌓아 주고, 복습으로 다시 꺼내 보게 하는 iOS 독서 앱입니다. 이 저장소에 서버, 분석 워커, iOS 앱, 문서를 함께 둡니다.

- **먹는다**: 독서 중 페이지 촬영 → 백그라운드 업로드
- **소화한다**: OCR + 형광펜·밑줄 판별 + AI 핵심 문장 추천 → 되짚어 보기
- **영양이 된다**: 비슷한 문장, 복습 알림

## 구성

```mermaid
flowchart LR
  App["iOS 앱<br/>SwiftUI"] -->|"REST + JWT"| API["Spring Boot API"]
  App -->|"presigned PUT"| S3[("객체 저장소<br/>S3 호환")]
  API -->|"사진 + 작업 등록<br/>한 트랜잭션"| PG[("PostgreSQL + pgvector<br/>데이터 · 작업 큐 · 임베딩")]
  Worker["Python 워커<br/>OpenCV · LLM"] -->|"FOR UPDATE SKIP LOCKED"| PG
  Worker -->|"원본 읽기"| S3
  Worker -->|"핵심 문장 추천"| LLM["Claude API"]
  Worker -->|"문장 임베딩"| EMB["임베딩 API"]
  API -->|"AI 교정(누를 때만)"| LLM
  API -->|"복습 푸시"| APNs["APNs"]
  APNs -.-> App
```

Spring 서버는 원본을 저장하고 작업을 큐에 넣은 뒤 바로 응답합니다. 오래 걸리는 판별과 LLM 처리는 워커가 맡고, 재시도·실패 처리·멱등성은 큐와 워커 사이에서 다룹니다. 서버와 워커는 큐(PostgreSQL)로만 통신합니다. 움직이는 그림과 단계별 흐름은 [백엔드 아키텍처](https://claude.ai/artifact/Mp2Q5ZPs2xFQ3WgUBJykEH)(비공개, 본인 계정).

```
chaekmeokja/
├── server/        Spring Boot API (Java 21). API 명세 server/openapi.yaml
├── worker/        Python 분석 워커 (OCR, OpenCV, LLM)
├── ios/           SwiftUI 앱
├── ops/           운영 Compose와 절차(ops/README.md)
├── docs/          설계 결정(ADR)과 법률 문서
└── .claude/rules/ 폴더별 규칙 (에이전트와 사람이 같이 본다)
```

나중에 할 일은 GitHub Issues에 둡니다. 제품 기획(컨셉, 성공 지표)의 원본은 `docs/README.md`에 링크가 있습니다.

## 로컬 실행

JDK 21과 Docker가 필요합니다.

```bash
cp .env.example .env          # 처음 한 번. bootRun은 여기의 인증 키가 있어야 뜬다. compose와 bootRun이 같이 읽는다
docker compose up -d          # PostgreSQL(pgvector), S3 호환 저장소(SeaweedFS)
cd server
./gradlew test                # 전체 테스트. Testcontainers가 테스트용 DB를 따로 띄운다
./gradlew bootRun             # http://localhost:8080
curl localhost:8080/v1/app-config
```

설계 결정은 [docs/decisions/](docs/decisions/README.md), 브랜치·커밋·PR 규칙은 [CONTRIBUTING.md](CONTRIBUTING.md), 운영은 [ops/README.md](ops/README.md).
