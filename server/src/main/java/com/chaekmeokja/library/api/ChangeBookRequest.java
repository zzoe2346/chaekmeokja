package com.chaekmeokja.library.api;

import com.chaekmeokja.book.BookChange;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import java.util.LinkedHashMap;
import java.util.Map;
import tools.jackson.databind.JsonNode;

/**
 * {@code PATCH /books/{bookId}} 본문을 읽는다. "보내지 않은 칸"(그대로 둔다)과 "{@code null}로 보낸 칸"을 가려야 해서
 * record로 바로 받지 않고 JSON 그대로 받아 칸마다 본다. 모르는 칸은 무시한다.
 */
final class ChangeBookRequest {

    private ChangeBookRequest() {}

    static BookChange read(JsonNode body) {
        if (body == null || !body.isObject()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of()));
        }
        Map<String, String> invalid = new LinkedHashMap<>();
        BookChange change = new BookChange(
                body.has("title"),
                string(body, "title", invalid),
                body.has("author"),
                string(body, "author", invalid),
                string(body, "status", invalid),
                body.has("coverUrl"),
                string(body, "coverUrl", invalid),
                body.has("isbn"),
                string(body, "isbn", invalid),
                body.has("publisher"),
                string(body, "publisher", invalid));
        if (body.has("status") && body.get("status").isNull()) {
            invalid.put("status", "reading이나 finished로 보내 주세요");
        }
        if (!invalid.isEmpty()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", invalid));
        }
        return change;
    }

    /** 없거나 {@code null}이면 {@code null}. 문자열이 아니면 {@code invalid}에 넣는다 */
    private static String string(JsonNode body, String name, Map<String, String> invalid) {
        JsonNode value = body.get(name);
        if (value == null || value.isNull()) {
            return null;
        }
        if (!value.isString()) {
            invalid.put(name, "문자열로 보내 주세요");
            return null;
        }
        return value.asString();
    }
}
