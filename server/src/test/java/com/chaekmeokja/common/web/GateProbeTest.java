package com.chaekmeokja.common.web;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class GateProbeTest {

	@Test
	@DisplayName("시험 새 테스트 → 1")
	void one() {
		assertThat(GateProbe.one()).isEqualTo(1);
	}

}
