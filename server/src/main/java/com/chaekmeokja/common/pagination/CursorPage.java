package com.chaekmeokja.common.pagination;

import java.util.List;
import java.util.function.Function;
import org.jspecify.annotations.Nullable;

/**
 * 목록 응답 {@code { "items": [...], "nextCursor": "..." }}. 마지막 페이지면 {@code nextCursor}가 {@code null}이다.
 */
public record CursorPage<T>(List<T> items, @Nullable String nextCursor) {

    /**
     * {@link PageRequest#fetchSize()}개까지 읽은 것으로 페이지를 만든다. {@code limit}보다 많으면 다음이 있다.
     *
     * @param cursorOf 항목의 커서(정렬 값, public_id)
     */
    public static <T> CursorPage<T> of(List<T> fetched, PageRequest request, Function<T, Cursor> cursorOf) {
        if (fetched.size() <= request.limit()) {
            return new CursorPage<>(List.copyOf(fetched), null);
        }
        List<T> items = List.copyOf(fetched.subList(0, request.limit()));
        return new CursorPage<>(items, cursorOf.apply(items.getLast()).encode());
    }

    public <R> CursorPage<R> map(Function<T, R> mapper) {
        return new CursorPage<>(items.stream().map(mapper).toList(), nextCursor);
    }
}
