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
 * 오늘의 복습(reminder) 모듈의 방향(ADR 0008).
 * reminder → user·highlight, library → reminder 방향만 있고, reminder는 library를 모르고 user·highlight는 reminder를 모른다.
 * common은 열린 공용 모듈이라 reminder의 의존을 셀 때 뺀다.
 * <p>
 * library → reminder는 서재의 {@code todayReview}(단위 2)에서 생기므로 여기서는 그 방향이 "있다"고 확인하지 않는다.
 * 클래스는 이름 문자열로만 찾는다(테스트가 구현 형 없이 컴파일되게).
 */
class ReminderModuleDirectionTest {

    private static final JavaClasses MAIN = new ClassFileImporter()
            .withImportOption(ImportOption.Predefined.DO_NOT_INCLUDE_TESTS)
            .importPackages("com.chaekmeokja");

    private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

    @Test
    @DisplayName(
            "RVW-04 V43 모듈 경계: reminder → user·highlight 방향만. reminder는 library를 모르고, user·highlight는 reminder를 모름(ADR 0008 검사)")
    void reminderDirections() {
        // reminder 모듈이 있고, 사용자 설정(user)과 후보 문장(highlight)에 기댄다. 그 밖에는 기대지 않는다
        List<String> reminderDeps = dependencyNames("reminder").stream()
                .filter(name -> !name.equals("common"))
                .toList();
        assertThat(reminderDeps).isSubsetOf("user", "highlight");
        assertThat(reminderDeps).contains("user", "highlight");

        // user·highlight는 reminder를 모른다(모듈 단위로도, 클래스 단위로도)
        for (String module : List.of("user", "highlight")) {
            assertThat(dependencyNames(module)).as(module + " → reminder 없음").doesNotContain("reminder");
        }
        noClasses()
                .that()
                .resideInAnyPackage("com.chaekmeokja.user..", "com.chaekmeokja.highlight..")
                .should()
                .dependOnClassesThat()
                .resideInAPackage("com.chaekmeokja.reminder..")
                .check(MAIN);

        // reminder는 library를 모른다
        noClasses()
                .that()
                .resideInAPackage("com.chaekmeokja.reminder..")
                .should()
                .dependOnClassesThat()
                .resideInAPackage("com.chaekmeokja.library..")
                .check(MAIN);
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
