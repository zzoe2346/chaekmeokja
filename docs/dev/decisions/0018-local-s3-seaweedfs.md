# 0018. 로컬 S3 호환 저장소는 SeaweedFS로 한다

- 상태: 채택
- 날짜: 2026-11-02

## 맥락

사진은 앱이 presigned URL로 객체 저장소에 직접 올리고 워커가 읽는다(`../../common/architecture.md`). 로컬 개발용 S3 호환 저장소로 MinIO를 적어 두었는데, 0단계 뼈대를 만들 때 확인해 보니 MinIO 커뮤니티판은 이미지를 더 내지 않는다. Docker Hub의 `minio/minio`는 404이고 소스로만 배포된다. quay.io에 남은 이미지는 2025년에 멈춰 보안 패치가 없다.

## 결정

- 로컬(`docker-compose.yml`)은 **SeaweedFS**(`chrislusf/seaweedfs`, `weed mini`)를 쓴다. 버전은 태그로 고정한다.
- 서버·워커 코드는 S3 API만 쓰고 저장소 제품을 모른다. 운영 저장소(AWS S3 등)는 배포 단계에서 정한다.
- 접근 키는 `.env`의 `S3_ACCESS_KEY`·`S3_SECRET_KEY`로 준다. SeaweedFS가 `AWS_ACCESS_KEY_ID`·`AWS_SECRET_ACCESS_KEY` 환경 변수로 관리자 계정을 만든다. 버킷은 시작할 때 만든다(`-bucket`).

## 근거

| 대안 | 버린 이유 |
| --- | --- |
| quay.io의 마지막 MinIO 이미지로 고정 | 문서를 안 바꿔도 되지만 멈춘 이미지라 보안 패치가 없고, 언제 사라질지 모른다 |
| 커뮤니티가 다시 빌드한 MinIO 이미지 | 누가 언제까지 빌드할지 모른다. 공급망을 믿을 근거가 약하다 |
| Garage | S3 호환이지만 AGPL이고, 단일 노드 로컬 설정이 SeaweedFS보다 길다 |
| LocalStack | 커뮤니티 이미지에 계정 토큰이 필요해졌다 |
| **SeaweedFS** | Apache 2.0, 활발히 릴리스, `weed mini` 한 줄로 S3·presigned URL이 된다. 서명한 PUT·GET을 로컬에서 확인했다 |

## 대가와 재검토 조건

- MinIO 예제(콘솔, `mc` 명령)를 그대로 쓸 수 없다. S3 API로 하는 일은 같다.
- 사진 업로드(CAP) 작업 때 presigned URL 발급·업로드·워커 읽기를 실제로 돌려 보고, S3 동작 차이가 나오면 다시 본다. 테스트에서 S3가 필요해지면 그때 Testcontainers로 같은 이미지를 띄운다.
