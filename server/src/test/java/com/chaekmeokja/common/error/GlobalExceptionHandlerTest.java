package com.chaekmeokja.common.error;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.Map;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/**
 * 스프링 컨텍스트 없이 처리기만 붙여 에러 응답 모양을 본다. 실제 서버의 404와 X-Request-Id는 AcceptanceSupportTest가 본다.
 */
class GlobalExceptionHandlerTest {

	private final MockMvc mvc = MockMvcBuilders.standaloneSetup(new FakeController())
		.setControllerAdvice(new GlobalExceptionHandler())
		.build();

	@Test
	@DisplayName("BusinessException → ErrorCode의 HTTP 상태와 { code, message, details }")
	void businessException() throws Exception {
		mvc.perform(get("/conflict"))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.code").value("SESSION_ALREADY_OPEN"))
			.andExpect(jsonPath("$.message").value("이미 읽고 있는 책이 있어요"))
			.andExpect(jsonPath("$.details.sessionId").value("se_1"));
	}

	@Test
	@DisplayName("details가 없으면 빈 객체로 준다")
	void emptyDetails() throws Exception {
		mvc.perform(get("/not-found"))
			.andExpect(status().isNotFound())
			.andExpect(jsonPath("$.code").value("NOT_FOUND"))
			.andExpect(jsonPath("$.details").isMap())
			.andExpect(jsonPath("$.details").isEmpty());
	}

	@Test
	@DisplayName("검증 실패 → 422 VALIDATION_FAILED, details.fields에 칸 이름")
	void validationFailed() throws Exception {
		mvc.perform(post("/validate").contentType(MediaType.APPLICATION_JSON).content("{\"title\":\"\"}"))
			.andExpect(status().isUnprocessableContent())
			.andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
			.andExpect(jsonPath("$.details.fields.title").exists());
	}

	@Test
	@DisplayName("읽을 수 없는 본문 → 400 BAD_REQUEST")
	void unreadableBody() throws Exception {
		mvc.perform(post("/validate").contentType(MediaType.APPLICATION_JSON).content("{"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.code").value("BAD_REQUEST"));
	}

	@Test
	@DisplayName("표에 없는 405(메서드 틀림)도 400 BAD_REQUEST로 모은다")
	void methodNotAllowed() throws Exception {
		mvc.perform(post("/conflict"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.code").value("BAD_REQUEST"));
	}

	@Test
	@DisplayName("예상하지 못한 예외 → 500 INTERNAL, 원인은 응답에 싣지 않는다")
	void unexpected() throws Exception {
		mvc.perform(get("/boom"))
			.andExpect(status().isInternalServerError())
			.andExpect(jsonPath("$.code").value("INTERNAL"))
			.andExpect(jsonPath("$.message").value(ErrorCode.INTERNAL.defaultMessage()));
	}

	@RestController
	static class FakeController {

		@GetMapping("/conflict")
		void conflict() {
			throw new BusinessException(ErrorCode.SESSION_ALREADY_OPEN, Map.of("sessionId", "se_1"));
		}

		@GetMapping("/not-found")
		void notFound() {
			throw new BusinessException(ErrorCode.NOT_FOUND);
		}

		@GetMapping("/boom")
		void boom() {
			throw new IllegalStateException("db password is secret");
		}

		@PostMapping("/validate")
		void validate(@Valid @RequestBody Book book) {
		}

		record Book(@NotBlank String title) {
		}

	}

}
