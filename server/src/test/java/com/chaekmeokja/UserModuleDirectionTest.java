package com.chaekmeokja;

import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;
import static org.assertj.core.api.Assertions.assertThat;

import com.tngtech.archunit.core.domain.JavaClasses;
import com.tngtech.archunit.core.importer.ClassFileImporter;
import com.tngtech.archunit.core.importer.ImportOption;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;

/**
 * 계정 완전 삭제의 모듈 방향( 모듈 사이 지우기, V10).
 * user는 동기 이벤트 {@code AccountPurging}을 내기만 하고 다른 기능 모듈을 모른다. 데이터를 가진 모듈(book·highlight·reminder·event·auth)이
 * user를 알고 그 이벤트를 받는다. common은 열린 공용 모듈이라 셀 때 뺀다.
 */
class UserModuleDirectionTest {

    private static final JavaClasses MAIN = new ClassFileImporter()
            .withImportOption(ImportOption.Predefined.DO_NOT_INCLUDE_TESTS)
            .importPackages("com.chaekmeokja");

    private static final List<String> UNKNOWN_TO_USER =
            List.of("book", "session", "photo", "highlight", "action", "reminder", "event", "auth");

    private static final List<String> KNOW_USER = List.of("book", "highlight", "reminder", "event", "auth");

    private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

    @Test
    @DisplayName(
            "SET-05 V10 모듈 방향: user는 book·session·photo·highlight·action·reminder·event·auth를 모르고, book·highlight·reminder·event·auth는 user를 앎")
    void userDirections() {
        // user는 그 모듈들을 모른다(모듈 단위로도, 클래스 단위로도)
        assertThat(dependencyNames("user")).doesNotContainAnyElementsOf(UNKNOWN_TO_USER);
        noClasses()
                .that()
                .resideInAPackage("com.chaekmeokja.user..")
                .should()
                .dependOnClassesThat()
                .resideInAnyPackage(UNKNOWN_TO_USER.stream()
                        .map(module -> "com.chaekmeokja." + module + "..")
                        .toArray(String[]::new))
                .check(MAIN);

        // 데이터를 가진 모듈은 user를 안다
        for (String module : KNOW_USER) {
            assertThat(dependencyNames(module)).as(module + " → user").contains("user");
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
