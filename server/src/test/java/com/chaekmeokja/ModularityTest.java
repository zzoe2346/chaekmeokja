package com.chaekmeokja;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;
import org.springframework.modulith.docs.Documenter;

/**
 * 모듈 사이 경계 검사(ADR 0008). 다른 모듈의 내부 패키지 사용과 순환 참조를 잡는다.
 * 실패하면 규칙을 우회하지 말고 설계를 고친다.
 */
class ModularityTest {

    private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

    @Test
    @DisplayName("모듈 경계를 지킨다")
    void verifiesModuleBoundaries() {
        modules.verify();
    }

    @Test
    @DisplayName("LIB-01 library는 book에 기대고, book은 library를 모른다(서재 홈은 모으기만 한다)")
    void libraryDependsOnBookOnly() {
        assertThat(dependencyNames("library")).contains("book");
        assertThat(dependencyNames("book")).doesNotContain("library");
    }

    private java.util.List<String> dependencyNames(String module) {
        return modules.getModuleByName(module)
                .orElseThrow()
                .getDirectDependencies(modules)
                .uniqueModules()
                .map(m -> m.getIdentifier().toString())
                .toList();
    }

    @Test
    @DisplayName("모듈 관계도를 만든다(build/spring-modulith-docs)")
    void writesDocumentation() {
        new Documenter(modules).writeModulesAsPlantUml().writeIndividualModulesAsPlantUml();
    }
}
