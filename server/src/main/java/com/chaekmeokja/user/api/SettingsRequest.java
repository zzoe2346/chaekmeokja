package com.chaekmeokja.user.api;

import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.application.SettingsChange;
import java.util.LinkedHashMap;
import java.util.Map;
import tools.jackson.databind.JsonNode;

/**
 * {@code PATCH /me/settings} 본문을 읽는다. "보내지 않은 칸"(그대로 둔다)과 "{@code null}로 보낸 칸"(422)을 가려야 해서
 * record로 바로 받지 않고 JSON 그대로 받아 칸마다 본다. 모르는 칸은 무시한다.
 */
final class SettingsRequest {

    private SettingsRequest() {}

    static SettingsChange read(JsonNode body) {
        if (body == null || !body.isObject()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of()));
        }
        Map<String, String> invalid = new LinkedHashMap<>();
        SettingsChange change = new SettingsChange(
                bool(body, "reviewEnabled", invalid),
                string(body, "reviewTime", invalid),
                string(body, "timeZone", invalid),
                bool(body, "hidePreview", invalid),
                bool(body, "notificationAsked", invalid));
        if (!invalid.isEmpty()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", invalid));
        }
        return change;
    }

    private static Boolean bool(JsonNode body, String name, Map<String, String> invalid) {
        if (!body.has(name)) {
            return null;
        }
        JsonNode value = body.get(name);
        if (!value.isBoolean()) {
            invalid.put(name, "true나 false로 보내 주세요");
            return null;
        }
        return value.booleanValue();
    }

    private static String string(JsonNode body, String name, Map<String, String> invalid) {
        if (!body.has(name)) {
            return null;
        }
        JsonNode value = body.get(name);
        if (!value.isString()) {
            invalid.put(name, "문자열로 보내 주세요");
            return null;
        }
        return value.asString();
    }
}
