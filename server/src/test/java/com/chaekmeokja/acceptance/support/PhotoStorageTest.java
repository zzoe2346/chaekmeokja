package com.chaekmeokja.acceptance.support;

import static org.assertj.core.api.Assertions.assertThat;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * 사진 저장소 도우미가 진짜 저장소를 띄우는지, 그 저장소가 서명을 검사하는지 본다. 서명 없는 PUT까지 받아 주면
 * "서버가 준 uploadUrl로 올라간다"는 인수 테스트가 아무것도 확인하지 않게 된다.
 */
class PhotoStorageTest {

	@Test
	@DisplayName("저장소가 뜨고, 서명 없는 PUT은 403으로 거절한다")
	void storageRejectsUnsignedUpload() throws Exception {
		String endpoint = PhotoStorage.endpoint();
		HttpClient http = HttpClient.newHttpClient();

		int health = http.send(HttpRequest.newBuilder(URI.create(endpoint + "/healthz")).build(),
				HttpResponse.BodyHandlers.discarding()).statusCode();
		int unsigned = http.send(HttpRequest.newBuilder(URI.create(endpoint + "/" + PhotoStorage.BUCKET + "/probe.jpg"))
			.PUT(HttpRequest.BodyPublishers.ofByteArray(PhotoStorage.fakeJpeg(16)))
			.build(), HttpResponse.BodyHandlers.discarding()).statusCode();

		assertThat(health).isEqualTo(200);
		assertThat(unsigned).isEqualTo(403);
	}

}
