package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.addBook;
import static com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.patch;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.ActionListRequests.Saved;
import com.chaekmeokja.acceptance.support.ActionLlmTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 저장한 해보기 문구 고치기(docs/work/2026-11-05-action-suggest/spec.md "PATCH /actions/{actionId}", MY-08).
 * {@code original_content}는 API에 나오지 않아 {@link ActionRows#saved}로 본다.
 */
class My08ActionEditTest extends ActionLlmTest {

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("MY-08 V46 문구 고침 → content 바뀜, original_content 그대로 / 공백만·201자·빈 본문·status: dismissed·status: proposed → 422 VALIDATION_FAILED, 행 그대로")
	void editsContentKeepingOriginal() {
		TestUser me = signUp();
		ActionRows rows = new ActionRows(dataSource);
		String book = addBook(me, "문구를 고치는 책");
		Saved saved = ActionListRequests.save(me, dataSource, llm(), book, "문구를 고치는 책", List.of("LLM이 준 문구"), 1);
		String id = saved.savedIds().get(0);

		JsonNode edited = expectJson(patch(me, id, Map.of("content", "내가 고친 문구")), 200);
		assertThat(edited.get("id").asString()).isEqualTo(id);
		assertThat(edited.get("content").asString()).isEqualTo("내가 고친 문구");
		assertThat(edited.get("status").asString()).isEqualTo("todo");
		assertThat(rows.saved(id).content()).isEqualTo("내가 고친 문구");
		assertThat(rows.saved(id).originalContent()).isEqualTo("LLM이 준 문구");

		ActionRows.Saved before = rows.saved(id);
		List<Map<String, Object>> invalid = List.of(Map.of("content", "   "), Map.of("content", "가".repeat(201)),
				Map.of(), Map.of("status", "dismissed"), Map.of("status", "proposed"));
		for (Map<String, Object> body : invalid) {
			expectError(patch(me, id, body), 422, "VALIDATION_FAILED");
			assertThat(rows.saved(id)).as("본문 %s", body).isEqualTo(before);
		}

		// 대조: 200자는 된다
		String twoHundred = "나".repeat(200);
		JsonNode ok = expectJson(patch(me, id, Map.of("content", twoHundred)), 200);
		assertThat(ok.get("content").asString()).isEqualTo(twoHundred);
		assertThat(rows.saved(id).content()).isEqualTo(twoHundred);
		assertThat(rows.saved(id).originalContent()).isEqualTo("LLM이 준 문구");
	}

}
