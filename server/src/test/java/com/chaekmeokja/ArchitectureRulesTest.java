package com.chaekmeokja;

import static com.tngtech.archunit.base.DescribedPredicate.not;
import static com.tngtech.archunit.core.domain.JavaClass.Predicates.resideInAPackage;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.methods;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;

import java.util.HashSet;
import java.util.Set;

import com.tngtech.archunit.base.DescribedPredicate;
import com.tngtech.archunit.core.domain.JavaClasses;
import com.tngtech.archunit.core.domain.JavaMethod;
import com.tngtech.archunit.core.domain.JavaMethodCall;
import com.tngtech.archunit.core.domain.JavaModifier;
import com.tngtech.archunit.core.importer.ClassFileImporter;
import com.tngtech.archunit.core.importer.ImportOption;
import com.tngtech.archunit.lang.ArchCondition;
import com.tngtech.archunit.lang.ConditionEvents;
import com.tngtech.archunit.lang.SimpleConditionEvent;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.RepeatedTest;
import org.junit.jupiter.params.ParameterizedTest;

/**
 * Spring Modulith가 못 보는 규칙(ADR 0008, ADR 0017). 아직 기능 패키지가 없어 대상이 비어도 통과하게 둔다.
 * 실패하면 규칙을 우회하지 말고 설계를 고친다. 규칙이 맞지 않으면 멈추고 묻는다(server/CLAUDE.md "모듈 경계").
 */
class ArchitectureRulesTest {

	private static final String ROOT = "com.chaekmeokja";
	private static final String ACCEPTANCE = ROOT + ".acceptance..";
	private static final String ACCEPTANCE_SUPPORT = ROOT + ".acceptance.support..";

	private static final DescribedPredicate<JavaMethod> TEST_METHOD = DescribedPredicate.describe(
			"테스트 메서드(@Test·@ParameterizedTest·@RepeatedTest)",
			m -> m.isAnnotatedWith(Test.class) || m.isAnnotatedWith(ParameterizedTest.class)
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
		noClasses().that().resideInAPackage("..domain..")
			.should().dependOnClassesThat().resideInAPackage("..infra..")
			.allowEmptyShould(true)
			.check(MAIN);
	}

	@Test
	@DisplayName("api는 Repository를 직접 쓰지 않는다(application 서비스를 거친다)")
	void apiDoesNotUseRepositories() {
		noClasses().that().resideInAPackage("..api..")
			.should().dependOnClassesThat().areAssignableTo(org.springframework.data.repository.Repository.class)
			.orShould().dependOnClassesThat().areAnnotatedWith(org.springframework.stereotype.Repository.class)
			.allowEmptyShould(true)
			.check(MAIN);
	}

	@Test
	@DisplayName("엔티티에 public setter가 없다(상태 변경은 의도가 드러나는 메서드로)")
	void entitiesHaveNoPublicSetters() {
		methods().that().areDeclaredInClassesThat().areAnnotatedWith(jakarta.persistence.Entity.class)
			.and().haveNameStartingWith("set")
			.should().notBePublic()
			.because("Lombok @Setter는 컴파일 뒤 남지 않으므로 결과물인 public set… 메서드를 본다")
			.allowEmptyShould(true)
			.check(MAIN);
	}

	@Test
	@DisplayName("common은 다른 기능 모듈을 참조하지 않는다(열린 모듈이라 Modulith가 못 잡는다)")
	void commonDoesNotDependOnFeatureModules() {
		noClasses().that().resideInAPackage(ROOT + ".common..")
			.should().dependOnClassesThat(resideInAPackage(ROOT + "..").and(not(resideInAPackage(ROOT + ".common.."))))
			.check(MAIN);
	}

	@Test
	@DisplayName("인수 테스트는 acceptance.support 밖의 서버 클래스를 import하지 않는다(HTTP 수준 명세)")
	void acceptanceTestsUseOnlySupport() {
		noClasses().that().resideInAPackage(ACCEPTANCE).and().resideOutsideOfPackage(ACCEPTANCE_SUPPORT)
			.should().dependOnClassesThat(resideInAPackage(ROOT + "..").and(not(resideInAPackage(ACCEPTANCE))))
			.allowEmptyShould(true)
			.check(TESTS);
	}

	@Test
	@DisplayName("인수 테스트 메서드는 단언을 하나 이상 부른다(assert*·expect*·AssertJ)")
	void acceptanceTestsAssertSomething() {
		methods().that().areDeclaredInClassesThat().resideInAPackage(ACCEPTANCE)
			.and(TEST_METHOD)
			.should(callAnAssertion())
			.allowEmptyShould(true)
			.check(TESTS);
	}

	/**
	 * 바이트코드에서 메서드가 부르는 것을 본다. 주석이나 문자열의 "assertThat"에 속지 않는다.
	 * 같은 클래스의 private 도우미는 한 단계까지 따라간다. 단언이 "의미 있는지"는 spec-auditor가 본다.
	 */
	private static ArchCondition<JavaMethod> callAnAssertion() {
		return new ArchCondition<>("단언(assert*·expect*·AssertJ)을 하나 이상 부른다") {
			@Override
			public void check(JavaMethod method, ConditionEvents events) {
				if (!asserts(method, 1, new HashSet<>())) {
					events.add(SimpleConditionEvent.violated(method,
							method.getFullName() + " 에 단언이 없다 (" + method.getSourceCodeLocation() + ")"));
				}
			}
		};
	}

	private static boolean asserts(JavaMethod method, int depth, Set<JavaMethod> seen) {
		if (!seen.add(method)) {
			return false;
		}
		for (JavaMethodCall call : method.getMethodCallsFromSelf()) {
			String name = call.getTarget().getName();
			if (name.startsWith("assert") || name.startsWith("expect") || name.equals("fail")
					|| call.getTargetOwner().getPackageName().startsWith("org.assertj")) {
				return true;
			}
			if (depth > 0 && call.getTargetOwner().equals(method.getOwner())) {
				for (JavaMethod helper : call.getTarget().resolveMember().stream().toList()) {
					if (helper.getModifiers().contains(JavaModifier.PRIVATE) && asserts(helper, depth - 1, seen)) {
						return true;
					}
				}
			}
		}
		return false;
	}

}
