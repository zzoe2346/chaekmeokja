package com.chaekmeokja.highlight.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.error.RateLimitedException;
import com.chaekmeokja.highlight.HighlightContexts;
import com.chaekmeokja.highlight.domain.AiCorrectionUsage;
import com.chaekmeokja.highlight.domain.Highlight;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.DisposableBean;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * AI로 고치기 미리 보기(MY-05, P-MY-02·03·04). 대상 확인과 하루 횟수는 한
 * 트랜잭션에서 먼저 커밋하고(실패도 센다), LLM은 트랜잭션 밖에서 부른다. 저장하지 않는다. 로그에는 문장 ID·성공 여부·지연만 남긴다.
 */
@Service
public class AiCorrectionService implements DisposableBean {

    /** 프롬프트 판. 프롬프트를 바꾸면 올린다 */
    static final String PROMPT_VERSION = "fix-v1";

    /** 길이 차이 기준의 최소 글자 수(P-MY-04 {@code max(5, 길이 × 비율)}) */
    private static final int MIN_CHANGE = 5;

    private static final Logger log = LoggerFactory.getLogger(AiCorrectionService.class);

    private final HighlightQueryService queries;

    private final AiCorrectionUsage usage;

    private final HighlightContexts contexts;

    private final TextCorrector corrector;

    private final PolicyProperties policies;

    private final Clock clock;

    private final TransactionTemplate tx;

    private final ExecutorService calls = Executors.newVirtualThreadPerTaskExecutor();

    AiCorrectionService(
            HighlightQueryService queries,
            AiCorrectionUsage usage,
            HighlightContexts contexts,
            TextCorrector corrector,
            PolicyProperties policies,
            Clock clock,
            TransactionTemplate tx) {
        this.queries = queries;
        this.usage = usage;
        this.contexts = contexts;
        this.corrector = corrector;
        this.policies = policies;
        this.clock = clock;
        this.tx = tx;
    }

    /**
     * @throws BusinessException 대상이 없으면 404(횟수를 세지 않음), 하루 한도면 429 RATE_LIMITED, LLM이 늦거나 실패하면 503
     *     AI_CORRECTION_UNAVAILABLE
     */
    public AiCorrection correct(String userPublicId, String highlightPublicId) {
        Input input = tx.execute(status -> input(userPublicId, highlightPublicId));
        long started = System.nanoTime();
        String answer;
        try {
            answer = call(input);
        } catch (RuntimeException e) {
            log.warn(
                    "ai correction highlight={} ok=false latencyMs={} error={}",
                    input.highlightId(),
                    elapsedMillis(started),
                    e.getClass().getSimpleName());
            throw new BusinessException(ErrorCode.AI_CORRECTION_UNAVAILABLE);
        }
        log.info("ai correction highlight={} ok=true latencyMs={}", input.highlightId(), elapsedMillis(started));
        return checked(input.text(), answer);
    }

    /** 대상과 맥락을 읽고 횟수를 올린다. 한 트랜잭션 */
    private Input input(String userPublicId, String highlightPublicId) {
        long userId = queries.userId(userPublicId);
        Highlight h = queries.target(userId, highlightPublicId);
        Instant now = clock.instant();
        LocalDate today = LocalDate.ofInstant(now, ZoneOffset.UTC);
        if (usage.increment(userId, today, policies.aiCorrectionDailyLimit(), now)
                .isEmpty()) {
            Instant midnight = today.plusDays(1).atStartOfDay(ZoneOffset.UTC).toInstant();
            throw new RateLimitedException(Duration.between(now, midnight).toSeconds());
        }
        List<String> around = Highlight.MANUAL.equals(h.markType()) || h.sentenceStartIdx() == null
                ? List.of()
                : contexts.around(
                        h.imageId(), h.sentenceStartIdx(), h.sentenceEndIdx(), policies.aiCorrectionContextSentences());
        return new Input(h.id(), h.shownText(), around);
    }

    /** 제한 시간({@code ai-correction-timeout}) 안에 답을 받는다. 넘으면 호출을 끊는다 */
    private String call(Input input) {
        Future<String> future = calls.submit(() -> corrector.correct(input.text(), input.contexts()));
        try {
            return future.get(policies.aiCorrectionTimeout().toMillis(), TimeUnit.MILLISECONDS);
        } catch (TimeoutException e) {
            future.cancel(true);
            throw new IllegalStateException("제한 시간 초과", e);
        } catch (ExecutionException e) {
            throw new IllegalStateException("호출 실패", e.getCause());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("기다리다 끊겼다", e);
        }
    }

    /** P-MY-04 검증: 비었거나 같거나 길이가 너무 바뀌면 버린다 */
    private AiCorrection checked(String current, String answer) {
        String suggested = answer == null ? "" : answer.strip();
        int length = length(current);
        double allowed = Math.max(MIN_CHANGE, length * policies.aiCorrectionMaxChangeRatio());
        boolean usable =
                !suggested.isEmpty() && !suggested.equals(current) && Math.abs(length(suggested) - length) <= allowed;
        return usable
                ? new AiCorrection(suggested, true, PROMPT_VERSION)
                : new AiCorrection(current, false, PROMPT_VERSION);
    }

    private static int length(String text) {
        return text.codePointCount(0, text.length());
    }

    private static long elapsedMillis(long started) {
        return TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - started);
    }

    @Override
    public void destroy() {
        calls.shutdownNow();
    }

    private record Input(long highlightId, String text, List<String> contexts) {}
}
