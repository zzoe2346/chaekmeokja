package com.chaekmeokja.photo.application;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Instant;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;
import java.util.regex.Pattern;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.photo.application.PhotoStorage.PresignedUpload;
import com.chaekmeokja.photo.domain.PageImage;
import com.chaekmeokja.photo.domain.PageImageRepository;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;

import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.json.JsonMapper;

/**
 * 사진 등록({@code POST /sessions/{id}/photos}, docs/work/2026-11-05-photo-capture/spec.md). 남의 세션과 없는 세션은 같은
 * 404 NOT_FOUND다.
 * <p>
 * DB 쓰기는 한 트랜잭션에서 하고, 업로드 주소는 커밋 뒤에 서명만 한다(저장소는 부르지 않는다).
 */
@Service
public class PhotoService {

	private static final Pattern UUID_SHAPE = Pattern
		.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

	private static final String JPEG = "image/jpeg";

	private static final int MAX_NUMBER = 9999;

	private final PageImageRepository images;

	private final Sessions sessions;

	private final UserAccounts userAccounts;

	private final PhotoStorage storage;

	private final PublicIdGenerator ids;

	private final PolicyProperties policies;

	private final JsonMapper json;

	private final Clock clock;

	private final TransactionTemplate tx;

	PhotoService(PageImageRepository images, Sessions sessions, UserAccounts userAccounts, PhotoStorage storage,
			PublicIdGenerator ids, PolicyProperties policies, JsonMapper json, Clock clock,
			PlatformTransactionManager transactions) {
		this.images = images;
		this.sessions = sessions;
		this.userAccounts = userAccounts;
		this.storage = storage;
		this.ids = ids;
		this.policies = policies;
		this.json = json;
		this.clock = clock;
		this.tx = new TransactionTemplate(transactions);
	}

	/**
	 * 사진을 등록하고 업로드 주소를 준다(CAP-01). 세션 행을 잠근 트랜잭션에서 세션의 사진 수를 늘리고 사진 행을 넣는다.
	 *
	 * @throws BusinessException 검사에 어긋나면 422 VALIDATION_FAILED, 크면 413 PHOTO_TOO_LARGE, 없거나 남의 세션이면 404
	 */
	public RegisteredPhoto register(String userPublicId, String sessionPublicId, String idempotencyKey,
			RegisterPhoto request) {
		String clientOcr = validate(idempotencyKey, request);
		long userId = userId(userPublicId);
		String requestHash = fingerprint(sessionPublicId, request, clientOcr);
		PageImage image = tx.execute(status -> {
			Instant now = clock.instant();
			long sessionId = sessions.addPhoto(userId, sessionPublicId, false);
			return images.saveAndFlush(PageImage.register(ids.generate(IdPrefix.PHOTO), userId, sessionId,
					request.shotOrder(), request.pageNumber(), request.contentType(), request.byteSize(),
					request.blurScore(), clientOcr, idempotencyKey, requestHash, now));
		});
		return withUploadUrl(image, sessionPublicId, true);
	}

	private RegisteredPhoto withUploadUrl(PageImage image, String sessionPublicId, boolean created) {
		PresignedUpload upload = storage.presignPut(image.storageKey(), image.contentType(), image.byteSize(),
				policies.photoUploadUrlTtl());
		return new RegisteredPhoto(view(image, sessionPublicId), upload.url(), upload.headers(),
				clock.instant().plus(policies.photoUploadUrlTtl()), created);
	}

	static PhotoView view(PageImage image, String sessionPublicId) {
		return new PhotoView(image.publicId(), sessionPublicId, image.shotOrder(), image.pageNumber(),
				image.status().value());
	}

	/** @return 직렬화한 {@code clientOcr}, 없으면 {@code null} */
	private String validate(String idempotencyKey, RegisterPhoto request) {
		Map<String, String> fields = new LinkedHashMap<>();
		if (idempotencyKey == null || !UUID_SHAPE.matcher(idempotencyKey).matches()) {
			fields.put("Idempotency-Key", "요청마다 UUID 키를 보내 주세요");
		}
		if (!inRange(request.shotOrder())) {
			fields.put("shotOrder", "1~" + MAX_NUMBER + " 사이로 보내 주세요");
		}
		if (request.pageNumber() != null && !inRange(request.pageNumber())) {
			fields.put("pageNumber", "1~" + MAX_NUMBER + " 사이로 보내 주세요");
		}
		if (!JPEG.equals(request.contentType())) {
			fields.put("contentType", "JPEG만 받아요");
		}
		if (request.byteSize() == null || request.byteSize() < 1) {
			fields.put("byteSize", "1 이상으로 보내 주세요");
		}
		if (request.blurScore() != null && (request.blurScore() < 0 || request.blurScore() > 1)) {
			fields.put("blurScore", "0~1 사이로 보내 주세요");
		}
		String clientOcr = null;
		if (request.clientOcr() != null && !request.clientOcr().isNull()) {
			if (!request.clientOcr().isObject()) {
				fields.put("clientOcr", "객체로 보내 주세요");
			}
			else {
				clientOcr = json.writeValueAsString(request.clientOcr());
				if (clientOcr.getBytes(StandardCharsets.UTF_8).length > policies.photoClientOcrMaxBytes().toBytes()) {
					fields.put("clientOcr", "너무 커요");
				}
			}
		}
		if (!fields.isEmpty()) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", fields));
		}
		if (request.byteSize() > policies.photoMaxBytes().toBytes()) {
			throw new BusinessException(ErrorCode.PHOTO_TOO_LARGE);
		}
		return clientOcr;
	}

	private static boolean inRange(Integer value) {
		return value != null && value >= 1 && value <= MAX_NUMBER;
	}

	/** 같은 키로 다시 온 요청이 같은 요청인지 가리는 지문(ADR 0010). 세션과 본문의 모든 칸 */
	private static String fingerprint(String sessionPublicId, RegisterPhoto request, String clientOcr) {
		String canonical = String.join("\n", Objects.toString(sessionPublicId), Objects.toString(request.shotOrder()),
				Objects.toString(request.pageNumber()), Objects.toString(request.contentType()),
				Objects.toString(request.byteSize()), Objects.toString(request.blurScore()),
				Objects.toString(request.replacesPhotoId()), Objects.toString(clientOcr));
		try {
			return HexFormat.of()
				.formatHex(MessageDigest.getInstance("SHA-256").digest(canonical.getBytes(StandardCharsets.UTF_8)));
		}
		catch (NoSuchAlgorithmException e) {
			throw new IllegalStateException(e);
		}
	}

	/** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
	private long userId(String userPublicId) {
		return userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
	}

}
