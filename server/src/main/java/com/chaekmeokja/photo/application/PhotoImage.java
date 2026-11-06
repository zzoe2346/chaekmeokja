package com.chaekmeokja.photo.application;

import java.net.URI;
import java.time.Instant;

/** 원본 보기 주소(REV-07, spec "GET /photos/{photoId}/image") */
public record PhotoImage(URI url, Instant expiresAt) {
}
