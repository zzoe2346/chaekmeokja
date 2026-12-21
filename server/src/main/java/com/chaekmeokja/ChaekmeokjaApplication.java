package com.chaekmeokja;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.boot.security.autoconfigure.UserDetailsServiceAutoConfiguration;

// UserDetailsServiceAutoConfiguration: Boot가 임시 사용자를 만들고 비밀번호를 로그에 찍는다
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@ConfigurationPropertiesScan
public class ChaekmeokjaApplication {

    public static void main(String[] args) {
        SpringApplication.run(ChaekmeokjaApplication.class, args);
    }
}
