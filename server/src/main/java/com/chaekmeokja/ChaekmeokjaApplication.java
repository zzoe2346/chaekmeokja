package com.chaekmeokja;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

@SpringBootApplication
@ConfigurationPropertiesScan
public class ChaekmeokjaApplication {

	public static void main(String[] args) {
		SpringApplication.run(ChaekmeokjaApplication.class, args);
	}

}
