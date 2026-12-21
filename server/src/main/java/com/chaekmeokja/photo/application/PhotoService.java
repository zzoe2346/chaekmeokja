package com.chaekmeokja.photo.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.job.JobQueue;
import com.chaekmeokja.photo.PhotoRef;
import com.chaekmeokja.photo.PhotoReplaced;
import com.chaekmeokja.photo.Photos;
import com.chaekmeokja.photo.StagedPhoto;
import com.chaekmeokja.photo.application.PhotoStorage.PresignedUpload;
import com.chaekmeokja.photo.domain.PageImage;
import com.chaekmeokja.photo.domain.PageImageRepository;
import com.chaekmeokja.photo.domain.PhotoStatus;
import com.chaekmeokja.photo.domain.StorageDeletion;
import com.chaekmeokja.photo.domain.StorageDeletionRepository;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Instant;
import java.util.Collection;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.OptionalLong;
import java.util.regex.Pattern;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 사진 등록({@code POST /sessions/{id}/photos}), 업로드 완료({@code POST /photos/{id}/uploaded}), 쪽수({@code PATCH /photos/{id}}). 남의 세션과 없는 세션은 같은
 * 404 NOT_FOUND다.
 * <p>
 * DB 쓰기는 한 트랜잭션에서 하고, 업로드 주소는 커밋 뒤에 서명만 한다(저장소는 부르지 않는다).
 */
@Service
public class PhotoService implements Photos {

    private static final Pattern UUID_SHAPE =
            Pattern.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

    private static final String JPEG = "image/jpeg";

    private static final int MAX_NUMBER = 9999;

    private final PageImageRepository images;

    private final Sessions sessions;

    private final UserAccounts userAccounts;

    private final PhotoStorage storage;

    private final PublicIdGenerator ids;

    private final PolicyProperties policies;

    private final ClientOcrRules clientOcrRules;

    private final JsonMapper json;

    private final Clock clock;

    private final TransactionTemplate tx;

    private final JobQueue jobs;

    private final StorageDeletionRepository deletions;

    private final ApplicationEventPublisher events;

    PhotoService(
            PageImageRepository images,
            Sessions sessions,
            UserAccounts userAccounts,
            PhotoStorage storage,
            PublicIdGenerator ids,
            PolicyProperties policies,
            JsonMapper json,
            Clock clock,
            PlatformTransactionManager transactions,
            JobQueue jobs,
            StorageDeletionRepository deletions,
            ApplicationEventPublisher events) {
        this.images = images;
        this.sessions = sessions;
        this.userAccounts = userAccounts;
        this.storage = storage;
        this.ids = ids;
        this.policies = policies;
        this.clientOcrRules = new ClientOcrRules(policies);
        this.json = json;
        this.clock = clock;
        this.tx = new TransactionTemplate(transactions);
        this.jobs = jobs;
        this.deletions = deletions;
        this.events = events;
    }

    /**
     * 사진을 등록하고 업로드 주소를 준다(CAP-01). 세션 행을 잠근 트랜잭션에서 세션의 사진 수를 늘리고 사진 행을 넣는다.
     * <p>
     * 같은 키로 이미 등록한 사진이 있으면(ADR 0010) 세션 검사보다 먼저 본다. 지문이 같으면 그 사진에 새 업로드 주소를 붙여 200,
     * 다르면 422 IDEMPOTENCY_KEY_REUSED. 같은 키가 동시에 오면 유일 인덱스가 하나만 넣고, 진 쪽은 되돌린 뒤 이긴 사진을 읽는다.
     *
     * @throws BusinessException 검사에 어긋나면 422 VALIDATION_FAILED, 크면 413 PHOTO_TOO_LARGE, 없거나 남의 세션이면 404,
     * 50장이면 409 PHOTO_LIMIT_REACHED, 같은 자리에 살아 있는 사진이 있으면 409 INVALID_STATE
     */
    public RegisteredPhoto register(
            String userPublicId, String sessionPublicId, String idempotencyKey, RegisterPhoto request) {
        String clientOcr = validate(idempotencyKey, request);
        long userId = userId(userPublicId);
        String requestHash = fingerprint(sessionPublicId, request, clientOcr);
        Optional<RegisteredPhoto> again = sameKey(userId, idempotencyKey, requestHash, sessionPublicId);
        if (again.isPresent()) {
            return again.get();
        }
        PageImage image;
        try {
            image = tx.execute(status -> {
                Instant now = clock.instant();
                boolean replacing = request.replacesPhotoId() != null;
                // 세션 행 → 사진 행 순서로 잠근다(완료 통보는 사진 행만 잠근다)
                long sessionId = sessions.addPhoto(userId, sessionPublicId, replacing);
                PageImage previous = replacing ? lockPrevious(userId, sessionId, request.replacesPhotoId()) : null;
                int shotOrder = previous == null ? request.shotOrder() : previous.shotOrder();
                if (previous != null) {
                    previous.markReplaced(now);
                    images.flush();
                }
                PageImage created = images.saveAndFlush(PageImage.register(
                        ids.generate(IdPrefix.PHOTO),
                        userId,
                        sessionId,
                        shotOrder,
                        request.pageNumber(),
                        request.contentType(),
                        request.byteSize(),
                        request.blurScore(),
                        clientOcr,
                        idempotencyKey,
                        requestHash,
                        now));
                if (previous != null) {
                    previous.replacedBy(created.id());
                    // 분석 중이었으면 워커의 쓰기가 0행으로 버려진다(ADR 0011). 원본은 예약 작업이 지운다
                    jobs.cancelFor(List.of(previous.id()));
                    deletions.save(StorageDeletion.of(previous.storageKey(), now));
                    // 이전 사진의 문장·임시 저장을 같은 트랜잭션에서 지운다(review가 받는다)
                    events.publishEvent(new PhotoReplaced(previous.id()));
                }
                return created;
            });
        } catch (BusinessException e) {
            // 같은 키가 동시에 와서 이긴 쪽이 50번째 자리를 채웠거나 이전 사진을 이미 바꿨으면, 진 쪽은 같은 키가 먼저다(CAP-05)
            if (e.errorCode() != ErrorCode.PHOTO_LIMIT_REACHED && e.errorCode() != ErrorCode.INVALID_STATE) {
                throw e;
            }
            return sameKey(userId, idempotencyKey, requestHash, sessionPublicId).orElseThrow(() -> e);
        } catch (DataIntegrityViolationException e) {
            // 트랜잭션은 되돌아갔다(사진 수도). 같은 키가 이겼으면 그 사진, 아니면 같은 자리에 살아 있는 사진이 있다
            return sameKey(userId, idempotencyKey, requestHash, sessionPublicId)
                    .orElseThrow(() -> new BusinessException(ErrorCode.INVALID_STATE));
        }
        return withUploadUrl(image, sessionPublicId, true);
    }

    /**
     * 다시 찍을 이전 사진을 잠근다(REV-08). 같은 이전 사진을 동시에 다시 찍어도 세션 행 잠금 뒤라 하나만 바꾼다.
     *
     * @throws BusinessException 이 세션의 사진이 아니면 404 NOT_FOUND, 이미 {@code replaced}면 409 INVALID_STATE
     */
    private PageImage lockPrevious(long userId, long sessionId, String previousPublicId) {
        PageImage previous = images.findOwnedForUpdate(previousPublicId, userId)
                .filter(p -> p.sessionId() == sessionId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        if (previous.status() == PhotoStatus.REPLACED) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        return previous;
    }

    /** 같은 키로 이미 등록한 사진이 있으면 새 업로드 주소와 함께(200). 지문이 다르면 422 IDEMPOTENCY_KEY_REUSED */
    private Optional<RegisteredPhoto> sameKey(
            long userId, String idempotencyKey, String requestHash, String sessionPublicId) {
        return images.findByUserIdAndIdempotencyKey(userId, idempotencyKey).map(existing -> {
            if (!existing.requestHash().equals(requestHash)) {
                throw new BusinessException(ErrorCode.IDEMPOTENCY_KEY_REUSED);
            }
            // 지문에 세션 ID가 들어 있으므로 경로의 세션이 그 사진의 세션이다
            return withUploadUrl(existing, sessionPublicId, false);
        });
    }

    /**
     * 올렸다고 알린다(CAP-04). {@code registered}이면 트랜잭션 밖에서 저장소에 파일이 있고 크기가 맞는지 본 뒤, 한 트랜잭션에서 사진을
     * {@code queued}로 바꾸고 분석 작업을 넣는다. 이미 {@code registered}가 아니면 아무것도 하지 않고 지금 상태를 준다(멱등).
     *
     * @throws BusinessException 없거나 남의 사진이면 404, {@code replaced}면 409 INVALID_STATE, 파일이 없거나 크기가 다르면
     * 409 UPLOAD_NOT_FOUND
     */
    public PhotoView markUploaded(String userPublicId, String photoPublicId) {
        long userId = userId(userPublicId);
        PageImage image = images.findByPublicIdAndUserId(photoPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        if (image.status() == PhotoStatus.REPLACED) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        if (image.status() != PhotoStatus.REGISTERED) {
            return view(image);
        }
        OptionalLong size = storage.size(image.storageKey());
        if (size.isEmpty() || size.getAsLong() != image.byteSize()) {
            throw new BusinessException(ErrorCode.UPLOAD_NOT_FOUND);
        }
        PageImage queued = tx.execute(status -> {
            PageImage locked = images.findOwnedForUpdate(photoPublicId, userId)
                    .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
            if (locked.status() == PhotoStatus.REGISTERED) {
                locked.markQueued(clock.instant());
                jobs.enqueueAnalyzePhoto(locked.id());
            }
            return locked;
        });
        if (queued.status() == PhotoStatus.REPLACED) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        return view(queued);
    }

    /**
     * 쪽수를 고치거나 지운다(CAP-06). 본문에 {@code pageNumber}가 없으면 아무것도 바꾸지 않는다(PATCH 규칙). 세션 상태는 따지지 않는다.
     *
     * @param body 요청 본문 그대로. {@code pageNumber}가 {@code null}이면 지운다
     * @throws BusinessException 범위 밖이거나 숫자가 아니면 422 VALIDATION_FAILED, 없거나 남의 사진이면 404,
     * {@code replaced}면 409 INVALID_STATE
     */
    public PhotoView changePageNumber(String userPublicId, String photoPublicId, JsonNode body) {
        boolean present = body != null && body.isObject() && body.has("pageNumber");
        Integer pageNumber = null;
        if (present) {
            JsonNode value = body.get("pageNumber");
            if (!value.isNull()) {
                if (!value.isIntegralNumber() || !value.canConvertToInt() || !inRange(value.intValue())) {
                    throw new BusinessException(
                            ErrorCode.VALIDATION_FAILED,
                            Map.of("fields", Map.of("pageNumber", "1~" + MAX_NUMBER + " 사이로 보내 주세요")));
                }
                pageNumber = value.intValue();
            }
        } else if (body != null && !body.isObject() && !body.isNull()) {
            throw new BusinessException(
                    ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of("pageNumber", "객체로 보내 주세요")));
        }
        long userId = userId(userPublicId);
        Integer changed = pageNumber;
        PageImage image = tx.execute(status -> {
            PageImage locked = images.findOwnedForUpdate(photoPublicId, userId)
                    .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
            if (locked.status() == PhotoStatus.REPLACED) {
                throw new BusinessException(ErrorCode.INVALID_STATE);
            }
            if (present) {
                locked.changePageNumber(changed, clock.instant());
            }
            return locked;
        });
        return view(image);
    }

    @Override
    public StagedPhoto stage(byte[] content, String contentType) {
        String publicId = ids.generate(IdPrefix.PHOTO);
        storage.put(PageImage.storageKeyOf(publicId), content, contentType);
        return new StagedPhoto(publicId, contentType, content.length);
    }

    @Override
    @Transactional
    public PhotoRef addStaged(long userId, long sessionId, int shotOrder, StagedPhoto staged, String idempotencyKey) {
        images.insertReady(
                staged.publicId(),
                userId,
                sessionId,
                shotOrder,
                PageImage.storageKeyOf(staged.publicId()),
                staged.contentType(),
                staged.byteSize(),
                idempotencyKey,
                clock.instant());
        return ref(images.findByPublicId(staged.publicId()).orElseThrow());
    }

    @Override
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void discard(StagedPhoto staged) {
        deletions.save(StorageDeletion.of(PageImage.storageKeyOf(staged.publicId()), clock.instant()));
    }

    @Override
    @Transactional(readOnly = true)
    public Optional<String> publicIdOf(long imageId) {
        return images.findById(imageId).map(PageImage::publicId);
    }

    @Override
    @Transactional(readOnly = true)
    public List<PhotoRef> forSession(long sessionId) {
        return images.findBySessionIdAndStatusNotOrderByShotOrderAsc(sessionId, PhotoStatus.REPLACED).stream()
                .map(PhotoService::ref)
                .toList();
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public String requestRecommendation(long imageId) {
        if (images.markRankPending(imageId, clock.instant()) == 1) {
            jobs.enqueueRankPhoto(imageId);
            return "pending";
        }
        return images.rankStatus(imageId);
    }

    @Override
    @Transactional
    public void changePageNumber(long userId, String photoPublicId, Integer pageNumber) {
        images.findOwnedForUpdate(photoPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND))
                .changePageNumber(pageNumber, clock.instant());
    }

    @Override
    @Transactional(readOnly = true)
    public List<PhotoRef> forSessions(Collection<Long> sessionIds) {
        if (sessionIds.isEmpty()) {
            return List.of();
        }
        return images.findBySessionIdInAndStatusNot(sessionIds, PhotoStatus.REPLACED).stream()
                .map(PhotoService::ref)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public Optional<PhotoRef> find(long userId, String photoPublicId) {
        return images.findByPublicIdAndUserId(photoPublicId, userId).map(PhotoService::ref);
    }

    /**
     * 원본을 받을 서명 주소(REV-07). 서명만 하고 저장소는 부르지 않는다. 세션 상태는 따지지 않는다(문장 상세에서도 쓴다).
     *
     * @throws BusinessException 없거나 남의 사진이면 404, 아직 안 올라갔거나({@code registered}) 파일을 지웠으면({@code replaced})
     * 409 INVALID_STATE
     */
    public PhotoImage image(String userPublicId, String photoPublicId) {
        long userId = userId(userPublicId);
        PageImage image = images.findByPublicIdAndUserId(photoPublicId, userId)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        if (image.status() == PhotoStatus.REGISTERED || image.status() == PhotoStatus.REPLACED) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        return new PhotoImage(
                storage.presignGet(image.storageKey(), policies.photoViewUrlTtl()),
                clock.instant().plus(policies.photoViewUrlTtl()));
    }

    static PhotoRef ref(PageImage image) {
        return new PhotoRef(
                image.id(),
                image.publicId(),
                image.sessionId(),
                image.shotOrder(),
                image.pageNumber(),
                image.status().value(),
                image.rankStatus());
    }

    private PhotoView view(PageImage image) {
        return view(image, sessions.publicIdOf(image.sessionId()));
    }

    private RegisteredPhoto withUploadUrl(PageImage image, String sessionPublicId, boolean created) {
        PresignedUpload upload = storage.presignPut(
                image.storageKey(), image.contentType(), image.byteSize(), policies.photoUploadUrlTtl());
        return new RegisteredPhoto(
                view(image, sessionPublicId),
                upload.url(),
                upload.headers(),
                clock.instant().plus(policies.photoUploadUrlTtl()),
                created);
    }

    static PhotoView view(PageImage image, String sessionPublicId) {
        return new PhotoView(
                image.publicId(),
                sessionPublicId,
                image.shotOrder(),
                image.pageNumber(),
                image.status().value());
    }

    /** @return 직렬화한 {@code clientOcr}, 없으면 {@code null} */
    private String validate(String idempotencyKey, RegisterPhoto request) {
        Map<String, String> fields = new LinkedHashMap<>();
        if (idempotencyKey == null || !UUID_SHAPE.matcher(idempotencyKey).matches()) {
            fields.put("Idempotency-Key", "요청마다 UUID 키를 보내 주세요");
        }
        // 다시 찍기는 이전 사진의 자리를 이어받으므로 요청의 shotOrder는 보지 않는다
        if (request.replacesPhotoId() == null && !inRange(request.shotOrder())) {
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
            // 받은 객체 그대로 저장하고 지문에 넣는다(ADR 0010). 모양은 version 1만(CAP-08)
            clientOcr = json.writeValueAsString(request.clientOcr());
            if (clientOcr.getBytes(StandardCharsets.UTF_8).length
                    > policies.photoClientOcrMaxBytes().toBytes()) {
                fields.put("clientOcr", "너무 커요");
            } else if (!clientOcrRules.accepts(request.clientOcr())) {
                fields.put("clientOcr", "기기 OCR 결과 모양이 맞지 않아요");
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
        String canonical = String.join(
                "\n",
                Objects.toString(sessionPublicId),
                Objects.toString(request.shotOrder()),
                Objects.toString(request.pageNumber()),
                Objects.toString(request.contentType()),
                Objects.toString(request.byteSize()),
                Objects.toString(request.blurScore()),
                Objects.toString(request.replacesPhotoId()),
                Objects.toString(clientOcr));
        try {
            return HexFormat.of()
                    .formatHex(MessageDigest.getInstance("SHA-256").digest(canonical.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    /** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
    private long userId(String userPublicId) {
        return userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
                .id();
    }
}
