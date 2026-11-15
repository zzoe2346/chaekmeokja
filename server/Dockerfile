# 서버 운영 이미지(SEO-65, ADR 0033). arm64(맥북)·amd64(Lightsail) 모두 이 파일로 만든다.
# 빌드: 저장소 루트에서 `docker build -f server/Dockerfile server` (운영 Compose는 ops/compose.yml)
# 테스트는 여기서 돌리지 않는다. CI와 `./gradlew test`가 돌린다.

FROM eclipse-temurin:21-jdk AS build
WORKDIR /src
# 의존성 층을 먼저 받아 소스만 바뀔 때 다시 받지 않는다
COPY gradlew settings.gradle.kts build.gradle.kts ./
COPY gradle gradle
RUN ./gradlew --no-daemon dependencies > /dev/null
COPY src src
RUN ./gradlew --no-daemon bootJar -x test \
 && cp build/libs/*-SNAPSHOT.jar /src/app.jar

FROM eclipse-temurin:21-jre
# root로 돌리지 않는다
RUN groupadd --system app && useradd --system --gid app --home /app app
WORKDIR /app
COPY --from=build /src/app.jar app.jar
USER app
EXPOSE 8080
# 컨테이너 메모리 한도의 75%까지 힙. 한도는 compose.yml mem_limit
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError"
# 어느 커밋으로 만든 이미지인지(docker image inspect로 본다)
ARG GIT_COMMIT=local
LABEL org.opencontainers.image.revision=$GIT_COMMIT
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
