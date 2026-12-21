package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;

/**
 * 되짚어 보기 모듈이 생긴 뒤의 모듈 방향(ADR 0008).
 * review → photo·session·highlight·event, library → review 방향만 있고, session·photo·highlight·event는 review를 모른다.
 * <p>
 * highlight·event 모듈과 library → review는 뒤 단위(완료, 멱등성, 서재 pending)에서 생긴다. 그래서 그 둘은 있으면 review를
 * 모르는지만 보고, 없으면 의존이 없는 것으로 친다. review → photo·session은 조회부터 쓴다.
 */
class ReviewModuleDirectionTest {

    private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

    @Test
    @DisplayName(
            "REV-01 V50 review → photo·session·highlight·event, library → review 방향만 있고, session·photo·highlight·event는 review를 모른다")
    void reviewDependsOnPhotoAndSessionOnly() {
        // 대조: review 모듈이 있고, 기대야 할 방향은 실제로 있다
        assertThat(dependencyNames("review")).contains("photo", "session");
        assertThat(dependencyNames("review")).doesNotContain("library", "book", "job", "auth");

        assertThat(dependencyNames("session")).doesNotContain("review");
        assertThat(dependencyNames("photo")).doesNotContain("review");
        assertThat(dependencyNamesIfPresent("highlight")).doesNotContain("review");
        assertThat(dependencyNamesIfPresent("event")).doesNotContain("review");
    }

    private List<String> dependencyNames(String module) {
        return modules.getModuleByName(module)
                .orElseThrow(() -> new AssertionError("모듈이 없다: " + module))
                .getDirectDependencies(modules)
                .uniqueModules()
                .map(m -> m.getIdentifier().toString())
                .toList();
    }

    /** 뒤 단위에서 생기는 모듈. 아직 없으면 의존도 없다 */
    private List<String> dependencyNamesIfPresent(String module) {
        return modules.getModuleByName(module)
                .map(m -> m.getDirectDependencies(modules)
                        .uniqueModules()
                        .map(d -> d.getIdentifier().toString())
                        .toList())
                .orElse(List.of());
    }
}
