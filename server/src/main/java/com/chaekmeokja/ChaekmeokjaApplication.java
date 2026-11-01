package com.chaekmeokja;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.boot.security.autoconfigure.UserDetailsServiceAutoConfiguration;

// UserDetailsServiceAutoConfiguration: 로그인 방식이 아직 없어 Boot가 임시 사용자를 만들고 비밀번호를 로그에 찍는다. auth 단계에서 JWT로 바꾼다
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@ConfigurationPropertiesScan
public class ChaekmeokjaApplication {

	public static void main(String[] args) {
		SpringApplication.run(ChaekmeokjaApplication.class, args);
	}

}
