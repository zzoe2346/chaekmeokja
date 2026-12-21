package com.chaekmeokja.photo.application;

import java.net.URI;
import java.time.Duration;
import java.util.Map;
import java.util.OptionalLong;

/**
 * 사진 원본을 두는 객체 저장소(S3 호환, ADR 0018). 서명만 하는 {@link #presignPut}은 저장소를 부르지 않는다.
 * {@link #size}·{@link #put}·{@link #delete}는 저장소를 부르므로 DB 트랜잭션 밖에서 부른다.
 */
public interface PhotoStorage {

    /**
     * 앱이 이 키에 직접 올릴 PUT 주소. 서명에 {@code Content-Type}과 {@code Content-Length}를 넣어 다른 크기·타입은 저장소가 거절한다.
     *
     * @return 주소와 앱이 그대로 붙일 헤더({@code Content-Length}는 앱의 HTTP 클라이언트가 붙이므로 넣지 않는다)
     */
    PresignedUpload presignPut(String key, String contentType, long byteSize, Duration ttl);

    /** 이 키의 원본을 받을 GET 주소(REV-07). 서명만 하고 저장소는 부르지 않는다 */
    URI presignGet(String key, Duration ttl);

    /** 올라간 파일의 크기. 없으면 빈 값 */
    OptionalLong size(String key);

    /** 서버가 가진 파일을 이 키로 올린다(온보딩 예시 사진). 같은 키가 있으면 덮어쓴다 */
    void put(String key, byte[] content, String contentType);

    /** 지운다. 없는 키여도 성공이다 */
    void delete(String key);

    record PresignedUpload(URI url, Map<String, String> headers) {}
}
