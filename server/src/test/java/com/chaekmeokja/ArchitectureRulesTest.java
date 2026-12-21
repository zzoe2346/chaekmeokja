package com.chaekmeokja;

import static com.tngtech.archunit.base.DescribedPredicate.not;
import static com.tngtech.archunit.core.domain.JavaClass.Predicates.resideInAPackage;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.classes;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.methods;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noMethods;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.tngtech.archunit.base.DescribedPredicate;
import com.tngtech.archunit.core.domain.JavaAnnotation;
import com.tngtech.archunit.core.domain.JavaClass;
import com.tngtech.archunit.core.domain.JavaClasses;
import com.tngtech.archunit.core.domain.JavaMethod;
import com.tngtech.archunit.core.domain.JavaMethodCall;
import com.tngtech.archunit.core.domain.JavaModifier;
import com.tngtech.archunit.core.domain.properties.HasAnnotations;
import com.tngtech.archunit.core.importer.ClassFileImporter;
import com.tngtech.archunit.core.importer.ImportOption;
import com.tngtech.archunit.lang.ArchCondition;
import com.tngtech.archunit.lang.ArchRule;
import com.tngtech.archunit.lang.ConditionEvents;
import com.tngtech.archunit.lang.SimpleConditionEvent;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.Disabled;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.RepeatedTest;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * Spring Modulith가 못 보는 규칙(ADR 0008). 아직 기능 패키지가 없어 대상이 비어도 통과하게 둔 규칙이 있다
 * ({@code allowEmptyShould}). 첫 기능(auth)이 들어오면 빼는 것을 검토한다.
 * 실패하면 규칙을 우회하지 말고 설계를 고친다. 규칙이 맞지 않으면 멈추고 묻는다.
 */
class ArchitectureRulesTest {

    private static final String ROOT = "com.chaekmeokja";
    private static final String ACCEPTANCE = ROOT + ".acceptance..";
    private static final String ACCEPTANCE_SUPPORT = ROOT + ".acceptance.support..";

    private static final DescribedPredicate<JavaMethod> TEST_METHOD = DescribedPredicate.describe(
            "테스트 메서드(@Test·@ParameterizedTest·@RepeatedTest)",
            m -> m.isAnnotatedWith(Test.class)
                    || m.isAnnotatedWith(ParameterizedTest.class)
                    || m.isAnnotatedWith(RepeatedTest.class));

    private static final JavaClasses MAIN = new ClassFileImporter()
            .withImportOption(ImportOption.Predefined.DO_NOT_INCLUDE_TESTS)
            .importPackages(ROOT);

    private static final JavaClasses TESTS = new ClassFileImporter()
            .withImportOption(ImportOption.Predefined.ONLY_INCLUDE_TESTS)
            .importPackages(ROOT);

    @Test
    @DisplayName("domain은 infra를 모른다")
    void domainDoesNotDependOnInfra() {
        noClasses()
                .that()
                .resideInAPackage("..domain..")
                .should()
                .dependOnClassesThat()
                .resideInAPackage("..infra..")
                .allowEmptyShould(true)
                .check(MAIN);
    }

    @Test
    @DisplayName("api는 Repository를 직접 쓰지 않는다(application 서비스를 거친다)")
    void apiDoesNotUseRepositories() {
        noClasses()
                .that()
                .resideInAPackage("..api..")
                .should()
                .dependOnClassesThat()
                .areAssignableTo(org.springframework.data.repository.Repository.class)
                .orShould()
                .dependOnClassesThat()
                .areAnnotatedWith(org.springframework.stereotype.Repository.class)
                .allowEmptyShould(true)
                .check(MAIN);
    }

    @Test
    @DisplayName("엔티티·임베디드·상위 매핑 클래스에 public setter가 없다(상태 변경은 의도가 드러나는 메서드로)")
    void entitiesHaveNoPublicSetters() {
        methods()
                .that()
                .areDeclaredInClassesThat()
                .areAnnotatedWith(jakarta.persistence.Entity.class)
                .or()
                .areDeclaredInClassesThat()
                .areAnnotatedWith(jakarta.persistence.Embeddable.class)
                .or()
                .areDeclaredInClassesThat()
                .areAnnotatedWith(jakarta.persistence.MappedSuperclass.class)
                .should(notBePublicSetter())
                .because("Lombok @Setter는 컴파일 뒤 남지 않으므로 결과물인 public set… 메서드를 본다")
                .allowEmptyShould(true)
                .check(MAIN);
    }

    @Test
    @DisplayName("common은 다른 기능 모듈을 참조하지 않는다(열린 모듈이라 Modulith가 못 잡는다)")
    void commonDoesNotDependOnFeatureModules() {
        noClasses()
                .that()
                .resideInAPackage(ROOT + ".common..")
                .should()
                .dependOnClassesThat(resideInAPackage(ROOT + "..").and(not(resideInAPackage(ROOT + ".common.."))))
                .check(MAIN);
    }

    // ── 서버 코딩 규칙을 옮긴 것. 규칙마다 archfixture의 일부러 어긴 견본으로 규칙 자체도 시험한다 ──

    private static final JavaClasses FIXTURES = new ClassFileImporter().importPackages("archfixture");

    private static final String TRANSACTIONAL = "org.springframework.transaction.annotation.Transactional";

    private static final String JAKARTA_TRANSACTIONAL = "jakarta.transaction.Transactional";

    /** 매핑 경로의 버전 마디(/v1, v2/…). 버전은 ApiPathConfig가 붙인다 */
    private static final Pattern VERSION_SEGMENT = Pattern.compile("(^|/)v\\d+(/|$)");

    private static final ArchRule NO_VERSION_IN_MAPPINGS = classes()
            .that()
            .areAnnotatedWith(org.springframework.web.bind.annotation.RestController.class)
            .or()
            .areAnnotatedWith(org.springframework.stereotype.Controller.class)
            .should(notMapVersionedPaths())
            .because("버전은 common.web.ApiPathConfig가 @RestController에 붙인다. 컨트롤러에 또 쓰면 /v1/v1이 된다");

    private static final ArchRule NO_ENTITIES_IN_API_RESPONSES = methods()
            .that()
            .areDeclaredInClassesThat()
            .areAnnotatedWith(org.springframework.web.bind.annotation.RestController.class)
            .and(DescribedPredicate.describe(
                    "요청 매핑(@GetMapping 등)이 있는 메서드",
                    (JavaMethod m) -> m.getAnnotations().stream().anyMatch(ArchitectureRulesTest::isRequestMapping)))
            .should(notExposeEntities())
            .because("엔티티를 내보내면 테이블 모양이 API 계약이 된다. 응답 record로 옮겨 돌려준다");

    private static final ArchRule TRANSACTIONAL_CLASSES_ONLY_IN_APPLICATION = noClasses()
            .that()
            .resideOutsideOfPackage("..application..")
            .should()
            .beAnnotatedWith(TRANSACTIONAL)
            .orShould()
            .beAnnotatedWith(JAKARTA_TRANSACTIONAL)
            .because("트랜잭션 경계는 application 서비스에 둔다. 컨트롤러·리포지토리·도메인에 두지 않는다");

    private static final ArchRule TRANSACTIONAL_METHODS_ONLY_IN_APPLICATION = noMethods()
            .that()
            .areDeclaredInClassesThat()
            .resideOutsideOfPackage("..application..")
            .should()
            .beAnnotatedWith(TRANSACTIONAL)
            .orShould()
            .beAnnotatedWith(JAKARTA_TRANSACTIONAL)
            .because("트랜잭션 경계는 application 서비스에 둔다. 컨트롤러·리포지토리·도메인에 두지 않는다");

    private static final ArchRule TIME_ONLY_FROM_CLOCK = noClasses()
            .that()
            .doNotHaveFullyQualifiedName("com.chaekmeokja.common.config.ClockConfig")
            .should()
            .callMethod(java.time.Instant.class, "now")
            .orShould()
            .callMethod(java.time.LocalDate.class, "now")
            .orShould()
            .callMethod(java.time.LocalDateTime.class, "now")
            .orShould()
            .callMethod(java.time.LocalTime.class, "now")
            .orShould()
            .callMethod(java.time.OffsetDateTime.class, "now")
            .orShould()
            .callMethod(java.time.ZonedDateTime.class, "now")
            .orShould()
            .callMethod(java.time.Clock.class, "systemUTC")
            .orShould()
            .callMethod(java.time.Clock.class, "systemDefaultZone")
            .because("현재 시각은 주입한 Clock(common.config.ClockConfig)에서 얻는다. 테스트가 시계를 움직일 수 있어야 한다");

    @Test
    @DisplayName("컨트롤러 매핑 경로에 /v1 같은 버전이 없다")
    void controllerMappingsHaveNoVersion() {
        NO_VERSION_IN_MAPPINGS.check(MAIN);
    }

    @Test
    @DisplayName("컨트롤러가 돌려주는 타입(감싼 record·목록 안까지)에 엔티티가 없다")
    void apiResponsesHaveNoEntities() {
        NO_ENTITIES_IN_API_RESPONSES.check(MAIN);
    }

    @Test
    @DisplayName("@Transactional은 application 패키지에만 있다")
    void transactionalOnlyInApplication() {
        TRANSACTIONAL_CLASSES_ONLY_IN_APPLICATION.check(MAIN);
        TRANSACTIONAL_METHODS_ONLY_IN_APPLICATION.check(MAIN);
    }

    @Test
    @DisplayName("현재 시각은 Clock에서 얻는다(Instant.now()·Clock.systemUTC() 직접 호출 금지, ClockConfig 빼고)")
    void currentTimeOnlyFromClock() {
        TIME_ONLY_FROM_CLOCK.check(MAIN);
    }

    @Test
    @DisplayName("코딩 규칙 4개 자체: 일부러 어긴 견본은 잡고, 지킨 견본은 지나간다")
    void codingRulesCatchViolations() {
        assertThatThrownBy(() -> NO_VERSION_IN_MAPPINGS.check(FIXTURES))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining("VersionedClassController")
                .hasMessageContaining("VersionedMethodController")
                .message()
                .doesNotContain("GoodController");
        assertThatThrownBy(() -> NO_ENTITIES_IN_API_RESPONSES.check(FIXTURES))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining("EntityReturningController")
                .hasMessageContaining("EntityWrappingController")
                .message()
                .doesNotContain("GoodController");
        assertThatThrownBy(() -> TRANSACTIONAL_CLASSES_ONLY_IN_APPLICATION.check(FIXTURES))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining("TransactionalOutsideApplication");
        assertThatThrownBy(() -> TRANSACTIONAL_METHODS_ONLY_IN_APPLICATION.check(FIXTURES))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining("TransactionalMethodOutsideApplication");
        assertThatThrownBy(() -> TIME_ONLY_FROM_CLOCK.check(FIXTURES))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining("CallsInstantNow")
                .hasMessageContaining("MakesSystemClock")
                .message()
                .doesNotContain("UsesInjectedClock");
    }

    @Test
    @DisplayName("인수 테스트는 acceptance.support 밖의 서버 클래스를 import하지 않는다(HTTP 수준 명세)")
    void acceptanceTestsUseOnlySupport() {
        noClasses()
                .that()
                .resideInAPackage(ACCEPTANCE)
                .and()
                .resideOutsideOfPackage(ACCEPTANCE_SUPPORT)
                .should()
                .dependOnClassesThat(resideInAPackage(ROOT + "..").and(not(resideInAPackage(ACCEPTANCE))))
                .allowEmptyShould(true)
                .check(TESTS);
    }

    @Test
    @DisplayName("인수 테스트는 건너뛰지 않는다(@Disabled·조건부 실행·assume 금지)")
    void acceptanceTestsAreNeverSkipped() {
        noClasses()
                .that()
                .resideInAPackage(ACCEPTANCE)
                .should()
                .dependOnClassesThat()
                .areAssignableTo(Disabled.class)
                .orShould()
                .dependOnClassesThat()
                .resideInAPackage("org.junit.jupiter.api.condition..")
                .orShould()
                .dependOnClassesThat()
                .areAssignableTo(Assumptions.class)
                .because("건너뛴 테스트는 아무것도 확인하지 않는데 초록으로 남는다")
                .check(TESTS);
    }

    @Test
    @DisplayName("인수 테스트 메서드에는 @DisplayName이 있다(이름이 기능 ID와 기대 결과를 말한다)")
    void acceptanceTestsHaveDisplayName() {
        methods()
                .that()
                .areDeclaredInClassesThat()
                .resideInAPackage(ACCEPTANCE)
                .and(TEST_METHOD)
                .should()
                .beAnnotatedWith(DisplayName.class)
                .check(TESTS);
    }

    @Test
    @DisplayName("인수 테스트 메서드는 끝까지 가는 단언을 하나 이상 부른다")
    void acceptanceTestsAssertSomething() {
        methods()
                .that()
                .areDeclaredInClassesThat()
                .resideInAPackage(ACCEPTANCE)
                .and(TEST_METHOD)
                .should(callAnAssertion())
                .check(TESTS);
    }

    @Test
    @DisplayName("인수 테스트 메서드는 최상위 클래스나 @Nested 클래스에 있다(그 밖의 안쪽 클래스는 JUnit이 돌리지 않는다)")
    void acceptanceTestsAreDiscoverable() {
        methods()
                .that()
                .areDeclaredInClassesThat()
                .resideInAPackage(ACCEPTANCE)
                .and(TEST_METHOD)
                .should(beDeclaredInTopLevelOrNestedClass())
                .check(TESTS);
    }

    @Test
    @DisplayName("인수 테스트는 확장·목·설정 바꾸기를 쓰지 않는다(@ExtendWith·@RegisterExtension·@MockitoBean·@TestConfiguration·@Primary)")
    void acceptanceTestsDoNotReplaceTheServer() {
        noClasses()
                .that()
                .resideInAPackage(ACCEPTANCE)
                .and()
                .resideOutsideOfPackage(ACCEPTANCE_SUPPORT)
                .should()
                .dependOnClassesThat()
                .areAssignableTo(org.junit.jupiter.api.extension.ExtendWith.class)
                .orShould()
                .dependOnClassesThat()
                .areAssignableTo(org.junit.jupiter.api.extension.RegisterExtension.class)
                .orShould()
                .dependOnClassesThat()
                .resideInAPackage("org.springframework.test.context.bean.override..")
                .orShould()
                .dependOnClassesThat()
                .areAssignableTo(org.springframework.boot.test.context.TestConfiguration.class)
                .orShould()
                .dependOnClassesThat()
                .areAssignableTo(org.springframework.context.annotation.Primary.class)
                .because("판정을 끄는 확장이나 서버 일부를 바꾸는 목은 HTTP 수준 명세를 깬다. 바깥 경계 흉내는 support에 둔다")
                .check(TESTS);
    }

    @Test
    @DisplayName("인수 테스트 클래스는 AcceptanceTest를 상속한다(실제 서버로 부른다)")
    void acceptanceTestsExtendAcceptanceTest() {
        com.tngtech.archunit.lang.syntax.ArchRuleDefinition.classes()
                .that()
                .resideInAPackage(ACCEPTANCE)
                .and()
                .resideOutsideOfPackage(ACCEPTANCE_SUPPORT)
                .and(DescribedPredicate.describe(
                        "테스트 메서드가 있는 클래스",
                        (JavaClass c) -> c.getMethods().stream().anyMatch(TEST_METHOD)))
                .should()
                .beAssignableTo(com.chaekmeokja.acceptance.support.AcceptanceTest.class)
                .check(TESTS);
    }

    @Test
    @DisplayName("단언 규칙 자체: 시작만 하고 끝내지 않은 단언은 단언으로 치지 않는다")
    void assertionRuleRecognizesTerminalAssertionsOnly() {
        JavaClass fixtures =
                new ClassFileImporter().importClasses(AssertionFixtures.class).get(AssertionFixtures.class);
        List<String> asserting = fixtures.getMethods().stream()
                .filter(m -> !m.getModifiers().contains(JavaModifier.PRIVATE))
                .filter(m -> asserts(m, 1, new HashSet<>()))
                .map(JavaMethod::getName)
                .sorted()
                .toList();

        assertThat(asserting)
                .containsExactly(
                        "assertjFinished", "junitAssertion", "privateHelper", "statusChecked", "supportHelper");
    }

    /**
     * 끝까지 가는 단언만 센다. {@code assertThat(x)}나 {@code expectStatus()}처럼 단언을 시작만 하고 확인하지 않는 호출은 세지 않는다.
     * 바이트코드로 보므로 주석이나 문자열의 "assertThat"에 속지 않는다. 같은 클래스 private 도우미는 한 단계까지 따라간다.
     * 단언이 "의미 있는지"(이름과 맞는지)는 리뷰가 본다.
     */
    static boolean isAssertion(JavaMethodCall call) {
        JavaClass owner = call.getTargetOwner();
        String name = call.getTarget().getName();
        String pkg = owner.getPackageName();
        if (owner.isEquivalentTo(Assertions.class)) {
            return name.startsWith("assert") || name.equals("fail");
        }
        if (pkg.startsWith("org.assertj")) {
            // assertThat(x)는 Assertions 소유라 세지 않는다. 그 뒤 Assert 타입의 확인 메서드를 불러야 한다(설명 붙이기는 빼고)
            return owner.isAssignableTo(org.assertj.core.api.Assert.class) && !ASSERTJ_NOT_CHECKING.contains(name);
        }
        if (pkg.equals("org.springframework.test.web.servlet.client")) {
            if (owner.getSimpleName().endsWith("Assertions")) {
                return true;
            }
            return TERMINAL_CLIENT_METHOD.matcher(name).matches();
        }
        if (pkg.startsWith(ROOT + ".acceptance.support")) {
            return name.startsWith("expect") || name.startsWith("assert");
        }
        return false;
    }

    private static final Set<String> ASSERTJ_NOT_CHECKING = Set.of(
            "as",
            "describedAs",
            "withFailMessage",
            "overridingErrorMessage",
            "withRepresentation",
            "usingComparator",
            "usingDefaultComparator",
            "extracting");

    // RestTestClient의 BodySpec·BodyContentSpec에서 실제로 확인하는 메서드(jsonPath·returnResult 같은 중간 단계는 뺀다)
    private static final Pattern TERMINAL_CLIENT_METHOD = Pattern.compile("is[A-Z].*|isEqualTo|value|json|xml|isEmpty");

    private static ArchCondition<JavaMethod> callAnAssertion() {
        return new ArchCondition<>("끝까지 가는 단언(isOk·isEqualTo·expectError 등)을 하나 이상 부른다") {
            @Override
            public void check(JavaMethod method, ConditionEvents events) {
                if (!asserts(method, 1, new HashSet<>())) {
                    events.add(SimpleConditionEvent.violated(
                            method, method.getFullName() + " 에 단언이 없다 (" + method.getSourceCodeLocation() + ")"));
                }
            }
        };
    }

    private static boolean asserts(JavaMethod method, int depth, Set<JavaMethod> seen) {
        if (!seen.add(method)) {
            return false;
        }
        for (JavaMethodCall call : method.getMethodCallsFromSelf()) {
            if (isAssertion(call)) {
                return true;
            }
            if (depth > 0 && call.getTargetOwner().equals(method.getOwner())) {
                for (JavaMethod helper :
                        call.getTarget().resolveMember().stream().toList()) {
                    if (helper.getModifiers().contains(JavaModifier.PRIVATE) && asserts(helper, depth - 1, seen)) {
                        return true;
                    }
                }
            }
        }
        return false;
    }

    private static ArchCondition<JavaMethod> beDeclaredInTopLevelOrNestedClass() {
        return new ArchCondition<>("최상위 클래스나 @Nested 클래스에 있다") {
            @Override
            public void check(JavaMethod method, ConditionEvents events) {
                JavaClass owner = method.getOwner();
                boolean ok = owner.isTopLevelClass()
                        || (owner.isNestedClass()
                                && !owner.getModifiers().contains(JavaModifier.STATIC)
                                && owner.isAnnotatedWith(org.junit.jupiter.api.Nested.class));
                if (!ok) {
                    events.add(SimpleConditionEvent.violated(
                            method,
                            method.getFullName() + " 는 JUnit이 찾지 못하는 클래스에 있다 (" + method.getSourceCodeLocation()
                                    + ")"));
                }
            }
        };
    }

    private static ArchCondition<JavaClass> notMapVersionedPaths() {
        return new ArchCondition<>("매핑 경로에 버전 마디(/v1)를 쓰지 않는다") {
            @Override
            public void check(JavaClass controller, ConditionEvents events) {
                List<HasAnnotations<?>> owners = new java.util.ArrayList<>();
                owners.add(controller);
                owners.addAll(controller.getMethods());
                for (HasAnnotations<?> owner : owners) {
                    for (JavaAnnotation<?> annotation : owner.getAnnotations()) {
                        if (!isRequestMapping(annotation)) {
                            continue;
                        }
                        JavaClass type = annotation.getRawType();
                        for (String key : List.of("value", "path")) {
                            for (String path : strings(annotation.get(key).orElse(null))) {
                                if (VERSION_SEGMENT.matcher(path).find()) {
                                    events.add(SimpleConditionEvent.violated(
                                            controller,
                                            controller.getName() + " 의 @"
                                                    + type.getSimpleName() + "(\"" + path + "\")에 버전이 있다 ("
                                                    + controller.getSourceCodeLocation() + ")"));
                                }
                            }
                        }
                    }
                }
            }
        };
    }

    private static boolean isRequestMapping(JavaAnnotation<?> annotation) {
        JavaClass type = annotation.getRawType();
        return type.getPackageName().equals("org.springframework.web.bind.annotation")
                && type.getSimpleName().endsWith("Mapping");
    }

    private static List<String> strings(Object value) {
        if (value instanceof String s) {
            return List.of(s);
        }
        if (value instanceof Object[] array) {
            return java.util.Arrays.stream(array).map(String::valueOf).toList();
        }
        return List.of();
    }

    private static ArchCondition<JavaMethod> notExposeEntities() {
        return new ArchCondition<>("엔티티를 돌려주지 않는다(감싼 record·제네릭 안까지)") {
            @Override
            public void check(JavaMethod method, ConditionEvents events) {
                java.util.Deque<JavaClass> todo =
                        new java.util.ArrayDeque<>(method.getReturnType().getAllInvolvedRawTypes());
                Set<JavaClass> seen = new HashSet<>();
                while (!todo.isEmpty()) {
                    JavaClass type = todo.pop();
                    if (!seen.add(type)
                            || type.getPackageName().startsWith("java")
                            || type.getPackageName().startsWith("org.")) {
                        continue;
                    }
                    if (type.isAnnotatedWith(jakarta.persistence.Entity.class)
                            || type.isAnnotatedWith(jakarta.persistence.MappedSuperclass.class)) {
                        events.add(SimpleConditionEvent.violated(
                                method,
                                method.getFullName() + " 가 엔티티 " + type.getName() + " 를 내보낸다 ("
                                        + method.getSourceCodeLocation() + ")"));
                        continue;
                    }
                    type.getFields().stream()
                            .filter(f -> !f.getModifiers().contains(JavaModifier.STATIC))
                            .forEach(f -> todo.addAll(f.getType().getAllInvolvedRawTypes()));
                }
            }
        };
    }

    private static ArchCondition<JavaMethod> notBePublicSetter() {
        return new ArchCondition<>("public set… 메서드가 아니다") {
            @Override
            public void check(JavaMethod method, ConditionEvents events) {
                if (method.getName().startsWith("set") && method.getModifiers().contains(JavaModifier.PUBLIC)) {
                    events.add(SimpleConditionEvent.violated(
                            method,
                            method.getFullName() + " 는 public setter다 (" + method.getSourceCodeLocation() + ")"));
                }
            }
        };
    }

    /** 단언 규칙을 확인하려는 견본. 실행하지 않는다(테스트 어노테이션 없음). */
    @SuppressWarnings({"unused", "ResultOfMethodCallIgnored"})
    static class AssertionFixtures {

        void statusOnly(RestTestClient client) {
            client.get().uri("/").exchange().expectStatus();
        }

        void bodyNotChecked(RestTestClient client) {
            client.get().uri("/").exchange().expectBody().jsonPath("$.code");
        }

        void statusChecked(RestTestClient client) {
            client.get().uri("/").exchange().expectStatus().isOk();
        }

        void assertjStarted() {
            assertThat(1);
        }

        void assertjDescribedOnly() {
            assertThat(1).as("설명만");
        }

        void assertjFinished() {
            assertThat(1).isEqualTo(1);
        }

        void junitAssertion() {
            Assertions.assertEquals(1, 1);
        }

        void supportHelper(RestTestClient client) {
            com.chaekmeokja.acceptance.support.ApiAssertions.expectError(
                    client.get().uri("/").exchange(), 404, "NOT_FOUND");
        }

        void privateHelper() {
            check();
        }

        void commentOnly() {
            // assertThat(1).isEqualTo(1)
        }

        private void check() {
            assertThat("x").isNotBlank();
        }
    }
}
