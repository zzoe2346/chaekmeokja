package com.chaekmeokja;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;
import org.springframework.modulith.docs.Documenter;

/**
 * 모듈 사이 경계 검사(ADR 0008). 다른 모듈의 내부 패키지 사용과 순환 참조를 잡는다.
 * 실패하면 규칙을 우회하지 말고 설계를 고친다(server/CLAUDE.md "모듈 경계").
 */
class ModularityTest {

	private final ApplicationModules modules = ApplicationModules.of(ChaekmeokjaApplication.class);

	@Test
	@DisplayName("모듈 경계를 지킨다")
	void verifiesModuleBoundaries() {
		modules.verify();
	}

	@Test
	@DisplayName("모듈 관계도를 만든다(build/spring-modulith-docs)")
	void writesDocumentation() {
		new Documenter(modules).writeModulesAsPlantUml().writeIndividualModulesAsPlantUml();
	}

}
