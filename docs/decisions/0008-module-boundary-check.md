# 0008. 모듈 경계는 Spring Modulith와 ArchUnit 테스트로 검사한다

- 상태: 채택
- 날짜: 2026-10-30

## 맥락

모듈 경계 규칙(그때 아키텍처 문서, 지금 `.claude/rules/server.md` "모듈 경계")이 글로만 있어서, AI가 다른 기능의 내부(Repository·엔티티)를 직접 쓰면 리뷰에서 놓칠 수 있다. 기능 하나를 고쳤을 때 다른 기능이 깨지는 일을 테스트로 막고 싶다. 늦어도 모듈끼리 처음 연결되는 단계(되짚어 보기 완료 → 해보기·복습) 전에 정하기로 했었다.

## 결정

- **Spring Modulith**로 모듈 사이를 검사한다. 최상위 기능 패키지 하나가 모듈이고, 모듈 최상위 패키지에 둔 타입만 공개된다. `ApplicationModules.of(...).verify()` 테스트로 다른 모듈 내부 사용과 순환 참조를 잡는다.
- **ArchUnit**으로 모듈 안쪽 규칙과 Modulith가 못 잡는 규칙을 검사한다. 처음에는 네 가지: domain은 infra를 모른다, api는 Repository를 직접 쓰지 않는다, 엔티티에 public setter를 두지 않는다, `common`은 다른 기능 모듈을 참조하지 않는다.
- 다른 모듈에 공개할 인터페이스와 record는 **모듈 최상위 패키지**에 둔다.
- 모듈 하나의 테스트는 가능하면 `@ApplicationModuleTest`로 그 모듈만 띄우고, 다른 모듈은 공개 인터페이스를 `@MockitoBean`으로 대신한다. 고친 모듈의 테스트가 다른 모듈에 기대지 않게 하기 위해서다.
- `common`은 모든 모듈이 쓰는 공용 모듈이라 하위 패키지(에러 코드, 설정 등)까지 공개하는 **열린 모듈**로 선언한다(`common/package-info.java`에 `@ApplicationModule(type = Type.OPEN)`). 열린 모듈은 Modulith의 순환 검사에서 빠질 수 있으므로, "`common`은 다른 모듈을 모른다"는 ArchUnit 규칙(4번째)으로 따로 막는다.
- 처음 도입 범위(뼈대 단계): `verify()` 테스트, 모듈 관계도 생성(`Documenter`), ArchUnit 규칙 4개. 둘 다 `./gradlew test`에 포함되어 CI에서 돈다.
- 나중에 정할 것: 모듈별 허용 의존 목록(`allowedDependencies`), 이벤트 발행 기록 표(`event_publication`). 이벤트 기록은 되짚어 보기 완료 트랜잭션을 설계할 때 함께 정한다. → [0013](0013-review-complete-transaction.md)에서 쓰기로 정했다.

## 근거

- Spring Modulith는 규칙을 관례로 정해 주므로 테스트 한 줄로 시작할 수 있고, 모듈 하나만 띄우는 테스트(`@ApplicationModuleTest`), 모듈 사이 이벤트(`@ApplicationModuleListener`), 관계도 생성을 함께 준다. 이미 정한 "후속 처리는 이벤트로"와 맞는다.
- ArchUnit은 규칙을 직접 쓸 수 있어 `CLAUDE.md`에 글로만 있던 코드 규칙을 옮기기 좋다. Spring Modulith가 내부에서 ArchUnit을 쓰므로 의존성 부담이 작다.
- 대안 "ArchUnit만"은 가볍지만 모듈 경계 규칙을 직접 써야 하고, 모듈 단독 테스트와 이벤트 지원이 없다.

## 대가와 재검토 조건

- 공개 타입을 모듈 최상위에 두는 규칙이 생긴다. 처음에는 "이건 공개해도 되는데" 하는 오탐을 판단하는 일이 생긴다.
- Lombok `@Setter`는 컴파일 뒤 남지 않아 ArchUnit이 볼 수 없으므로, 결과물인 public `set…` 메서드를 검사한다.
- Spring Modulith 버전은 Spring Boot 버전에 맞춘다([0009](0009-spring-boot-4.md)).
