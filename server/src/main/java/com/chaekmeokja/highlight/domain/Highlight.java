package com.chaekmeokja.highlight.domain;

import java.time.Instant;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * 내 문장(HIGHLIGHTS). 사용자·세션·사진은 ID 값으로만 가리킨다. 되짚어 보기 완료가 만든다(REV-12).
 */
@Entity
@Table(name = "highlights")
public class Highlight {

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
	private Long imageId;

	@Column(updatable = false)
	private Integer sentenceStartIdx;

	@Column(updatable = false)
	private Integer sentenceEndIdx;

	@Column(nullable = false, updatable = false)
	private int sentenceCount;

	@Column(nullable = false, updatable = false)
	private String text;

	/** MY-05가 쓴다. 있으면 보여 줄 글이다 */
	@Column(insertable = false, updatable = false)
	private String editedText;

	@Column(nullable = false, updatable = false)
	private String markType;

	@Column(nullable = false, updatable = false)
	private String detectedBy;

	@Column(nullable = false)
	private String reviewStatus;

	/** MY-05가 쓴다 */
	@Column(insertable = false, updatable = false)
	private Instant deletedAt;

	@Column(nullable = false, updatable = false)
	private Instant createdAt;

	@Column(nullable = false)
	private Instant updatedAt;

	protected Highlight() {
	}

	public static Highlight create(String publicId, long userId, long sessionId, long imageId, Integer start,
			Integer end, int sentenceCount, String text, String markType, String detectedBy, String reviewStatus,
			Instant now) {
		Highlight h = new Highlight();
		h.publicId = publicId;
		h.userId = userId;
		h.sessionId = sessionId;
		h.imageId = imageId;
		h.sentenceStartIdx = start;
		h.sentenceEndIdx = end;
		h.sentenceCount = sentenceCount;
		h.text = text;
		h.markType = markType;
		h.detectedBy = detectedBy;
		h.reviewStatus = reviewStatus;
		h.createdAt = now;
		h.updatedAt = now;
		return h;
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

	public long imageId() {
		return imageId;
	}

	/** 보여 줄 글: 고친 글이 있으면 그것 */
	public String shownText() {
		return editedText != null ? editedText : text;
	}

	public int sentenceCount() {
		return sentenceCount;
	}

	public String reviewStatus() {
		return reviewStatus;
	}

}
