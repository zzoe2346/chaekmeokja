package com.chaekmeokja.acceptance.support;

import java.net.URI;
import java.time.Duration;
import java.util.Map;
import org.testcontainers.containers.GenericContainer;
import org.testcontainers.containers.wait.strategy.Wait;
import org.testcontainers.utility.DockerImageName;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.HeadObjectRequest;
import software.amazon.awssdk.services.s3.model.NoSuchKeyException;
import software.amazon.awssdk.services.s3.model.S3Exception;

/**
 * 인수 테스트가 쓰는 실제 객체 저장소(S3 호환 SeaweedFS, ADR 0018). 사진 업로드는 앱이 받은 주소로 저장소에 직접 올리므로 목으로 바꾸지 않고 실제로 올려 본다.
 * <p>
 * 채점 파일인 {@code TestcontainersConfiguration}을 고치지 않고 여기서 띄운다. static으로 한 번만 띄워, 설정이 달라 스프링 컨텍스트가
 * 여러 개 떠도 저장소 컨테이너는 하나다. 저장소 루트 {@code docker-compose.yml}의 {@code s3} 서비스와 같은 이미지·명령이다.
 * <p>
 * 서버 설정 이름({@link #serverProperties()})은 구현이 따라야 할 약속이다.
 */
public final class PhotoStorageContainer {

    public static final String BUCKET = "chaekmeokja-test";

    public static final String ACCESS_KEY = "test-access";

    public static final String SECRET_KEY = "test-secret";

    public static final String REGION = "us-east-1";

    private static final int S3_PORT = 8333;

    private static final GenericContainer<?> CONTAINER = new GenericContainer<>(
                    DockerImageName.parse("chrislusf/seaweedfs:4.50"))
            .withCommand("mini", "-dir=/data", "-bucket=" + BUCKET)
            .withEnv("AWS_ACCESS_KEY_ID", ACCESS_KEY)
            .withEnv("AWS_SECRET_ACCESS_KEY", SECRET_KEY)
            .withExposedPorts(S3_PORT)
            // mini는 마스터·볼륨·파일러·S3를 차례로 띄워 처음 기동이 오래 걸릴 수 있다
            .waitingFor(Wait.forHttp("/healthz")
                    .forPort(S3_PORT)
                    .forStatusCode(200)
                    .withStartupTimeout(Duration.ofMinutes(5)));

    private PhotoStorageContainer() {}

    /** 컨테이너를 (처음이면) 띄우고 서버가 읽는 저장소 설정을 돌려준다 */
    static synchronized Map<String, String> serverProperties() {
        if (!CONTAINER.isRunning()) {
            CONTAINER.start();
        }
        return Map.of(
                "chaekmeokja.storage.endpoint",
                endpoint(),
                "chaekmeokja.storage.region",
                REGION,
                "chaekmeokja.storage.bucket",
                BUCKET,
                "chaekmeokja.storage.access-key",
                ACCESS_KEY,
                "chaekmeokja.storage.secret-key",
                SECRET_KEY);
    }

    /** 컨테이너를 (처음이면) 띄우고 저장소 주소를 돌려준다. 저장소 구현을 직접 시험하는 테스트가 쓴다 */
    public static synchronized URI endpointUri() {
        serverProperties();
        return URI.create(endpoint());
    }

    private static String endpoint() {
        return "http://" + CONTAINER.getHost() + ":" + CONTAINER.getMappedPort(S3_PORT);
    }

    /**
     * 테스트 버킷에 이 키의 파일이 있는지 저장소에 직접 HEAD로 묻는다. 서버가 파일을 지웠는지는 API로 볼 수 없어 테스트가 저장소를 직접 본다.
     */
    public static boolean exists(String key) {
        serverProperties();
        try (S3Client s3 = client()) {
            s3.headObject(HeadObjectRequest.builder().bucket(BUCKET).key(key).build());
            return true;
        } catch (NoSuchKeyException e) {
            return false;
        } catch (S3Exception e) {
            if (e.statusCode() == 404) {
                return false;
            }
            throw e;
        }
    }

    private static S3Client client() {
        return S3Client.builder()
                .endpointOverride(URI.create(endpoint()))
                .region(Region.of(REGION))
                .credentialsProvider(
                        StaticCredentialsProvider.create(AwsBasicCredentials.create(ACCESS_KEY, SECRET_KEY)))
                .forcePathStyle(true)
                .build();
    }
}
