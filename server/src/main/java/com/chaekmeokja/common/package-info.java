/**
 * 모든 기능 모듈이 쓰는 공용 모듈: 에러 코드, 전역 예외 처리, 공개 ID, 정책 설정, 시간, 애플 키 읽기.
 * <p>
 * 열린 모듈이라 하위 패키지까지 누구나 쓴다. 대신 common은 다른 기능 모듈을 참조하지 않는다
 * (ArchitectureRulesTest가 막는다, ADR 0008).
 */
@ApplicationModule(type = ApplicationModule.Type.OPEN)
package com.chaekmeokja.common;

import org.springframework.modulith.ApplicationModule;
