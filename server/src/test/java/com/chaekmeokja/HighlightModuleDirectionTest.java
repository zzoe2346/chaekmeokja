package com.chaekmeokja;

import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;
import static org.assertj.core.api.Assertions.assertThat;

import com.tngtech.archunit.core.domain.JavaClass;
import com.tngtech.archunit.core.domain.JavaClasses;
import com.tngtech.archunit.core.importer.ClassFileImporter;
import com.tngtech.archunit.core.importer.ImportOption;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;

/**
 * 내 문장(highlight) 모듈의 방향(ADR 0008).
 * highlight → session·photo·book·job, review·library → highlight 방향만 있고, highlight는 review·library를 모른다.
 * 거꾸로 불러야 하는 것(교정 맥락)은 highlight가 인터페이스를 두고 다른 모듈이 구현한다. common은 열린 공용 모듈이라
 * highlight의 의존을 셀 때 뺀다.
 * <p>
 * 클래스는 이름 문자열로만 찾는다(테스트가 구현 형 없이 컴파일되게).
 */
class HighlightModuleDirectionTest {

    private static final JavaClasses MAIN = new ClassFileImporter()
            .withImportOption(ImportOption.Predefined.DO_NOT_INCLUDE_TESTS)
            .importPackages("com.chaekmeokja");

    private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

    @Test
    @DisplayName(
            "MY-05 V62 모듈 경계: highlight → session·photo·book·job, review·library → highlight 방향만. highlight는 review·library를 모른다(ADR 0008 검사)")
    void highlightDirections() {
        // highlight가 기대는 것은 이 안이고, 고침·검색·작업 등록이 쓰는 셋은 실제로 있다.
        // user는 허용 목록에 없지만 로그인 사용자의 공개 ID를 내부 ID로 바꾸는 데 쓴다(review와 같다). V62의 뜻은 방향이다
        // (highlight는 review·library를 모른다)
        List<String> highlightDeps = dependencyNames("highlight").stream()
                .filter(name -> !name.equals("common"))
                .toList();
        assertThat(highlightDeps).isSubsetOf("session", "photo", "book", "job", "user");
        assertThat(highlightDeps).contains("session", "book", "job");

        // review·library → highlight
        for (String module : List.of("review", "library")) {
            assertThat(dependencyNames(module)).as(module + " → highlight").contains("highlight");
        }

        // highlight는 review·library를 모른다(클래스 단위로도)
        noClasses()
                .that()
                .resideInAPackage("com.chaekmeokja.highlight..")
                .should()
                .dependOnClassesThat()
                .resideInAnyPackage("com.chaekmeokja.review..", "com.chaekmeokja.library..")
                .check(MAIN);

        // 거꾸로 부르는 길은 highlight의 인터페이스를 다른 모듈이 구현한다
        assertThat(implementorsOf("com.chaekmeokja.highlight.HighlightContexts"))
                .as("HighlightContexts 구현")
                .isNotEmpty()
                .allSatisfy(name -> assertThat(name).startsWith("com.chaekmeokja.review."));

        // 교정기는 highlight application의 인터페이스이고 Anthropic 구현은 highlight infra다
        assertThat(implementorsOf("com.chaekmeokja.highlight.application.TextCorrector"))
                .as("TextCorrector 구현")
                .isNotEmpty()
                .allSatisfy(name -> assertThat(name).startsWith("com.chaekmeokja.highlight.infra."));
    }

    /** 이 이름의 인터페이스를 구현한 메인 클래스 이름들. 인터페이스가 없으면 빈 목록 */
    private static List<String> implementorsOf(String interfaceName) {
        return MAIN.stream()
                .filter(c -> !c.isInterface())
                .filter(c ->
                        c.getAllRawInterfaces().stream().map(JavaClass::getName).anyMatch(interfaceName::equals))
                .map(JavaClass::getName)
                .toList();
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
