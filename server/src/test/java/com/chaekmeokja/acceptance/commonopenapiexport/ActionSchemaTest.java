package com.chaekmeokja.acceptance.commonopenapiexport;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.commonopenapiexport.SchemaSetup.Completed;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.FakeActionSuggester.Suggestion;
import com.chaekmeokja.acceptance.support.NoRetryApi;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * 실제 해보기 상세({@code GET /actions/{actionId}}) 응답이 저장소 OpenAPI 문서의 스키마에 맞고, 출처 문장을 지운 해보기의 출처 줄
 * ({@code highlightId}·{@code text}가 null, {@code deleted: true})도 맞는다(docs/work/2026-11-08-common-openapi-export/spec.md V12,
 * V13). 해보기는 LLM 제안을 받아 저장해야 생기므로, 바깥 경계인 LLM만 가짜로 바꾼 기존 바탕 {@link ActionLlmTest}를 쓴다.
 * 스키마 이름은 문서의 경로 200 응답과 {@code $ref}에서 읽는다.
 */
class ActionSchemaTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("API-03 V12 출처 문장이 있는 해보기의 실제 GET /actions/{actionId} 응답 → 스키마 검증 통과 / 대조: sources를 지운 본문 → 검증 실패")
	void actionMatchesSchema() {
		TestUser user = signUp();
		Saved saved = savedAction(user, "출처가 있는 해보기 책", List.of("출처 첫 문장", "출처 둘째 문장"));

		JsonNode body = SchemaSetup.action(user, saved.actionId());
		assertThat(body.get("sources")).hasSize(2);
		assertThat(body.get("sources").get(0).get("highlightId").asString()).isEqualTo(saved.highlightIds().get(0));
		assertThat(body.get("sources").get(0).get("deleted").asBoolean()).isFalse();

		ObjectNode document = OpenApiSchemas.document();
		String schemaName = DocumentSchemas.okResponse(document, "/actions/{actionId}", "get");

		assertThat(OpenApiSchemas.validate(document, schemaName, body)).as("실제 해보기 상세 본문의 검증 오류").isEmpty();

		ObjectNode withoutSources = (ObjectNode) body.deepCopy();
		withoutSources.remove("sources");
		assertThat(OpenApiSchemas.validate(document, schemaName, withoutSources)).as("sources를 지운 본문의 검증 오류")
			.isNotEmpty();
	}

	@Test
	@DisplayName("API-03 V13 출처 문장을 지운 해보기의 실제 GET /actions/{actionId} 응답(highlightId·text null, deleted: true) → 스키마 검증 통과 / 대조: 문서에서 그 칸의 null 허용을 뺀 스키마 → 검증 실패")
	void deletedSourceMatchesSchema() {
		TestUser user = signUp();
		Saved saved = savedAction(user, "출처가 지워지는 해보기 책", List.of("지울 출처 문장", "남을 출처 문장"));
		SchemaSetup.deleteHighlight(user, saved.highlightIds().get(0));

		JsonNode body = SchemaSetup.action(user, saved.actionId());
		JsonNode gone = body.get("sources").get(0);
		assertThat(gone.has("highlightId")).isTrue();
		assertThat(gone.get("highlightId").isNull()).isTrue();
		assertThat(gone.has("text")).isTrue();
		assertThat(gone.get("text").isNull()).isTrue();
		assertThat(gone.get("deleted").asBoolean()).isTrue();

		ObjectNode document = OpenApiSchemas.document();
		String schemaName = DocumentSchemas.okResponse(document, "/actions/{actionId}", "get");

		assertThat(OpenApiSchemas.validate(document, schemaName, body)).as("지운 출처가 있는 해보기 본문의 검증 오류").isEmpty();

		ObjectNode strict = OpenApiSchemas.document();
		String sourceName = DocumentSchemas.propertyRef(strict, schemaName, "sources");
		ObjectNode source = DocumentSchemas.schema(strict, sourceName);
		DocumentSchemas.forbidNull(source, "highlightId");
		DocumentSchemas.forbidNull(source, "text");
		assertThat(OpenApiSchemas.validate(strict, schemaName, body)).as("highlightId·text의 null 허용을 뺀 스키마의 검증 오류")
			.isNotEmpty();
	}

	/** 저장한 해보기와 그 출처 문장 ID(출처 순) */
	private record Saved(String actionId, List<String> highlightIds) {
	}

	/** 이 글들을 확정한 세션에서 LLM이 이 글들을 모두 출처로 단 제안 하나를 주게 해, 그 제안을 저장한다 */
	private Saved savedAction(TestUser user, String bookTitle, List<String> texts) {
		WorkerResults worker = new WorkerResults(dataSource);
		String bookId = SchemaSetup.addBook(user, bookTitle);
		Completed c = SchemaSetup.complete(user, worker, bookId, texts);

		String[] sources = new String[texts.size()];
		for (int i = 0; i < texts.size(); i++) {
			sources[i] = "S" + (i + 1);
		}
		llm().answer(Suggestion.of("출처 문장으로 해 보기", sources));
		JsonNode suggested = expectJson(NoRetryApi.of(user).post()
			.uri("/sessions/{sessionId}/action-suggestions", c.sessionId()).exchange(), 200);
		String suggestionId = suggested.get("suggestions").get(0).get("suggestionId").asString();

		JsonNode finished = expectJson(NoRetryApi.of(user).post()
			.uri("/sessions/{sessionId}/action-suggestions/finish", c.sessionId())
			.header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("accept", List.of(Map.of("suggestionId", suggestionId)))).exchange(), 201);
		return new Saved(finished.get("actions").get(0).get("id").asString(), c.highlightIds());
	}

}
