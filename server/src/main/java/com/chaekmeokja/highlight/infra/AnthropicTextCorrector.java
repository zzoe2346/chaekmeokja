package com.chaekmeokja.highlight.infra;

import com.anthropic.models.messages.ContentBlock;
import com.anthropic.models.messages.Message;
import com.anthropic.models.messages.MessageCreateParams;
import com.anthropic.models.messages.TextBlock;
import com.chaekmeokja.common.config.LlmClient;
import com.chaekmeokja.common.config.LlmProperties;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.highlight.application.TextCorrector;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

/**
 * Anthropic으로 문장의 OCR 오타를 고친다(MY-05). 지시문은 시스템 프롬프트에, 사용자 메시지에는 {@code 고칠 글: } 한 줄과 맥락 문장마다
 * {@code 맥락: } 한 줄만 둔다. 글 안의 줄바꿈은 공백으로 바꾼다. 답은 고친 글 그대로다. 글은 로그에 남기지 않고 토큰 수만 남긴다.
 */
@Component
class AnthropicTextCorrector implements TextCorrector {

    private static final Logger log = LoggerFactory.getLogger(AnthropicTextCorrector.class);

    private static final long MAX_TOKENS = 1024;

    private static final String SYSTEM = """
			너는 책 사진에서 글자 인식(OCR)으로 읽은 문장의 오타만 고친다.
			- "고칠 글"만 고친다. "맥락"은 앞뒤 문장이고 고치지 않는다. 뜻을 알아보는 데만 쓴다.
			- 글자 인식으로 생긴 오타, 빠지거나 잘못 붙은 띄어쓰기만 고친다. 표현·말투·문장부호는 바꾸지 않는다.
			- 고칠 것이 없으면 고칠 글을 그대로 낸다.
			- 답은 고친 글 하나만 낸다. 설명, 따옴표, 머리말을 붙이지 않는다.
			""";

    private final LlmClient client;

    private final LlmProperties properties;

    private final PolicyProperties policies;

    AnthropicTextCorrector(LlmClient client, LlmProperties properties, PolicyProperties policies) {
        this.client = client;
        this.properties = properties;
        this.policies = policies;
    }

    @Override
    public String correct(String text, List<String> contexts) {
        var anthropic = client.withTimeout(policies.aiCorrectionTimeout())
                .orElseThrow(() -> new IllegalStateException("chaekmeokja.llm.api-key가 비어 있다"));
        MessageCreateParams params = MessageCreateParams.builder()
                .model(properties.correctionModel())
                .maxTokens(MAX_TOKENS)
                .system(SYSTEM)
                .addUserMessage(userMessage(text, contexts))
                .build();
        Message message = anthropic.messages().create(params);
        log.info(
                "ai correction llm tokens input={} output={}",
                message.usage().inputTokens(),
                message.usage().outputTokens());
        return String.join(
                "",
                message.content().stream()
                        .map(ContentBlock::text)
                        .flatMap(t -> t.stream())
                        .map(TextBlock::text)
                        .toList());
    }

    static String userMessage(String text, List<String> contexts) {
        StringBuilder b = new StringBuilder("고칠 글: ").append(oneLine(text)).append('\n');
        contexts.forEach(c -> b.append("맥락: ").append(oneLine(c)).append('\n'));
        return b.toString();
    }

    private static String oneLine(String text) {
        return text.replaceAll("\\R", " ");
    }
}
