package com.chaekmeokja.reminder.infra.apns;

import com.chaekmeokja.common.crypto.EcPrivateKeys;
import com.chaekmeokja.reminder.application.PushMessage;
import com.chaekmeokja.reminder.application.PushSender;
import com.chaekmeokja.user.PushTarget;
import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpConnectTimeoutException;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpTimeoutException;
import java.security.GeneralSecurityException;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * APNs HTTP/2 API로 보낸다(ADR 0026). {@link HttpClient} 하나를 재사용하고, ES256 인증 토큰은 {@code token-refresh}마다 새로 만든다.
 * 토큰·요청 본문·응답 본문은 로그에 남기지 않는다. 빈은 {@link PushSenderConfig}가 만든다.
 */
class ApnsPushSender implements PushSender {

    private static final Logger log = LoggerFactory.getLogger(ApnsPushSender.class);

    /** 400 중 기기 토큰이 무효라는 이유 */
    private static final Set<String> INVALID_DEVICE_REASONS = Set.of("BadDeviceToken", "DeviceTokenNotForTopic");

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
        this.http = HttpClient.newBuilder()
                .version(HttpClient.Version.HTTP_2)
                .connectTimeout(apns.timeout())
                .build();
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
            HttpResponse<String> response = http.send(request, HttpResponse.BodyHandlers.ofString());
            String reason = reason(response);
            Outcome outcome = outcome(response.statusCode(), reason);
            log.info(
                    "복습 푸시 응답 reviewId={} status={} reason={} outcome={}",
                    message.reviewPublicId(),
                    response.statusCode(),
                    reason,
                    outcome);
            return outcome;
        } catch (HttpConnectTimeoutException e) {
            // 연결도 못 했으면 확실히 안 갔다
            log.warn(
                    "복습 푸시 연결 실패 reviewId={} error={}",
                    message.reviewPublicId(),
                    e.getClass().getSimpleName());
            return Outcome.RETRYABLE;
        } catch (HttpTimeoutException e) {
            // 시간 초과는 안 갔다는 뜻이 아니다. APNs가 이미 받았을 수 있어 다시 보내면 두 통이 간다. 보낸 것으로 본다
            log.warn(
                    "복습 푸시 시간 초과 reviewId={} error={}",
                    message.reviewPublicId(),
                    e.getClass().getSimpleName());
            return Outcome.MAYBE_SENT;
        } catch (IOException e) {
            log.warn(
                    "복습 푸시 연결 실패 reviewId={} error={}",
                    message.reviewPublicId(),
                    e.getClass().getSimpleName());
            return Outcome.RETRYABLE;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            log.warn("복습 푸시 중단 reviewId={}", message.reviewPublicId());
            return Outcome.FAILED;
        } catch (RuntimeException e) {
            // 주소에 넣을 수 없는 토큰, 서명 실패 등. 예외 메시지에 토큰이 들 수 있어 종류만 남긴다
            log.warn(
                    "복습 푸시 실패 reviewId={} error={}",
                    message.reviewPublicId(),
                    e.getClass().getSimpleName());
            return Outcome.FAILED;
        }
    }

    /** 푸시 보내기의 결과 줄 */
    static Outcome outcome(int status, String reason) {
        if (status == 200) {
            return Outcome.SENT;
        }
        if (status == 410 || (status == 400 && INVALID_DEVICE_REASONS.contains(reason))) {
            return Outcome.INVALID_DEVICE;
        }
        if (status == 429 || status == 500 || status == 503) {
            return Outcome.RETRYABLE;
        }
        return Outcome.FAILED;
    }

    /** 응답 본문의 {@code reason}만 읽는다. 본문 자체는 로그에 남기지 않는다 */
    private String reason(HttpResponse<String> response) {
        String body = response.body();
        if (body == null || body.isBlank()) {
            return null;
        }
        try {
            JsonNode reason = json.readTree(body).get("reason");
            return reason == null || !reason.isString() ? null : reason.asString();
        } catch (RuntimeException e) {
            return null;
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
        JWTClaimsSet claims = new JWTClaimsSet.Builder()
                .issuer(apns.teamId())
                .issueTime(Date.from(now))
                .build();
        SignedJWT jwt = new SignedJWT(
                new JWSHeader.Builder(JWSAlgorithm.ES256).keyID(apns.keyId()).build(), claims);
        try {
            jwt.sign(new ECDSASigner(EcPrivateKeys.fromPem(apns.privateKey())));
        } catch (JOSEException | GeneralSecurityException | RuntimeException e) {
            throw new IllegalStateException("APNs 인증 토큰을 서명하지 못했다");
        }
        return jwt.serialize();
    }
}
