package com.chaekmeokja.library.application;

import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

import com.chaekmeokja.action.Actions;
import com.chaekmeokja.action.PendingAction;
import com.chaekmeokja.book.BookChange;
import com.chaekmeokja.book.BookCounts;
import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.book.OwnedBook;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.RecentHighlight;
import com.chaekmeokja.highlight.ReviewHighlight;
import com.chaekmeokja.reminder.TodayReviews;
import com.chaekmeokja.review.Reviews;
import com.chaekmeokja.session.EndedRef;
import com.chaekmeokja.session.EndedSession;
import com.chaekmeokja.session.ReviewingSession;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 서재 홈({@code GET /library}, LIB-01)과 책 상세({@code GET·PATCH /books/{bookId}}, LIB-04). 다른 모듈의 공개
 * 인터페이스를 모아 응답을 만든다. 표가 없다.
 * book·session·review·action·highlight·reminder(오늘의 복습)를 부른다.
 */
@Service
public class LibraryService {

	private final Books books;

	private final Sessions sessions;

	private final Reviews reviews;

	private final UserAccounts userAccounts;

	private final PolicyProperties policies;

	private final Actions actions;

	private final Highlights highlights;

	private final TodayReviews todayReviews;

	LibraryService(Books books, Sessions sessions, Reviews reviews, UserAccounts userAccounts, PolicyProperties policies,
			Actions actions, Highlights highlights, TodayReviews todayReviews) {
		this.todayReviews = todayReviews;
		this.highlights = highlights;
		this.books = books;
		this.sessions = sessions;
		this.reviews = reviews;
		this.userAccounts = userAccounts;
		this.policies = policies;
		this.actions = actions;
	}

	/**
	 * 수와 목록은 따로 읽는다(READ COMMITTED). 그 사이에 책이 더해지면 한 권 어긋날 수 있고, 다음에 열 때 맞는다.
	 * 열린 세션을 읽을 때 만료 세션을 닫으므로(SES-04) 쓰기 트랜잭션이다.
	 */
	@Transactional
	public Library find(String userPublicId) {
		long userId = userId(userPublicId);
		BookCounts counts = books.countByStatus(userId);
		var openSession = sessions.openSession(userId).orElse(null);
		List<BookSummary> reading = books.readingBooks(userId, policies.libraryReadingBooksLimit());
		return new Library(openSession, pending(userId), sessions.reviewingCount(userId) + actions.pendingCount(userId), reading, counts.reading(),
				counts.finished(), recentHighlights(userId),
				byPublicId(books.idsOf(userId, reading.stream().map(BookSummary::id).toList()),
						ids -> highlights.countByBook(userId, ids)),
				todayReview(userId));
	}

	/** LIB-01. 문장의 책 제목은 book에서 붙인다(QA10-09) */
	private List<RecentHighlightLine> recentHighlights(long userId) {
		List<RecentHighlight> recent = highlights.recent(userId, policies.libraryRecentHighlightsLimit());
		Map<Long, String> titles = books.titles(recent.stream().map(RecentHighlight::bookId).distinct().toList());
		return recent.stream()
			.map(h -> new RecentHighlightLine(h.publicId(), h.text(), titles.get(h.bookId()), h.page()))
			.toList();
	}

	/** RVW-04. 오늘 행이 없으면 reminder가 그 자리에서 만든다. 글·쪽·남긴 시각은 highlight, 책 제목은 book에서 붙인다 */
	private TodayReviewLine todayReview(long userId) {
		return todayReviews.today(userId)
			.flatMap(today -> highlights.forReview(userId, List.of(today.highlightId()))
				.stream()
				.filter(ReviewHighlight::active)
				.findFirst()
				.map(h -> new TodayReviewLine(today.reviewPublicId(), h.publicId(), h.text(),
						books.titles(List.of(h.bookId())).get(h.bookId()), h.page(), h.createdAt())))
			.orElse(null);
	}

	/**
	 * 책 상세(LIB-04). 끝난 세션을 읽을 때 만료 세션을 닫으므로(SES-04) 쓰기 트랜잭션이다.
	 *
	 * @throws BusinessException 없거나 남의 책이면 404 NOT_FOUND
	 */
	@Transactional
	public BookDetail bookDetail(String userPublicId, String bookPublicId) {
		long userId = userId(userPublicId);
		return detail(userId, books.find(userId, bookPublicId));
	}

	/**
	 * 책을 고치고 상세를 돌려준다(LIB-05, LIB-06). 한 트랜잭션이다.
	 *
	 * @throws BusinessException 칸이 틀리면 422, 없거나 남의 책이면 404, 다른 책과 같아지면 409 BOOK_DUPLICATE
	 */
	@Transactional
	public BookDetail changeBook(String userPublicId, String bookPublicId, BookChange change) {
		long userId = userId(userPublicId);
		return detail(userId, books.change(userId, bookPublicId, change));
	}

	/** REV-13·ACT-07. 되짚어 보기 줄과 해보기 줄을 끝난 시각 최근 순으로 섞어 {@code library-pending-limit}개 */
	private List<PendingLine> pending(long userId) {
		int limit = policies.libraryPendingLimit();
		List<PendingLine> lines = new ArrayList<>(pendingReviews(userId));
		lines.addAll(pendingSuggestions(userId, limit));
		lines.sort(Comparator.comparing(PendingLine::endedAt).reversed());
		return List.copyOf(lines.subList(0, Math.min(limit, lines.size())));
	}

	/** ACT-07. 고르다 만 제안이 있는 세션과 그 책 제목 */
	private List<PendingSuggestion> pendingSuggestions(long userId, int limit) {
		List<PendingAction> pending = actions.pending(userId, limit);
		if (pending.isEmpty()) {
			return List.of();
		}
		Map<Long, EndedRef> ended = sessions.ended(pending.stream().map(PendingAction::sessionId).toList())
			.stream()
			.collect(Collectors.toMap(EndedRef::id, e -> e));
		Map<Long, String> titles = books.titles(ended.values().stream().map(EndedRef::bookId).distinct().toList());
		return pending.stream()
			.filter(p -> ended.containsKey(p.sessionId()))
			.map(p -> {
				EndedRef session = ended.get(p.sessionId());
				return new PendingSuggestion(session.publicId(), titles.get(session.bookId()), p.suggestionCount(),
						session.endedAt());
			})
			.toList();
	}

	/** REV-13. 세션·임시 저장·책 제목을 한 번씩 모아 읽는다 */
	private List<PendingReview> pendingReviews(long userId) {
		List<ReviewingSession> reviewing = sessions.reviewing(userId, policies.libraryPendingLimit());
		if (reviewing.isEmpty()) {
			return List.of();
		}
		Map<Long, Integer> drafted = reviews.draftedPhotoCounts(reviewing.stream().map(ReviewingSession::id).toList());
		Map<Long, String> titles = books.titles(reviewing.stream().map(ReviewingSession::bookId).distinct().toList());
		return reviewing.stream()
			.map(s -> new PendingReview(s.publicId(), titles.get(s.bookId()), s.photoCount(),
					Math.max(0, s.photoCount() - drafted.getOrDefault(s.id(), 0)), s.endedAt()))
			.toList();
	}

	private BookDetail detail(long userId, OwnedBook owned) {
		List<EndedSession> ended = sessions.recentEnded(userId, owned.id(), policies.bookDetailSessionsLimit());
		int highlightCount = highlights.countByBook(userId, List.of(owned.id())).getOrDefault(owned.id(), 0);
		return new BookDetail(owned.book(), ended, sessions.endedCount(userId, owned.id()),
				actions.countForBook(userId, owned.id()), highlightCount,
				byPublicId(sessions.idsOf(userId, ended.stream().map(EndedSession::id).toList()),
						ids -> highlights.countBySession(userId, ids)));
	}

	/** 내부 ID로 센 수를 공개 ID 열쇠로 바꾼다. 응답은 공개 ID만 안다 */
	private static Map<String, Integer> byPublicId(Map<String, Long> ids,
			Function<Collection<Long>, Map<Long, Integer>> count) {
		Map<Long, Integer> counts = count.apply(ids.values());
		return ids.entrySet()
			.stream()
			.collect(Collectors.toMap(Map.Entry::getKey, e -> counts.getOrDefault(e.getValue(), 0)));
	}

	/** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
	private long userId(String userPublicId) {
		return userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
	}

}
