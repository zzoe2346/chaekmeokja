package com.chaekmeokja.photo.application;

import java.net.URI;
import java.time.Instant;
import java.util.Map;

/**
 * 등록한 사진과 새 업로드 주소.
 *
 * @param created 이번 요청이 사진을 만들었으면 {@code true}(201), 같은 키로 다시 온 것이면 {@code false}(200)
 */
public record RegisteredPhoto(
        PhotoView photo, URI uploadUrl, Map<String, String> uploadHeaders, Instant expiresAt, boolean created) {}
