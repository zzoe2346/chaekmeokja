package com.chaekmeokja.common.error;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * ErrorCode가 API 계약(conventions.md "에러 코드" 표)과 1:1인지 본다. 표가 바뀌면 이 테스트가 enum도 고치라고 알린다.
 */
class ErrorCodeDocTest {

	private static final Path CONVENTIONS = Path.of("../docs/dev/api/conventions.md");

	// | 409 | `SESSION_ALREADY_OPEN` | ...
	private static final Pattern ROW = Pattern.compile("^\\|\\s*(\\d{3})\\s*\\|\\s*`([A-Z_]+)`\\s*\\|", Pattern.MULTILINE);

	@Test
	@DisplayName("ErrorCode의 code와 HTTP 상태가 conventions.md 에러 표와 같다(INTERNAL은 표 위 문장에 있다)")
	void matchesConventionsTable() throws IOException {
		String doc = Files.readString(CONVENTIONS);
		String section = doc.substring(doc.indexOf("## 에러 코드"), doc.indexOf("## 앱 설정"));

		Map<String, Integer> documented = new LinkedHashMap<>();
		Matcher m = ROW.matcher(section);
		while (m.find()) {
			documented.put(m.group(2), Integer.parseInt(m.group(1)));
		}
		// "표에 없는 서버 오류는 `500 INTERNAL`"
		assertThat(section).contains("`500 INTERNAL`");
		documented.put("INTERNAL", 500);

		Map<String, Integer> inCode = Arrays.stream(ErrorCode.values())
			.collect(Collectors.toMap(Enum::name, c -> c.status().value(), (a, b) -> a, LinkedHashMap::new));

		assertThat(inCode).containsExactlyInAnyOrderEntriesOf(documented);
	}

	@Test
	@DisplayName("모든 ErrorCode에 화면에 띄울 기본 문구가 있다")
	void everyCodeHasMessage() {
		assertThat(ErrorCode.values()).allSatisfy(c -> assertThat(c.defaultMessage()).isNotBlank());
	}

}
