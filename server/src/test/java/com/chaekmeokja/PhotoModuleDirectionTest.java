package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;

/**
 * 사진 모듈이 생긴 뒤의 모듈 방향(ADR 0008).
 * photo → session(사진 수, {@code Sessions.addPhoto}), photo → job(분석 작업 넣기)만 있고 거꾸로는 없다.
 */
class PhotoModuleDirectionTest {

    private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

    @Test
    @DisplayName("CAP-04 V34 photo → session, photo → job 방향만 있고, session·job은 photo를 모른다")
    void photoToSessionAndJob() {
        // 대조: 기대야 할 방향은 실제로 있다
        assertThat(dependencyNames("photo")).contains("session", "job");

        assertThat(dependencyNames("session")).doesNotContain("photo");
        assertThat(dependencyNames("job")).doesNotContain("photo");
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
