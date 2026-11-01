package com.chaekmeokja.acceptance.support;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Set;

import org.springframework.test.context.DynamicPropertyRegistry;
import org.testcontainers.containers.GenericContainer;
import org.testcontainers.containers.wait.strategy.Wait;
import org.testcontainers.utility.DockerImageName;
import tools.jackson.databind.JsonNode;

/**
 * 사진을 올리는 객체 저장소. 앱은 서버가 준 presigned URL로 저장소에 직접 PUT하고, 서버는 "업로드 완료" 때 파일이 있는지
 * 저장소에 묻는다(docs/dev/api/session-capture.md). 이 흐름을 흉내 내지 않고 docker-compose와 같은 SeaweedFS 이미지를
 * Testcontainers로 띄워 그대로 돌린다(ADR 0018 "테스트에서 S3가 필요해지면 Testcontainers로 같은 이미지를 띄운다").
 * 그래서 서버가 만든 서명이 실제 S3 규칙(SigV4, 만료)으로 검사된다.
 * <p>
 * 컨테이너는 서버가 저장소 설정({@link #register})을 처음 읽을 때 뜬다. 저장소를 쓰는 구현이 없으면 뜨지 않는다.
 * <p>
 * 서버 설정 이름({@link #register})은 구현이 따라야 할 약속이다. 인수 테스트가 잠기면 함께 잠긴다.
 */
public final class PhotoStorage {

	static final String BUCKET = "chaekmeokja-photos";

	static final String ACCESS_KEY = "chaekmeokja-test";

	static final String SECRET_KEY = "chaekmeokja-test-secret";

	private static final int S3_PORT = 8333;

	// docker-compose.yml과 같은 이미지·태그
	private static final GenericContainer<?> SEAWEEDFS = new GenericContainer<>(
			DockerImageName.parse("chrislusf/seaweedfs:4.50"))
		.withCommand("mini", "-dir=/data", "-bucket=" + BUCKET)
		.withEnv("AWS_ACCESS_KEY_ID", ACCESS_KEY)
		.withEnv("AWS_SECRET_ACCESS_KEY", SECRET_KEY)
		.withExposedPorts(S3_PORT)
		.waitingFor(Wait.forHttp("/healthz").forPort(S3_PORT).forStatusCode(200))
		.withStartupTimeout(Duration.ofMinutes(2));

	// HttpClient가 직접 정하는 헤더. uploadHeaders에 있어도 보내지 않는다(본문 길이는 HttpClient가 맞게 붙인다)
	private static final Set<String> RESTRICTED_HEADERS = Set.of("content-length", "host", "connection", "expect");

	private static final HttpClient HTTP = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();

	private PhotoStorage() {
	}

	/**
	 * 서버가 저장소를 찾는 설정. 값은 서버가 읽을 때 정해진다(그때 컨테이너가 뜬다).
	 * <ul>
	 * <li>{@code chaekmeokja.storage.endpoint}: S3 API 주소(경로 방식 버킷, {@code http://localhost:<포트>})</li>
	 * <li>{@code chaekmeokja.storage.region}, {@code bucket}, {@code access-key}, {@code secret-key}</li>
	 * </ul>
	 */
	static void register(DynamicPropertyRegistry registry) {
		registry.add("chaekmeokja.storage.endpoint", PhotoStorage::endpoint);
		registry.add("chaekmeokja.storage.region", () -> "us-east-1");
		registry.add("chaekmeokja.storage.bucket", () -> BUCKET);
		registry.add("chaekmeokja.storage.access-key", () -> ACCESS_KEY);
		registry.add("chaekmeokja.storage.secret-key", () -> SECRET_KEY);
	}

	static synchronized String endpoint() {
		if (!SEAWEEDFS.isRunning()) {
			SEAWEEDFS.start();
		}
		return "http://" + SEAWEEDFS.getHost() + ":" + SEAWEEDFS.getMappedPort(S3_PORT);
	}

	/**
	 * 서버 시계를 저장소의 실제 시각에 맞춘다. 저장소는 presigned URL의 서명 시각을 자기 시계(실제 시각)로 검사해서,
	 * 서버가 {@link TestClock#START} 같은 고정 시각으로 서명하면 날짜에 따라 "만료된 요청"으로 거절된다.
	 * 실제로 파일을 올리는 테스트는 사진을 등록하기 전에 부른다. 초 아래는 버려 응답 시각을 그대로 비교할 수 있게 한다.
	 */
	public static Instant useStorageTime() {
		Instant now = Instant.now().truncatedTo(ChronoUnit.SECONDS);
		TestClock.shared().set(now);
		return now;
	}

	/**
	 * 앱처럼 사진 등록 응답의 {@code uploadUrl}로 {@code uploadHeaders}를 붙여 PUT하고 저장소의 HTTP 상태를 돌려준다.
	 *
	 * @param registration {@code POST /sessions/{id}/photos}의 201 본문
	 */
	public static int upload(JsonNode registration, byte[] jpeg) {
		HttpRequest.Builder request = HttpRequest.newBuilder(URI.create(registration.get("uploadUrl").asString()))
			.timeout(Duration.ofSeconds(10))
			.PUT(HttpRequest.BodyPublishers.ofByteArray(jpeg));
		JsonNode headers = registration.get("uploadHeaders");
		if (headers != null) {
			headers.properties().forEach(header -> {
				if (!RESTRICTED_HEADERS.contains(header.getKey().toLowerCase())) {
					request.header(header.getKey(), header.getValue().asString());
				}
			});
		}
		try {
			return HTTP.send(request.build(), HttpResponse.BodyHandlers.discarding()).statusCode();
		}
		catch (IOException e) {
			throw new IllegalStateException("저장소에 올리지 못했다", e);
		}
		catch (InterruptedException e) {
			Thread.currentThread().interrupt();
			throw new IllegalStateException("업로드가 끊겼다", e);
		}
	}

	/** JPEG 시작·끝 표시만 맞춘 만든 바이트(실제 사진이 아니다). 분석은 하지 않으므로 내용은 상관없다 */
	public static byte[] fakeJpeg(int size) {
		byte[] bytes = new byte[size];
		bytes[0] = (byte) 0xFF;
		bytes[1] = (byte) 0xD8;
		bytes[size - 2] = (byte) 0xFF;
		bytes[size - 1] = (byte) 0xD9;
		return bytes;
	}

}
