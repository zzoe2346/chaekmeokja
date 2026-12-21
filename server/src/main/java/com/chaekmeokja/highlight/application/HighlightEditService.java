package com.chaekmeokja.highlight.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.highlight.domain.Highlight;
import com.chaekmeokja.highlight.domain.HighlightRepository;
import com.chaekmeokja.job.JobQueue;
import java.time.Clock;
import java.util.Map;
import java.util.Objects;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.JsonNode;

/**
 * 문장 고치기(MY-05). 원문은 남기고 고친 글과 방법을 적는다. 보이는 글이 바뀌면 같은 트랜잭션에서
 * {@code text_version}을 올리고 임베딩 작업을 넣는다(MY-04).
 */
@Service
public class HighlightEditService {

    private static final String MANUAL = "manual";

    private static final String AI = "ai";

    private final HighlightRepository highlights;

    private final HighlightQueryService queries;

    private final JobQueue jobs;

    private final PolicyProperties policies;

    private final Clock clock;

    HighlightEditService(
            HighlightRepository highlights,
            HighlightQueryService queries,
            JobQueue jobs,
            PolicyProperties policies,
            Clock clock) {
        this.highlights = highlights;
        this.queries = queries;
        this.jobs = jobs;
        this.policies = policies;
        this.clock = clock;
    }

    /**
     * 고친다. {@code editedText}가 {@code null}이면 원문으로 되돌리고, 원문과 같은 글도 되돌리기와 같다.
     *
     * @return 고친 뒤의 상세
     * @throws BusinessException 본문이 틀리면 422 VALIDATION_FAILED, 대상이 없으면 404
     */
    @Transactional
    public HighlightDetail edit(String userPublicId, String highlightPublicId, JsonNode body) {
        Change change = read(body);
        long userId = queries.userId(userPublicId);
        Highlight h = highlights
                .findTargetForUpdate(highlightPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        boolean revert = change.text() == null || change.text().equals(h.text());
        String editedText = revert ? null : change.text();
        String editMethod = revert ? null : change.method();
        String before = h.shownText();
        String after = revert ? h.text() : editedText;
        boolean shownChanged = !Objects.equals(before, after);
        long id = h.id();
        highlights.writeEdit(id, editedText, editMethod, shownChanged, clock.instant());
        if (shownChanged) {
            jobs.enqueueEmbedHighlight(id);
        }
        Highlight edited = highlights.findById(id).orElseThrow();
        return queries.detail(userId, edited);
    }

    /** 본문 검사. {@code text}가 {@code null}이면 되돌리기다 */
    private Change read(JsonNode body) {
        if (body == null || !body.isObject() || !body.has("editedText")) {
            throw invalid("editedText", "editedText를 보내 주세요");
        }
        JsonNode text = body.get("editedText");
        if (text.isNull()) {
            return new Change(null, null);
        }
        if (!text.isString()) {
            throw invalid("editedText", "editedText는 글이나 null이에요");
        }
        String stripped = text.asString().strip();
        int length = stripped.codePointCount(0, stripped.length());
        int max = policies.highlightEditMaxLength();
        if (length < 1 || length > max) {
            throw invalid("editedText", "고친 글은 1자부터 " + max + "자까지예요");
        }
        JsonNode method = body.get("editMethod");
        if (method == null
                || !method.isString()
                || !(MANUAL.equals(method.asString()) || AI.equals(method.asString()))) {
            throw invalid("editMethod", "editMethod는 manual이나 ai만 보낼 수 있어요");
        }
        return new Change(stripped, method.asString());
    }

    private static BusinessException invalid(String field, String message) {
        return new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of(field, message)));
    }

    private record Change(String text, String method) {}
}
