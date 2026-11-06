package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;

/**
 * 해보기 모듈이 생긴 뒤의 모듈 방향(ADR 0008, docs/work/2026-11-05-action-suggest/spec.md "모듈").
 * action → session·highlight·book·user·event, library → action 방향만 있고, 거꾸로는 없다. common은 열린 공용 모듈이라
 * 누구나 쓰므로 action의 의존을 셀 때 뺀다.
 */
class ActionModuleDirectionTest {

	private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

	@Test
	@DisplayName("ACT-07 V59 모듈 경계: action → session·highlight·book·user·event, library → action 방향만. 거꾸로는 없다(ADR 0008 검사)")
	void actionDirections() {
		// 기대야 할 방향은 실제로 있고, action은 그 밖의 기능 모듈을 모른다
		assertThat(dependencyNames("action").stream().filter(name -> !name.equals("common")).toList())
			.containsExactlyInAnyOrder("session", "highlight", "book", "user", "event");
		assertThat(dependencyNames("library")).contains("action");

		// 거꾸로는 없다
		for (String module : List.of("session", "highlight", "book", "user", "event")) {
			assertThat(dependencyNames(module)).as(module + " → action").doesNotContain("action");
		}
	}

	private List<String> dependencyNames(String module) {
		return modules.getModuleByName(module)
			.orElseThrow(() -> new AssertionError("모듈이 없다: " + module))
			.getDirectDependencies(modules)
			.uniqueModules()
			.map(m -> m.getIdentifier().toString())
			.toList();
	}

}
