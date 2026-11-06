package com.chaekmeokja.reminder.infra.apns;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.interfaces.ECPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Base64;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import com.chaekmeokja.reminder.application.PushMessage;
import com.chaekmeokja.reminder.application.PushSender;
import com.chaekmeokja.user.PushTarget;
import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import tools.jackson.databind.json.JsonMapper;

import org.springframework.stereotype.Component;

/**
 * APNs HTTP/2 API로 보낸다(ADR 0026). {@link HttpClient} 하나를 재사용하고, ES256 인증 토큰은 {@code token-refresh}마다 새로 만든다.
 * 토큰·요청 본문·응답 본문은 로그에 남기지 않는다(spec "로그에 남기지 않는 것").
 */
@Component
class ApnsPushSender implements PushSender {

	private final ApnsProperties apns;

	private final JsonMapper json;

	private final Clock clock;

	private final HttpClient http;

	private String token;

	private Instant tokenIssuedAt;

	ApnsPushSender(ApnsProperties apns, JsonMapper json, Clock clock) {
		this.apns = apns;
		this.json = json;
		this.clock = clock;
		this.http = HttpClient.newBuilder().version(HttpClient.Version.HTTP_2).connectTimeout(apns.timeout()).build();
	}

	@Override
	public List<DeviceResult> send(PushMessage message, List<PushTarget> targets) {
		List<DeviceResult> results = new ArrayList<>(targets.size());
		for (PushTarget target : targets) {
			results.add(new DeviceResult(target.deviceId(), sendOne(message, target)));
		}
		return results;
	}

	private Outcome sendOne(PushMessage message, PushTarget target) {
		try {
			HttpRequest request = HttpRequest.newBuilder(URI.create(apns.baseUrl() + "/3/device/" + target.pushToken()))
				.timeout(apns.timeout())
				.header("authorization", "bearer " + token())
				.header("apns-topic", apns.topic())
				.header("apns-push-type", "alert")
				.header("apns-priority", "10")
				.header("apns-expiration", Long.toString(message.expiresAt().getEpochSecond()))
				.header("apns-collapse-id", message.reviewPublicId())
				.POST(HttpRequest.BodyPublishers.ofString(json.writeValueAsString(payload(message))))
				.build();
			HttpResponse<Void> response = http.send(request, HttpResponse.BodyHandlers.discarding());
			return response.statusCode() == 200 ? Outcome.SENT : Outcome.FAILED;
		}
		catch (InterruptedException e) {
			Thread.currentThread().interrupt();
			return Outcome.FAILED;
		}
		catch (Exception e) {
			return Outcome.FAILED;
		}
	}

	private static Map<String, Object> payload(PushMessage message) {
		Map<String, Object> alert = new LinkedHashMap<>();
		alert.put("title", message.title());
		if (message.body() != null) {
			alert.put("body", message.body());
		}
		Map<String, Object> aps = new LinkedHashMap<>();
		aps.put("alert", alert);
		aps.put("sound", "default");
		Map<String, Object> payload = new LinkedHashMap<>();
		payload.put("aps", aps);
		payload.put("reviewId", message.reviewPublicId());
		payload.put("highlightId", message.highlightPublicId());
		return payload;
	}

	/** 만든 지 {@code token-refresh}가 지나지 않았으면 그대로 쓴다. 시각은 {@link Clock}에서 읽는다 */
	private synchronized String token() {
		Instant now = clock.instant();
		if (token == null || !now.isBefore(tokenIssuedAt.plus(apns.tokenRefresh()))) {
			token = sign(now);
			tokenIssuedAt = now;
		}
		return token;
	}

	private String sign(Instant now) {
		JWTClaimsSet claims = new JWTClaimsSet.Builder().issuer(apns.teamId()).issueTime(Date.from(now)).build();
		SignedJWT jwt = new SignedJWT(new JWSHeader.Builder(JWSAlgorithm.ES256).keyID(apns.keyId()).build(), claims);
		try {
			jwt.sign(new ECDSASigner(privateKey(apns.privateKey())));
		}
		catch (JOSEException | GeneralSecurityException | RuntimeException e) {
			throw new IllegalStateException("APNs 인증 토큰을 서명하지 못했다");
		}
		return jwt.serialize();
	}

	private static ECPrivateKey privateKey(String pem) throws GeneralSecurityException {
		String base64 = pem.replace("\\n", "")
			.replace("-----BEGIN PRIVATE KEY-----", "")
			.replace("-----END PRIVATE KEY-----", "")
			.replaceAll("\\s", "");
		return (ECPrivateKey) KeyFactory.getInstance("EC")
			.generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(base64)));
	}

}
