package com.chaekmeokja.session.application;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;
import java.util.regex.Pattern;

import com.chaekmeokja.book.BookRef;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.session.EndedSession;
import com.chaekmeokja.session.OpenSession;
import com.chaekmeokja.session.ReadSpan;
import com.chaekmeokja.session.ReviewSession;
import com.chaekmeokja.session.ReviewedSession;
import com.chaekmeokja.session.EndedRef;
import com.chaekmeokja.session.ReviewingSession;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.session.SessionsDeleting;
import com.chaekmeokja.session.domain.ReadingSession;
import com.chaekmeokja.session.domain.SessionRepository;
import com.chaekmeokja.session.domain.SessionStatus;
import com.chaekmeokja.user.UserAccounts;

import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 독서 세션 시작·조회·끝·취소({@code POST /sessions}, {@code GET /sessions/{id}}, {@code POST /sessions/{id}/end},
 * {@code POST /sessions/{id}/cancel}). 남의 세션과 없는 세션은 같은 404 NOT_FOUND다.
 * 모든 입구가 먼저 그 사용자의 만료 세션을 닫는다(SES-04). 다른 모듈에는 {@link Sessions}로 보인다.
 */
@Service
public class SessionService implements Sessions {

	/** 책 공개 ID의 모양({@code PublicIdGenerator}: 접두어 + {@code _} + base62 20자). 모양이 틀리면 422, 맞는데 없으면 404 */
	private static final Pattern BOOK_ID = Pattern.compile("bk_[0-9A-Za-z]{20}");

	private final SessionRepository sessions;

	private final Books books;

	private final UserAccounts userAccounts;

	private final PublicIdGenerator ids;

	private final PolicyProperties policies;

	private final Clock clock;

	private final ApplicationEventPublisher events;

	SessionService(SessionRepository sessions, Books books, UserAccounts userAccounts, PublicIdGenerator ids,
			PolicyProperties policies, Clock clock, ApplicationEventPublisher events) {
		this.sessions = sessions;
		this.books = books;
		this.userAccounts = userAccounts;
		this.ids = ids;
		this.policies = policies;
		this.clock = clock;
		this.events = events;
	}

	/**
	 * 독서를 시작한다(SES-01). 한 트랜잭션에서 책 행을 잠가 읽는 중으로·{@code last_read_at}을 시작 시각으로 고치고, 만료 세션을
	 * 닫은 뒤 세션을 넣는다.
	 * 열린 세션이 있으면 409 SESSION_ALREADY_OPEN과 그 세션 ID이고 책은 그대로다(트랜잭션이 되돌아간다).
	 * 동시에 와도 부분 유일 인덱스가 하나만 넣는다(P-SES-01).
	 *
	 * @throws BusinessException bookId가 없거나 모양이 틀리면 422 VALIDATION_FAILED, 없거나 남의 책이면 404 NOT_FOUND
	 */
	@Transactional
	public SessionView start(String userPublicId, String bookPublicId) {
		if (bookPublicId == null || !BOOK_ID.matcher(bookPublicId).matches()) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED,
					Map.of("fields", Map.of("bookId", "읽을 책을 골라 주세요")));
		}
		long userId = userId(userPublicId);
		Instant now = clock.instant();
		// 책 행을 먼저 잠근다. 책 고치기·지우기도 책 행 → 세션 행 순서라, 만료 닫기(세션 행 UPDATE)와 엇갈려 교착하지 않는다
		BookRef book = books.startReading(userId, bookPublicId, now);
		closeExpired(userId);
		sessions.findByUserIdAndStatus(userId, SessionStatus.OPEN).ifPresent(open -> {
			throw alreadyOpen(open);
		});
		String publicId = ids.generate(IdPrefix.SESSION);
		if (sessions.insertIfNoneOpen(publicId, userId, book.id(), now) == 0) {
			// 그사이 다른 요청이 열었다. 그 세션은 커밋됐으므로 이 문장에서 보인다(READ COMMITTED)
			throw sessions.findByUserIdAndStatus(userId, SessionStatus.OPEN)
				.map(this::alreadyOpen)
				.orElseGet(() -> new BusinessException(ErrorCode.SESSION_ALREADY_OPEN));
		}
		return view(sessions.findByPublicIdAndUserId(publicId, userId).orElseThrow(), book.publicId());
	}

	/** @throws BusinessException 없거나 남의 세션이면 404 NOT_FOUND */
	@Transactional
	public SessionView get(String userPublicId, String sessionPublicId) {
		long userId = userId(userPublicId);
		closeExpired(userId);
		ReadingSession session = sessions.findByPublicIdAndUserId(sessionPublicId, userId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
		return view(session);
	}

	/**
	 * 독서를 끝낸다(SES-03). 이미 끝난 세션이면 아무것도 바꾸지 않고 지금 값을 준다(멱등).
	 *
	 * @param endedAt 앱이 독서 끝을 누른 시각(ISO-8601). 없으면 서버 시각
	 * @throws BusinessException endedAt 형식이 틀리면 422 VALIDATION_FAILED, 없거나 남의 세션이면 404 NOT_FOUND
	 */
	@Transactional
	public SessionView end(String userPublicId, String sessionPublicId, String endedAt) {
		Instant requested = parseEndedAt(endedAt);
		long userId = userId(userPublicId);
		closeExpired(userId);
		ReadingSession session = sessions.findOwnedForUpdate(sessionPublicId, userId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
		session.end(requested, clock.instant(), policies.sessionAutoEndAfter());
		return view(session);
	}

	/**
	 * 열린 세션을 기록 없이 지운다(SEO-180). 만료 세션을 먼저 닫으므로 자동 종료된 세션도 409다.
	 * 세션 행을 잠근 뒤({@link #addPhoto}와 같은 순서) {@link SessionsDeleting}을 낸다. 받은 모듈이 사진·작업을 지우고 원본 키를
	 * {@code storage_deletions}에 남긴 다음 세션 행을 지운다. 책의 상태·마지막 읽은 시각은 되돌리지 않는다.
	 *
	 * @throws BusinessException 없거나 남의 세션이면 404 NOT_FOUND, 끝난 세션이면 409 SESSION_CLOSED
	 */
	@Transactional
	public void cancel(String userPublicId, String sessionPublicId) {
		long userId = userId(userPublicId);
		closeExpired(userId);
		ReadingSession session = sessions.findOwnedForUpdate(sessionPublicId, userId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
		if (session.status() != SessionStatus.OPEN) {
			throw new BusinessException(ErrorCode.SESSION_CLOSED);
		}
		// 세션의 데이터를 가진 모듈(photo·action)이 같은 트랜잭션에서 먼저 지운다
		events.publishEvent(new SessionsDeleting(List.of(session.id())));
		sessions.delete(session);
		sessions.flush();
	}

	@Override
	@Transactional
	public long addPhoto(long userId, String sessionPublicId, boolean replacing) {
		closeExpired(userId);
		ReadingSession session = sessions.findOwnedForUpdate(sessionPublicId, userId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
		// 되짚어 보기를 마친 세션에는 사진이 들어가지 않는다(CAP-05). 사진 수 검사보다 먼저 본다
		if (session.reviewCompletedAt() != null) {
			throw new BusinessException(ErrorCode.SESSION_CLOSED);
		}
		if (!replacing) {
			if (session.photoCount() >= policies.maxPhotosPerSession()) {
				throw new BusinessException(ErrorCode.PHOTO_LIMIT_REACHED);
			}
			session.addPhoto(clock.instant());
		}
		return session.id();
	}

	@Override
	@Transactional
	public ReviewSession findForReview(long userId, String sessionPublicId) {
		closeExpired(userId);
		return sessions.findByPublicIdAndUserId(sessionPublicId, userId)
			.map(SessionService::reviewSession)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	@Override
	@Transactional
	public ReviewSession lockForReview(long userId, String sessionPublicId) {
		closeExpired(userId);
		return sessions.findOwnedForUpdate(sessionPublicId, userId)
			.map(SessionService::reviewSession)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	@Override
	@Transactional
	public ReviewedSession reviewed(long userId, String sessionPublicId) {
		closeExpired(userId);
		return sessions.findByPublicIdAndUserId(sessionPublicId, userId)
			.map(s -> new ReviewedSession(s.id(), s.publicId(), s.bookId(), s.status().value(),
					s.reviewCompletedAt() != null, s.readSeconds(), s.photoCount()))
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	@Override
	@Transactional
	public void completeReview(long sessionId) {
		sessions.findById(sessionId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND))
			.completeReview(clock.instant());
	}

	@Override
	@Transactional
	public List<ReviewingSession> reviewing(long userId, int limit) {
		closeExpired(userId);
		return sessions.findByUserIdAndStatusOrderByEndedAtDescIdDesc(userId, SessionStatus.REVIEWING, Limit.of(limit))
			.stream()
			.map(s -> new ReviewingSession(s.id(), s.publicId(), s.bookId(), s.photoCount(), s.endedAt()))
			.toList();
	}

	@Override
	@Transactional(readOnly = true)
	public List<EndedRef> ended(Collection<Long> sessionIds) {
		if (sessionIds.isEmpty()) {
			return List.of();
		}
		return sessions.findAllById(sessionIds)
			.stream()
			.filter(s -> s.endedAt() != null)
			.map(s -> new EndedRef(s.id(), s.publicId(), s.bookId(), s.endedAt()))
			.toList();
	}

	@Override
	@Transactional
	public long reviewingCount(long userId) {
		closeExpired(userId);
		return sessions.countByUserIdAndStatus(userId, SessionStatus.REVIEWING);
	}

	private static ReviewSession reviewSession(ReadingSession session) {
		return new ReviewSession(session.id(), session.publicId(), session.status().value(),
				session.reviewCompletedAt() != null);
	}

	@Override
	@Transactional(readOnly = true)
	public long bookIdOf(long sessionId) {
		return sessions.findById(sessionId)
			.map(ReadingSession::bookId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	@Override
	@Transactional(readOnly = true)
	public Map<String, Long> idsOf(long userId, Collection<String> sessionPublicIds) {
		if (sessionPublicIds.isEmpty()) {
			return Map.of();
		}
		return sessions.findByUserIdAndPublicIdIn(userId, sessionPublicIds)
			.stream()
			.collect(Collectors.toMap(ReadingSession::publicId, ReadingSession::id));
	}

	@Override
	@Transactional(readOnly = true)
	public String publicIdOf(long sessionId) {
		return sessions.findById(sessionId)
			.map(ReadingSession::publicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	@Override
	@Transactional
	public Optional<OpenSession> openSession(long userId) {
		closeExpired(userId);
		return sessions.findByUserIdAndStatus(userId, SessionStatus.OPEN)
			.map(open -> new OpenSession(open.publicId(), openBookId(open), open.startedAt(), open.photoCount()));
	}

	@Override
	@Transactional
	public List<EndedSession> recentEnded(long userId, long bookId, int limit) {
		closeExpired(userId);
		return sessions
			.findByUserIdAndBookIdAndStatusNotOrderByStartedAtDesc(userId, bookId, SessionStatus.OPEN, Limit.of(limit))
			.stream()
			.map(s -> new EndedSession(s.publicId(), s.startedAt(), s.endedAt(), s.readSeconds()))
			.toList();
	}

	@Override
	@Transactional
	public long endedCount(long userId, long bookId) {
		closeExpired(userId);
		return sessions.countByUserIdAndBookIdAndStatusNot(userId, bookId, SessionStatus.OPEN);
	}

	@Override
	@Transactional
	public List<ReadSpan> readSpans(long userId, Instant from, Instant to) {
		closeExpired(userId);
		return sessions
			.findByUserIdAndStatusNotAndStartedAtGreaterThanEqualAndStartedAtLessThanOrderByStartedAtAsc(userId,
					SessionStatus.OPEN, from, to)
			.stream()
			.map(s -> new ReadSpan(s.bookId(), s.startedAt(), s.readSeconds()))
			.toList();
	}

	@Override
	@Transactional(readOnly = true)
	public Optional<Instant> firstStartedAt(long userId) {
		return sessions.findFirstByUserIdOrderByStartedAtAsc(userId).map(ReadingSession::startedAt);
	}

	/**
	 * 시작 후 {@code session-auto-end-after}가 지난 열린 세션을 먼저 닫는다(SES-04). 예약 작업 없이 모든 입구가 부른다.
	 * 그래서 그 시간이 지난 뒤에는 어느 API로 보든 {@code done}이다.
	 */
	private void closeExpired(long userId) {
		Instant now = clock.instant();
		Duration after = policies.sessionAutoEndAfter();
		sessions.closeExpired(userId, now.minus(after), after.toSeconds(), now);
	}

	private static Instant parseEndedAt(String endedAt) {
		if (endedAt == null) {
			return null;
		}
		try {
			return Instant.parse(endedAt);
		}
		catch (DateTimeParseException e) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED,
					Map.of("fields", Map.of("endedAt", "시각을 ISO-8601로 보내 주세요")));
		}
	}

	private BusinessException alreadyOpen(ReadingSession open) {
		return new BusinessException(ErrorCode.SESSION_ALREADY_OPEN,
				Map.of("sessionId", open.publicId(), "bookId", openBookId(open)));
	}

	/** 열린 세션의 책은 지울 수 없으므로(BOOK_HAS_OPEN_SESSION) 늘 있다 */
	private String openBookId(ReadingSession open) {
		return books.publicId(open.bookId())
			.orElseThrow(() -> new IllegalStateException("열린 세션의 책이 없다 " + open.bookId()));
	}

	/** 세션을 읽은 뒤 그 책과 세션이 지워졌으면(책 삭제가 그 사이 커밋) 없는 세션과 같은 404 NOT_FOUND */
	private SessionView view(ReadingSession session) {
		return view(session, books.publicId(session.bookId())
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND)));
	}

	private static SessionView view(ReadingSession session, String bookPublicId) {
		return new SessionView(session.publicId(), bookPublicId, session.status().value(), session.startedAt(),
				session.endedAt(), session.endedReason() == null ? null : session.endedReason().value(), session.photoCount(),
				session.readSeconds());
	}

	/** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
	private long userId(String userPublicId) {
		return userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
	}

}
