package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;

/**
 * 독서 세션이 생긴 뒤의 모듈 방향(ADR 0008).
 * library → session → book, library → book만 있고 거꾸로는 없다. 책 상세를 library가 모으는 이유가 이것이다.
 */
class SessionModuleDirectionTest {

    private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

    @Test
    @DisplayName("LIB-04 V24 library → session → book 방향만 있고, book은 session·library를, session은 library를 모른다")
    void libraryToSessionToBook() {
        // 대조: 기대야 할 방향은 실제로 있다
        assertThat(dependencyNames("library")).contains("session", "book");
        assertThat(dependencyNames("session")).contains("book");

        assertThat(dependencyNames("book")).doesNotContain("session", "library");
        assertThat(dependencyNames("session")).doesNotContain("library");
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
