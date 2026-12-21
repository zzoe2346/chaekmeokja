package com.chaekmeokja.review.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.review.domain.ReviewDraft;
import com.chaekmeokja.review.domain.SentenceRange;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.stereotype.Component;
import tools.jackson.core.type.TypeReference;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 임시 저장 요청 본문을 읽어 모양을 검사하고, 저장한 JSON을 읽고 쓴다. 범위가 문장 안인지는 보지 않는다(문장표가 필요하다).
 */
@Component
class DraftCodec {

    private static final int MAX_NUMBER = 9999;

    private final JsonMapper json;

    private final PolicyProperties policies;

    DraftCodec(JsonMapper json, PolicyProperties policies) {
        this.json = json;
        this.policies = policies;
    }

    /**
     * @throws BusinessException 칸의 모양이 틀리거나, 직접 입력이 길이·개수를 넘거나, {@code skipped}인데 고른 것이 있거나,
     * 쪽수가 1~9999 밖이면 422 VALIDATION_FAILED
     */
    DraftRequest parse(JsonNode body) {
        if (body == null || !body.isObject()) {
            throw invalid("body", "객체로 보내 주세요");
        }
        List<SentenceRange> selections = selections(body.get("selections"));
        List<String> manualTexts = manualTexts(body.get("manualTexts"));
        JsonNode skippedNode = body.get("skipped");
        if (skippedNode != null && !skippedNode.isNull() && !skippedNode.isBoolean()) {
            throw invalid("skipped", "true나 false로 보내 주세요");
        }
        boolean skipped = skippedNode != null && skippedNode.asBoolean();
        if (skipped && (!selections.isEmpty() || !manualTexts.isEmpty())) {
            throw invalid("skipped", "건너뛴 사진에는 고른 문장을 보낼 수 없어요");
        }
        boolean pageNumberPresent = body.has("pageNumber");
        Integer pageNumber = null;
        if (pageNumberPresent && !body.get("pageNumber").isNull()) {
            JsonNode value = body.get("pageNumber");
            if (!value.isIntegralNumber()
                    || !value.canConvertToInt()
                    || value.intValue() < 1
                    || value.intValue() > MAX_NUMBER) {
                throw invalid("pageNumber", "1~" + MAX_NUMBER + " 사이로 보내 주세요");
            }
            pageNumber = value.intValue();
        }
        return new DraftRequest(selections, manualTexts, skipped, pageNumberPresent, pageNumber);
    }

    private static List<SentenceRange> selections(JsonNode node) {
        if (node == null || node.isNull()) {
            return List.of();
        }
        if (!node.isArray()) {
            throw invalid("selections", "배열로 보내 주세요");
        }
        List<SentenceRange> ranges = new ArrayList<>();
        for (JsonNode item : node) {
            JsonNode start = item.get("start");
            JsonNode end = item.get("end");
            if (start == null
                    || end == null
                    || !start.isIntegralNumber()
                    || !end.isIntegralNumber()
                    || !start.canConvertToInt()
                    || !end.canConvertToInt()) {
                throw invalid("selections", "start와 end를 정수로 보내 주세요");
            }
            ranges.add(new SentenceRange(start.intValue(), end.intValue()));
        }
        return ranges;
    }

    private List<String> manualTexts(JsonNode node) {
        if (node == null || node.isNull()) {
            return List.of();
        }
        if (!node.isArray()) {
            throw invalid("manualTexts", "배열로 보내 주세요");
        }
        if (node.size() > policies.reviewManualTextsMax()) {
            throw invalid("manualTexts", policies.reviewManualTextsMax() + "개까지 보낼 수 있어요");
        }
        List<String> texts = new ArrayList<>();
        for (JsonNode item : node) {
            // 한글 한 글자를 1자로 센다(코드 포인트)
            int length = item.isString()
                    ? item.asString().codePointCount(0, item.asString().length())
                    : 0;
            if (length < 1 || length > policies.manualTextMaxLength()) {
                throw invalid("manualTexts", "1~" + policies.manualTextMaxLength() + "자로 보내 주세요");
            }
            texts.add(item.asString());
        }
        return texts;
    }

    String writeSelections(List<SentenceRange> selections) {
        List<Map<String, Integer>> list = selections.stream()
                .map(r -> {
                    Map<String, Integer> m = new LinkedHashMap<>();
                    m.put("start", r.start());
                    m.put("end", r.end());
                    return m;
                })
                .toList();
        return json.writeValueAsString(list);
    }

    String writeTexts(List<String> texts) {
        return json.writeValueAsString(texts);
    }

    List<SentenceRange> readSelections(ReviewDraft draft) {
        return json.readValue(draft.selections(), new TypeReference<List<SentenceRange>>() {});
    }

    List<String> readTexts(ReviewDraft draft) {
        return json.readValue(draft.manualTexts(), new TypeReference<List<String>>() {});
    }

    DraftView view(ReviewDraft draft) {
        return new DraftView(
                readSelections(draft).stream()
                        .map(r -> new DraftView.Range(r.start(), r.end()))
                        .toList(),
                readTexts(draft),
                draft.skipped(),
                draft.updatedAt());
    }

    private static BusinessException invalid(String field, String message) {
        return new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of(field, message)));
    }
}
