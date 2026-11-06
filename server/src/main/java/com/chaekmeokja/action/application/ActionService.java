package com.chaekmeokja.action.application;

import java.time.Clock;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

import com.chaekmeokja.action.Actions;
import com.chaekmeokja.action.PendingAction;
import com.chaekmeokja.action.domain.ActionItem;
import com.chaekmeokja.action.domain.ActionItemRepository;
import com.chaekmeokja.action.domain.SuggestionState;
import com.chaekmeokja.action.domain.SuggestionStateRepository;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.pagination.Cursor;
import com.chaekmeokja.common.pagination.CursorPage;
import com.chaekmeokja.common.pagination.PageRequest;
import com.chaekmeokja.highlight.HighlightRef;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.user.UserAccounts;

import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 저장한 해보기 보기·고치기·완료 표시(MY-06·07·08). 남의 것, 저장하지 않은 제안, 지운 것은 모두 같은 404다.
 */
@Service
public class ActionService implements Actions {

	private final ActionItemRepository items;

	private final Highlights highlights;

	private final Books books;

	private final UserAccounts userAccounts;

	private final PolicyProperties policies;

	private final Clock clock;

	private final SuggestionStateRepository states;

	ActionService(ActionItemRepository items, SuggestionStateRepository states, Highlights highlights, Books books,
			UserAccounts userAccounts, PolicyProperties policies, Clock clock) {
		this.items = items;
		this.states = states;
		this.highlights = highlights;
		this.books = books;
		this.userAccounts = userAccounts;
		this.policies = policies;
		this.clock = clock;
	}

	/**
	 * 목록 한 쪽(MY-06).
	 *
	 * @param status {@code todo}(기본)·{@code done}
	 * @param bookPublicId 이 책만, 없으면 모두
	 * @throws BusinessException {@code status}가 그 밖이면 422 VALIDATION_FAILED, 남의 책·없는 책이면 404
	 */
	@Transactional(readOnly = true)
	public ActionPage list(String userPublicId, String status, String bookPublicId, PageRequest page) {
		String wanted = status == null ? ActionItem.TODO : status;
		if (!ActionItem.TODO.equals(wanted) && !ActionItem.DONE.equals(wanted)) {
			throw new BusinessException(ErrorCode.VALIDATION_FAILED,
					Map.of("fields", Map.of("status", "status는 todo나 done만 보낼 수 있어요")));
		}
		long userId = userId(userPublicId);
		Long bookId = bookPublicId == null ? null : books.find(userId, bookPublicId).id();
		Cursor cursor = page.cursor();
		List<ActionItem> fetched = items.findPage(userId, wanted, bookId, cursor == null ? null : time(cursor),
				cursor == null ? null : cursor.id(), page.fetchSize());
		CursorPage<ActionItem> rows = CursorPage.of(fetched, page,
				item -> new Cursor(sortedAt(item).toString(), item.publicId()));
		List<ActionView> views = views(rows.items());
		ActionPage.Counts counts = new ActionPage.Counts(items.countSaved(userId, ActionItem.TODO, bookId),
				items.countSaved(userId, ActionItem.DONE, bookId));
		return new ActionPage(views, rows.nextCursor(), counts);
	}

	/** 상세(MY-07). @throws BusinessException 남의 것·저장하지 않은 제안·지운 것은 404 */
	@Transactional(readOnly = true)
	public ActionView detail(String userPublicId, String actionPublicId) {
		return views(List.of(saved(userId(userPublicId), actionPublicId))).getFirst();
	}

	/**
	 * 문구를 고치거나 완료를 표시한다(MY-06·08). 보낸 칸만 바꾼다.
	 *
	 * @throws BusinessException 칸이 없거나 틀리면 422 VALIDATION_FAILED, 대상이 없으면 404
	 */
	@Transactional
	public ActionView change(String userPublicId, String actionPublicId, ActionChange change) {
		String content = checkedContent(change);
		long userId = userId(userPublicId);
		ActionItem item = items.findSavedForUpdate(actionPublicId, userId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
		Instant now = clock.instant();
		if (content != null) {
			item.edit(content, now);
		}
		if (ActionItem.DONE.equals(change.status())) {
			item.markDone(now);
		}
		else if (ActionItem.TODO.equals(change.status())) {
			item.markTodo(now);
		}
		items.flush();
		return views(List.of(item)).getFirst();
	}

	/** 지운다(MY-09). 이미 지웠으면 그대로. 출처 문장은 건드리지 않는다. @throws BusinessException 대상이 없으면 404 */
	@Transactional
	public void delete(String userPublicId, String actionPublicId) {
		ActionItem item = savedWithDeleted(userId(userPublicId), actionPublicId);
		item.delete(clock.instant());
		items.flush();
	}

	/**
	 * 지운 지 {@code action-restore-seconds}가 안 됐으면 되살린다(MY-09). 지우지 않았으면 그대로.
	 *
	 * @throws BusinessException 대상이 없으면 404, 너무 오래됐으면 410 RESTORE_EXPIRED
	 */
	@Transactional
	public ActionView restore(String userPublicId, String actionPublicId) {
		ActionItem item = savedWithDeleted(userId(userPublicId), actionPublicId);
		Instant now = clock.instant();
		if (item.deletedAt() != null) {
			Instant oldest = now.minusSeconds(policies.actionRestoreSeconds());
			if (!item.deletedAt().isAfter(oldest)) {
				throw new BusinessException(ErrorCode.RESTORE_EXPIRED);
			}
			item.restore(now);
			items.flush();
		}
		return views(List.of(item)).getFirst();
	}

	@Override
	@Transactional(readOnly = true)
	public List<PendingAction> pending(long userId, int limit) {
		List<SuggestionState> generated = states.findByUserIdAndStatusOrderByGeneratedAtDesc(userId,
				SuggestionState.GENERATED, Limit.of(limit));
		if (generated.isEmpty()) {
			return List.of();
		}
		Map<Long, Integer> proposed = new HashMap<>();
		for (Object[] row : items.countProposed(generated.stream().map(SuggestionState::sessionId).toList())) {
			proposed.put((Long) row[0], ((Number) row[1]).intValue());
		}
		return generated.stream()
			.map(s -> new PendingAction(s.sessionId(), proposed.getOrDefault(s.sessionId(), 0), s.generatedAt()))
			.toList();
	}

	@Override
	@Transactional(readOnly = true)
	public long pendingCount(long userId) {
		return states.countByUserIdAndStatus(userId, SuggestionState.GENERATED);
	}

	@Override
	@Transactional(readOnly = true)
	public int countForBook(long userId, long bookId) {
		return Math.toIntExact(items.countSaved(userId, ActionItem.TODO, bookId)
				+ items.countSaved(userId, ActionItem.DONE, bookId));
	}

	/** 칸 검사. 고칠 문구를 돌려준다(없으면 null) */
	private String checkedContent(ActionChange change) {
		if (change == null || (change.content() == null && change.status() == null)) {
			throw invalid("content", "고칠 칸을 보내 주세요");
		}
		if (change.status() != null && !ActionItem.TODO.equals(change.status())
				&& !ActionItem.DONE.equals(change.status())) {
			throw invalid("status", "status는 todo나 done만 보낼 수 있어요");
		}
		if (change.content() == null) {
			return null;
		}
		String content = change.content().strip();
		int length = content.codePointCount(0, content.length());
		if (length < 1 || length > policies.actionContentMaxLength()) {
			throw invalid("content", "문구는 1자부터 " + policies.actionContentMaxLength() + "자까지예요");
		}
		return content;
	}

	private ActionItem savedWithDeleted(long userId, String actionPublicId) {
		return items.findSavedWithDeleted(actionPublicId, userId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	private ActionItem saved(long userId, String actionPublicId) {
		return items.findSaved(actionPublicId, userId).orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	/** 근거 문장과 책 제목을 붙인다 */
	private List<ActionView> views(List<ActionItem> rows) {
		Map<Long, HighlightRef> refs = highlights
			.refs(rows.stream().flatMap(r -> r.sourceHighlightIds().stream()).distinct().toList())
			.stream()
			.collect(Collectors.toMap(HighlightRef::id, r -> r));
		Map<Long, String> titles = books.titles(rows.stream().map(ActionItem::bookId).distinct().toList());
		return rows.stream()
			.map(r -> new ActionView(r.publicId(), r.content(), r.status(), r.savedAt(), r.doneAt(),
					sources(r.sourceHighlightIds(), refs, titles.get(r.bookId()))))
			.toList();
	}

	private static List<SuggestionsView.Source> sources(Collection<Long> sourceIds, Map<Long, HighlightRef> refs,
			String bookTitle) {
		return sourceIds.stream()
			.map(refs::get)
			.filter(r -> r != null)
			.map(r -> new SuggestionsView.Source(r.publicId(), r.text(), bookTitle, r.page()))
			.toList();
	}

	private static Instant sortedAt(ActionItem item) {
		return ActionItem.DONE.equals(item.status()) ? item.doneAt() : item.savedAt();
	}

	private static Instant time(Cursor cursor) {
		try {
			return Instant.parse(cursor.value());
		}
		catch (DateTimeParseException e) {
			throw Cursor.invalid();
		}
	}

	private static BusinessException invalid(String field, String message) {
		return new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of(field, message)));
	}

	private long userId(String userPublicId) {
		return userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
	}

}
