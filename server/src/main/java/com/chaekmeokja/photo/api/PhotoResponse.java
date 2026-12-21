package com.chaekmeokja.photo.api;

import com.chaekmeokja.photo.application.PhotoView;
import org.jspecify.annotations.Nullable;

/** 사진 한 장의 모양. {@code pageNumber}가 없으면 {@code null}로 나간다 */
record PhotoResponse(
        String photoId,
        String sessionId,
        int shotOrder,
        @Nullable Integer pageNumber,
        String status) {

    static PhotoResponse from(PhotoView photo) {
        return new PhotoResponse(
                photo.photoId(), photo.sessionId(), photo.shotOrder(), photo.pageNumber(), photo.status());
    }
}
