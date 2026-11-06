package com.chaekmeokja.action.domain;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

import jakarta.persistence.CollectionTable;
import jakarta.persistence.Column;
import jakarta.persistence.ElementCollection;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.OrderBy;
import jakarta.persistence.Table;

/**
 * 제안과 저장한 해보기(ACTION_ITEMS). 사용자·세션·책은 ID 값으로만 가리킨다. 상태는 {@code proposed}로 태어나
 * {@code todo}·{@code dismissed}·{@code replaced}로, 저장한 것은 {@code todo}·{@code done} 사이를 오간다.
 */
@Entity
@Table(name = "action_items")
public class ActionItem {

	public static final String PROPOSED = "proposed";

	public static final String TODO = "todo";

	public static final String DONE = "done";

	public static final String DISMISSED = "dismissed";

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(nullable = false, updatable = false)
	private String publicId;

	@Column(nullable = false, updatable = false)
	private Long userId;

	@Column(nullable = false, updatable = false)
	private Long sessionId;

	@Column(nullable = false, updatable = false)
	private Long bookId;

	@Column(nullable = false, updatable = false)
	private int slot;

	@Column(nullable = false)
	private String status;

	@Column(nullable = false)
	private String content;

	@Column(nullable = false, updatable = false)
	private String originalContent;

	private Instant savedAt;

	private Instant doneAt;

	private Instant deletedAt;

	@Column(nullable = false, updatable = false)
	private Instant createdAt;

	@Column(nullable = false)
	private Instant updatedAt;

	@ElementCollection(fetch = FetchType.EAGER)
	@CollectionTable(name = "action_sources", joinColumns = @JoinColumn(name = "action_id"))
	@OrderBy("position")
	private List<ActionSource> sources = new ArrayList<>();

	protected ActionItem() {
	}

	/** LLM이 낸 제안 하나({@code proposed}) */
	public static ActionItem propose(String publicId, long userId, long sessionId, long bookId, int slot, String content,
			List<Long> sourceHighlightIds, Instant now) {
		ActionItem item = new ActionItem();
		item.publicId = publicId;
		item.userId = userId;
		item.sessionId = sessionId;
		item.bookId = bookId;
		item.slot = slot;
		item.status = PROPOSED;
		item.content = content;
		item.originalContent = content;
		item.createdAt = now;
		item.updatedAt = now;
		for (int i = 0; i < sourceHighlightIds.size(); i++) {
			item.sources.add(new ActionSource(sourceHighlightIds.get(i), i));
		}
		return item;
	}

	/** 골라 저장한다({@code todo}). {@code content}가 오면 고친 문구로 바꾸고 LLM 문구({@code original_content})는 그대로 둔다 */
	public void keep(String editedContent, Instant now) {
		this.status = TODO;
		if (editedContent != null) {
			this.content = editedContent;
		}
		this.savedAt = now;
		this.updatedAt = now;
	}

	/** 저장한 해보기의 문구를 고친다(MY-08). LLM 문구는 그대로 */
	public void edit(String newContent, Instant now) {
		this.content = newContent;
		this.updatedAt = now;
	}

	/** 해본 것으로({@code done_at = 지금}). 이미 {@code done}이면 그대로 */
	public void markDone(Instant now) {
		if (!DONE.equals(status)) {
			this.status = DONE;
			this.doneAt = now;
			this.updatedAt = now;
		}
	}

	/** 해볼 것으로 되돌린다({@code done_at = null}). 이미 {@code todo}면 그대로 */
	public void markTodo(Instant now) {
		if (!TODO.equals(status)) {
			this.status = TODO;
			this.doneAt = null;
			this.updatedAt = now;
		}
	}

	/** 지운다(MY-09). 이미 지웠으면 {@code deleted_at} 그대로 */
	public void delete(Instant now) {
		if (deletedAt == null) {
			this.deletedAt = now;
			this.updatedAt = now;
		}
	}

	/** 되살린다. 지우지 않았으면 그대로 */
	public void restore(Instant now) {
		if (deletedAt != null) {
			this.deletedAt = null;
			this.updatedAt = now;
		}
	}

	/** 고르지 않았다({@code dismissed}) */
	public void dismiss(Instant now) {
		this.status = DISMISSED;
		this.updatedAt = now;
	}

	public Long id() {
		return id;
	}

	public String publicId() {
		return publicId;
	}

	public long sessionId() {
		return sessionId;
	}

	public long bookId() {
		return bookId;
	}

	public int slot() {
		return slot;
	}

	public String status() {
		return status;
	}

	public String content() {
		return content;
	}

	public String originalContent() {
		return originalContent;
	}

	public Instant savedAt() {
		return savedAt;
	}

	public Instant doneAt() {
		return doneAt;
	}

	public Instant deletedAt() {
		return deletedAt;
	}

	/** 근거 문장 내부 ID, 근거 순서 */
	public List<Long> sourceHighlightIds() {
		return sources.stream().map(ActionSource::highlightId).toList();
	}

}
