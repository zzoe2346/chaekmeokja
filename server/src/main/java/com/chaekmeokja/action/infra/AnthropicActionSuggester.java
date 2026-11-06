package com.chaekmeokja.action.infra;

import java.util.ArrayList;
import java.util.List;

import com.anthropic.client.AnthropicClient;
import com.anthropic.client.okhttp.AnthropicOkHttpClient;
import com.anthropic.models.messages.ContentBlock;
import com.anthropic.models.messages.Message;
import com.anthropic.models.messages.MessageCreateParams;
import com.anthropic.models.messages.TextBlock;
import com.chaekmeokja.action.application.ActionSuggester;
import com.chaekmeokja.action.application.SuggestedAction;
import com.chaekmeokja.action.application.SuggestionRequest;
import com.chaekmeokja.common.config.PolicyProperties;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.DisposableBean;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Anthropic 공식 Java SDK로 해보기 제안을 받는다(spec R1). SDK 재시도는 0번, SDK 제한 시간은 {@code action-llm-timeout}.
 * 문장 글과 응답 글은 로그에 남기지 않고 토큰 수만 남긴다. 키가 비면 부르지 않고 실패한다.
 */
@Component
class AnthropicActionSuggester implements ActionSuggester, DisposableBean {

	private static final Logger log = LoggerFactory.getLogger(AnthropicActionSuggester.class);

	private static final long MAX_TOKENS = 1024;

	private static final String SYSTEM = """
			너는 독서 앱에서 사용자가 책에서 남긴 문장을 보고, 생활에서 바로 해 볼 수 있는 작은 일을 제안한다.
			- 제안은 최대 %d개다. 문장에 근거가 약하면 더 적게 내고, 억지로 채우지 않는다.
			- 제안마다 근거 문장 번호를 1~3개 붙인다. 준 번호(S1, S2 …)만 쓴다.
			- 문구는 한국어 한 문장, %d자 안이다.
			- 이미 남긴 제안이 있으면 그것과 겹치지 않게 한다.
			- 답은 JSON 배열 하나만 낸다: [{"content": "…", "sources": ["S1"]}]
			""";

	private final AnthropicClient client;

	private final LlmProperties properties;

	private final PolicyProperties policies;

	private final JsonMapper json;

	AnthropicActionSuggester(LlmProperties properties, PolicyProperties policies, JsonMapper json) {
		this.properties = properties;
		this.policies = policies;
		this.json = json;
		this.client = properties.apiKey().isBlank() ? null
				: AnthropicOkHttpClient.builder()
					.apiKey(properties.apiKey())
					.baseUrl(properties.baseUrl())
					.maxRetries(0)
					.timeout(policies.actionLlmTimeout())
					.build();
	}

	@Override
	public List<SuggestedAction> suggest(SuggestionRequest request) {
		if (client == null) {
			throw new IllegalStateException("chaekmeokja.llm.api-key가 비어 있다");
		}
		MessageCreateParams params = MessageCreateParams.builder()
			.model(properties.actionModel())
			.maxTokens(MAX_TOKENS)
			.system(SYSTEM.formatted(request.count(), policies.actionContentMaxLength()))
			.addUserMessage(userMessage(request))
			.build();
		Message message = client.messages().create(params);
		log.info("action llm tokens input={} output={}", message.usage().inputTokens(), message.usage().outputTokens());
		String text = String.join("", message.content()
			.stream()
			.map(ContentBlock::text)
			.flatMap(t -> t.stream())
			.map(TextBlock::text)
			.toList());
		return parse(text);
	}

	private static String userMessage(SuggestionRequest request) {
		StringBuilder b = new StringBuilder("남긴 문장:\n");
		for (int i = 0; i < request.sentences().size(); i++) {
			b.append('S').append(i + 1).append(": ").append(request.sentences().get(i)).append('\n');
		}
		if (!request.keptContents().isEmpty()) {
			b.append("\n이미 남긴 제안(겹치지 않게):\n");
			request.keptContents().forEach(c -> b.append("- ").append(c).append('\n'));
		}
		b.append("\n제안은 최대 ").append(request.count()).append("개.");
		return b.toString();
	}

	/** 응답 글에서 JSON 배열을 읽는다. 모양이 틀린 항목은 서버 검증이 버린다 */
	private List<SuggestedAction> parse(String text) {
		int start = text.indexOf('[');
		int end = text.lastIndexOf(']');
		if (start < 0 || end < start) {
			throw new IllegalStateException("LLM 응답에 JSON 배열이 없다");
		}
		JsonNode array = json.readTree(text.substring(start, end + 1));
		List<SuggestedAction> suggestions = new ArrayList<>();
		for (JsonNode node : array) {
			List<String> sources = new ArrayList<>();
			node.path("sources").forEach(s -> sources.add(s.isString() ? s.asString() : null));
			JsonNode content = node.path("content");
			suggestions.add(new SuggestedAction(content.isString() ? content.asString() : null, sources));
		}
		return suggestions;
	}

	@Override
	public void destroy() {
		if (client != null) {
			client.close();
		}
	}

}
