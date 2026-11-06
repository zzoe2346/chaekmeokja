package com.chaekmeokja.acceptance.support;

import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Queue;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 해보기 제안 LLM의 가짜(docs/work/2026-11-05-action-suggest/spec.md "Verify" 머리말). 인수 테스트는 실제 Anthropic API를 부를 수
 * 없어서({@code Deferred}) Anthropic Messages API({@code POST /v1/messages})를 흉내 내는 HTTP 서버를 띄우고, 서버가 그 주소를 부르게
 * 한다({@link ActionLlmTest}, 설정 {@code chaekmeokja.llm.base-url}). 서버 클래스는 쓰지 않는다. 서버의 실제 Anthropic 호출 코드(SDK,
 * 프롬프트, 응답 해석)가 그대로 돈다.
 * <p>
 * 받은 요청의 사용자 메시지에서 문장({@code S1: …} 줄), 이미 남긴 제안({@code - …} 줄), 개수({@code 제안은 최대 N개})를 읽어
 * {@link Request}로 남긴다. 서버가 메시지 모양을 바꾸면 이 읽기도 같이 바꾼다. 실패는 HTTP 500({@code api_error})이다.
 * <p>
 * 할 수 있는 것: 정한 답 주기, 답하기 전에 실제 시간으로 기다리기, 실패하기, 테스트가 놓을 때까지 붙잡기, 받은 입력과 호출 수 기록.
 * 제한 시간은 서버가 실제 경과 시간으로 거므로 기다림은 {@link TestClock}이 아니라 실제 시간이다.
 * <p>
 * 한 번만 쓰는 동작({@code …Next})을 차례로 쓰고, 다 쓰면 늘 쓰는 동작({@link #answer}·{@link #failAlways})을 쓴다.
 * 테스트마다 처음으로 돌아가며({@link #reset()}), 처음 동작은 실패다(답을 정하지 않은 테스트가 우연히 통과하지 않게).
 */
public final class FakeActionSuggester {

	private static final FakeActionSuggester SHARED = new FakeActionSuggester();

	private static final Duration HOLD_WAIT = Duration.ofSeconds(10);

	private static final Pattern SENTENCE = Pattern.compile("^S(\\d+): (.*)$");

	private static final Pattern KEPT = Pattern.compile("^- (.*)$");

	private static final Pattern COUNT = Pattern.compile("제안은 최대 (\\d+)개");

	private static final JsonMapper JSON = JsonMapper.builder().build();

	private final Queue<Behavior> next = new ConcurrentLinkedQueue<>();

	private final List<Request> requests = new CopyOnWriteArrayList<>();

	private final List<Hold> holds = new CopyOnWriteArrayList<>();

	private final AtomicInteger calls = new AtomicInteger();

	private final HttpServer server;

	private volatile Behavior always = Behavior.failing();

	private FakeActionSuggester() {
		try {
			server = HttpServer.create(new InetSocketAddress("localhost", 0), 0);
		}
		catch (IOException e) {
			throw new IllegalStateException("가짜 LLM 서버를 띄우지 못했다", e);
		}
		server.createContext("/v1/messages", this::messages);
		// 동시 요청 테스트에서 서버가 LLM을 여러 번 동시에 부르고, 붙잡힌 호출이 스레드를 잡고 있다
		server.setExecutor(Executors.newCachedThreadPool(r -> {
			Thread t = new Thread(r, "fake-llm");
			t.setDaemon(true);
			return t;
		}));
		server.start();
	}

	static FakeActionSuggester shared() {
		return SHARED;
	}

	/** 서버가 부를 주소({@code chaekmeokja.llm.base-url}) */
	String baseUrl() {
		return "http://localhost:" + server.getAddress().getPort();
	}

	/** LLM이 돌려주는 제안 한 개. {@code sources}는 {@code "S1"} 같은 번호 */
	public record Suggestion(String content, List<String> sources) {

		public static Suggestion of(String content, String... sources) {
			return new Suggestion(content, List.of(sources));
		}

	}

	/**
	 * 서버가 LLM에 준 입력. {@code sentences.get(i)}가 번호 {@code S(i+1)}다. {@code body}는 받은 요청 본문 그대로(시스템 프롬프트 포함)
	 */
	public record Request(List<String> sentences, List<String> keptContents, int count, String body) {

		/** 입력에 든 글 모두(문장, 남긴 제안 문구, 요청 본문 전체) */
		public List<String> allTexts() {
			List<String> all = new ArrayList<>(sentences);
			all.addAll(keptContents);
			all.add(body);
			return all;
		}

	}

	/** {@link #holdNext}로 붙잡은 호출. 테스트가 {@link #release()}할 때까지 답하지 않는다 */
	public static final class Hold {

		private final CountDownLatch entered = new CountDownLatch(1);

		private final CountDownLatch released = new CountDownLatch(1);

		/** 서버가 이 호출에 들어올 때까지 기다린다(최대 10초) */
		public void awaitEntered() {
			try {
				if (!entered.await(HOLD_WAIT.toMillis(), TimeUnit.MILLISECONDS)) {
					throw new IllegalStateException("서버가 가짜 LLM을 부르지 않았다");
				}
			}
			catch (InterruptedException e) {
				Thread.currentThread().interrupt();
				throw new IllegalStateException(e);
			}
		}

		/** 붙잡은 호출이 답하게 놓는다 */
		public void release() {
			released.countDown();
		}

	}

	// ---- 동작 정하기 ----

	/** 앞으로 모든 호출이 바로 이 제안들을 돌려준다 */
	public void answer(Suggestion... suggestions) {
		always = Behavior.answering(List.of(suggestions), Duration.ZERO, null);
	}

	/** 앞으로 모든 호출이 이만큼(실제 시간) 기다린 뒤 이 제안들을 돌려준다. 동시 요청이 겹치게 할 때 쓴다 */
	public void answerAfter(Duration delay, Suggestion... suggestions) {
		always = Behavior.answering(List.of(suggestions), delay, null);
	}

	/** 앞으로 모든 호출이 실패한다(HTTP 500) */
	public void failAlways() {
		always = Behavior.failing();
	}

	/** 다음 호출 한 번은 이만큼(실제 시간) 기다린 뒤 이 제안들을 돌려준다 */
	public void delayNext(Duration delay, Suggestion... suggestions) {
		next.add(Behavior.answering(List.of(suggestions), delay, null));
	}

	/** 다음 호출 한 번은 실패한다(HTTP 500) */
	public void failNext() {
		next.add(Behavior.failing());
	}

	/** 다음 호출 한 번은 테스트가 놓을 때까지 붙잡혔다가 이 제안들을 돌려준다 */
	public Hold holdNext(Suggestion... suggestions) {
		Hold hold = new Hold();
		holds.add(hold);
		next.add(Behavior.answering(List.of(suggestions), Duration.ZERO, hold));
		return hold;
	}

	// ---- 기록 ----

	/** 서버가 부른 횟수 */
	public int calls() {
		return calls.get();
	}

	/** 서버가 준 입력, 부른 순서대로 */
	public List<Request> requests() {
		return List.copyOf(requests);
	}

	/** 마지막 입력 */
	public Request lastRequest() {
		if (requests.isEmpty()) {
			throw new IllegalStateException("서버가 가짜 LLM을 부르지 않았다");
		}
		return requests.get(requests.size() - 1);
	}

	void reset() {
		next.clear();
		requests.clear();
		calls.set(0);
		always = Behavior.failing();
		holds.forEach(Hold::release); // 앞 테스트에서 붙잡힌 호출을 풀어 준다
		holds.clear();
	}

	// ---- 서버가 부르는 곳 ----

	private void messages(HttpExchange ex) throws IOException {
		try (ex) {
			String body = new String(ex.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
			calls.incrementAndGet();
			requests.add(parse(body));
			Behavior behavior = next.poll();
			if (behavior == null) {
				behavior = always;
			}
			behavior.await();
			if (behavior.fails()) {
				respond(ex, 500, Map.of("type", "error", "error", Map.of("type", "api_error", "message", "가짜 LLM: 실패")));
				return;
			}
			respond(ex, 200, message(behavior.suggestions()));
		}
	}

	private static Request parse(String body) {
		JsonNode root = JSON.readTree(body);
		StringBuilder text = new StringBuilder();
		for (JsonNode m : root.path("messages")) {
			if (!"user".equals(m.path("role").asString())) {
				continue;
			}
			JsonNode content = m.path("content");
			if (content.isString()) {
				text.append(content.asString());
			}
			else {
				content.forEach(block -> text.append(block.path("text").asString()));
			}
		}
		List<String> sentences = new ArrayList<>();
		List<String> kept = new ArrayList<>();
		int count = 0;
		for (String line : text.toString().split("\n")) {
			Matcher s = SENTENCE.matcher(line);
			Matcher k = KEPT.matcher(line);
			Matcher c = COUNT.matcher(line);
			if (s.matches()) {
				sentences.add(s.group(2));
			}
			else if (k.matches()) {
				kept.add(k.group(1));
			}
			else if (c.find()) {
				count = Integer.parseInt(c.group(1));
			}
		}
		return new Request(List.copyOf(sentences), List.copyOf(kept), count, body);
	}

	/** Anthropic Messages API 응답 모양. 글은 서버가 읽는 JSON 배열 하나 */
	private static Map<String, Object> message(List<Suggestion> suggestions) {
		List<Map<String, Object>> items = suggestions.stream()
			.map(s -> Map.<String, Object>of("content", s.content(), "sources", s.sources()))
			.toList();
		Map<String, Object> text = new LinkedHashMap<>();
		text.put("type", "text");
		text.put("text", JSON.writeValueAsString(items));
		text.put("citations", null);
		Map<String, Object> usage = new LinkedHashMap<>();
		usage.put("input_tokens", 10);
		usage.put("output_tokens", 10);
		usage.put("cache_creation_input_tokens", null);
		usage.put("cache_read_input_tokens", null);
		usage.put("server_tool_use", null);
		usage.put("service_tier", null);
		Map<String, Object> m = new LinkedHashMap<>();
		m.put("id", "msg_fake");
		m.put("type", "message");
		m.put("role", "assistant");
		m.put("model", "fake");
		m.put("content", List.of(text));
		m.put("stop_reason", "end_turn");
		m.put("stop_sequence", null);
		m.put("container", null);
		m.put("usage", usage);
		return m;
	}

	private static void respond(HttpExchange ex, int status, Object body) throws IOException {
		byte[] bytes = JSON.writeValueAsBytes(body);
		ex.getResponseHeaders().set("Content-Type", "application/json");
		ex.sendResponseHeaders(status, bytes.length);
		try (OutputStream out = ex.getResponseBody()) {
			out.write(bytes);
		}
		catch (IOException e) {
			// 서버가 제한 시간이 지나 먼저 끊었다
		}
	}

	private record Behavior(boolean fails, List<Suggestion> suggestions, Duration delay, Hold hold) {

		static Behavior failing() {
			return new Behavior(true, List.of(), Duration.ZERO, null);
		}

		static Behavior answering(List<Suggestion> suggestions, Duration delay, Hold hold) {
			return new Behavior(false, suggestions, delay, hold);
		}

		void await() {
			try {
				if (hold != null) {
					hold.entered.countDown();
					if (!hold.released.await(HOLD_WAIT.toMillis(), TimeUnit.MILLISECONDS)) {
						throw new IllegalStateException("가짜 LLM: 테스트가 붙잡은 호출을 놓지 않았다");
					}
				}
				if (!delay.isZero()) {
					Thread.sleep(delay.toMillis());
				}
			}
			catch (InterruptedException e) {
				Thread.currentThread().interrupt();
				throw new IllegalStateException("가짜 LLM: 기다리다 끊겼다", e);
			}
		}

	}

}
