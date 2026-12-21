package com.chaekmeokja.photo.infra;

import com.chaekmeokja.photo.application.PhotoStorage;
import java.net.URI;
import java.net.URISyntaxException;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.OptionalLong;
import java.util.UUID;
import org.springframework.beans.factory.DisposableBean;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.core.checksums.RequestChecksumCalculation;
import software.amazon.awssdk.core.checksums.ResponseChecksumValidation;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3Configuration;
import software.amazon.awssdk.services.s3.model.DeleteObjectRequest;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectRequest;
import software.amazon.awssdk.services.s3.model.NoSuchKeyException;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.model.S3Exception;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;
import software.amazon.awssdk.services.s3.presigner.model.PresignedGetObjectRequest;
import software.amazon.awssdk.services.s3.presigner.model.PresignedPutObjectRequest;

/**
 * AWS SDK로 S3 호환 저장소를 부른다. 경로 방식 주소(SeaweedFS·MinIO)를 쓰고, SDK의 기본 체크섬은 꺼 둔다
 * (서명한 업로드 주소에 앱이 모르는 체크섬 헤더가 붙지 않게).
 */
@Component
class S3PhotoStorage implements PhotoStorage, DisposableBean {

    /** 앱의 HTTP 클라이언트가 붙이는 헤더. 서명에는 들어가지만 앱에 알려 줄 필요는 없다 */
    private static final List<String> CLIENT_HEADERS = List.of("host", "content-length");

    private static final Duration CALL_TIMEOUT = Duration.ofSeconds(10);

    private static final Duration ATTEMPT_TIMEOUT = Duration.ofSeconds(3);

    private final StorageProperties properties;

    private final S3Client client;

    private final S3Presigner presigner;

    S3PhotoStorage(StorageProperties properties) {
        this.properties = properties;
        StaticCredentialsProvider credentials = StaticCredentialsProvider.create(
                AwsBasicCredentials.create(properties.accessKey(), properties.secretKey()));
        S3Configuration pathStyle =
                S3Configuration.builder().pathStyleAccessEnabled(true).build();
        URI endpoint = lowercaseHost(properties.endpoint());
        this.client = S3Client.builder()
                .endpointOverride(endpoint)
                .region(Region.of(properties.region()))
                .credentialsProvider(credentials)
                .serviceConfiguration(pathStyle)
                .requestChecksumCalculation(RequestChecksumCalculation.WHEN_REQUIRED)
                .responseChecksumValidation(ResponseChecksumValidation.WHEN_REQUIRED)
                // 저장소가 느려도 요청 스레드를 오래 잡지 않게. 실패는 500이고 사진은 registered 그대로라 앱이 다시 부르면 이어진다
                .overrideConfiguration(o -> o.apiCallTimeout(CALL_TIMEOUT).apiCallAttemptTimeout(ATTEMPT_TIMEOUT))
                .build();
        this.presigner = S3Presigner.builder()
                .endpointOverride(endpoint)
                .region(Region.of(properties.region()))
                .credentialsProvider(credentials)
                .serviceConfiguration(pathStyle)
                .build();
    }

    @Override
    public PresignedUpload presignPut(String key, String contentType, long byteSize, Duration ttl) {
        PresignedPutObjectRequest presigned = presigner.presignPutObject(request -> request.signatureDuration(ttl)
                .putObjectRequest(PutObjectRequest.builder()
                        .bucket(properties.bucket())
                        .key(key)
                        .contentType(contentType)
                        .contentLength(byteSize)
                        // 같은 초에 다시 서명해도 주소가 달라지게(같은 키로 다시 등록하면 새 주소, CAP-05). 서명에 들어가 바꿀 수 없다
                        .overrideConfiguration(o -> o.putRawQueryParameter(
                                "upload", UUID.randomUUID().toString()))
                        .build()));
        Map<String, String> headers = new LinkedHashMap<>();
        presigned.signedHeaders().forEach((name, values) -> {
            if (!CLIENT_HEADERS.contains(name.toLowerCase())) {
                headers.put(canonical(name), String.join(",", values));
            }
        });
        return new PresignedUpload(URI.create(presigned.url().toString()), headers);
    }

    @Override
    public URI presignGet(String key, Duration ttl) {
        PresignedGetObjectRequest presigned = presigner.presignGetObject(request -> request.signatureDuration(ttl)
                .getObjectRequest(GetObjectRequest.builder()
                        .bucket(properties.bucket())
                        .key(key)
                        .build()));
        return URI.create(presigned.url().toString());
    }

    @Override
    public OptionalLong size(String key) {
        try {
            return OptionalLong.of(client.headObject(HeadObjectRequest.builder()
                            .bucket(properties.bucket())
                            .key(key)
                            .build())
                    .contentLength());
        } catch (NoSuchKeyException e) {
            return OptionalLong.empty();
        } catch (S3Exception e) {
            if (e.statusCode() == 404) {
                return OptionalLong.empty();
            }
            throw e;
        }
    }

    @Override
    public void put(String key, byte[] content, String contentType) {
        client.putObject(
                PutObjectRequest.builder()
                        .bucket(properties.bucket())
                        .key(key)
                        .contentType(contentType)
                        .contentLength((long) content.length)
                        .build(),
                RequestBody.fromBytes(content));
    }

    @Override
    public void delete(String key) {
        client.deleteObject(DeleteObjectRequest.builder()
                .bucket(properties.bucket())
                .key(key)
                .build());
    }

    @Override
    public void destroy() {
        presigner.close();
        client.close();
    }

    /**
     * 주소의 호스트를 소문자로. SDK는 호스트를 받은 그대로 서명하는데, iOS의 URLSession은 Host 헤더를 소문자로 보낸다.
     * 대문자가 섞인 호스트(예: 맥 이름 {@code …-MacBookAir.local})로 서명하면 저장소가 403 SignatureDoesNotMatch로 막는다.
     * 호스트는 대소문자를 가리지 않으므로(RFC 3986 3.2.2) 소문자로 바꿔도 가는 곳은 같다.
     */
    static URI lowercaseHost(URI endpoint) {
        if (endpoint.getHost() == null) {
            return endpoint;
        }
        try {
            return new URI(
                    endpoint.getScheme(),
                    endpoint.getUserInfo(),
                    endpoint.getHost().toLowerCase(Locale.ROOT),
                    endpoint.getPort(),
                    endpoint.getPath(),
                    endpoint.getQuery(),
                    endpoint.getFragment());
        } catch (URISyntaxException e) {
            throw new IllegalArgumentException("저장소 주소를 읽지 못했다: " + endpoint, e);
        }
    }

    /** {@code content-type} → {@code Content-Type} */
    private static String canonical(String name) {
        StringBuilder out = new StringBuilder(name.length());
        boolean upper = true;
        for (char c : name.toCharArray()) {
            out.append(upper ? Character.toUpperCase(c) : c);
            upper = c == '-';
        }
        return out.toString();
    }
}
