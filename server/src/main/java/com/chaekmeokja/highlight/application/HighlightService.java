package com.chaekmeokja.highlight.application;

import java.time.Clock;
import java.time.Instant;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.function.Function;
import java.util.stream.Collectors;

import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.highlight.HighlightRef;
import com.chaekmeokja.highlight.HighlightText;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.NewHighlight;
import com.chaekmeokja.highlight.SavedHighlight;
import com.chaekmeokja.highlight.domain.Highlight;
import com.chaekmeokja.highlight.domain.HighlightRepository;
import com.chaekmeokja.photo.PhotoRef;
import com.chaekmeokja.photo.Photos;
import com.chaekmeokja.session.Sessions;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 내 문장 만들기와 읽기. 다른 모듈에는 {@link Highlights}로 보인다. 목록·검색 API는 highlights 폴더가 더한다.
 */
@Service
public class HighlightService implements Highlights {

	private static final String CONFIRMED = "confirmed";

	private final HighlightRepository highlights;

	private final PublicIdGenerator ids;

	private final Clock clock;

	private final Photos photos;

	private final Sessions sessions;

	HighlightService(HighlightRepository highlights, PublicIdGenerator ids, Clock clock, Photos photos,
			Sessions sessions) {
		this.photos = photos;
		this.sessions = sessions;
		this.highlights = highlights;
		this.ids = ids;
		this.clock = clock;
	}

	@Override
	@Transactional
	public List<SavedHighlight> confirm(List<NewHighlight> rows) {
		Instant now = clock.instant();
		Map<Long, Long> bookIds = new HashMap<>();
		return rows.stream()
			.map(r -> highlights.save(Highlight.create(ids.generate(IdPrefix.HIGHLIGHT), r.userId(), r.sessionId(),
					r.imageId(), bookIds.computeIfAbsent(r.sessionId(), sessions::bookIdOf), r.start(), r.end(),
					r.sentenceCount(), r.text(), r.markType(), r.detectedBy(), r.reviewStatus(), now)))
			.map(HighlightService::saved)
			.toList();
	}

	@Override
	@Transactional(readOnly = true)
	public List<SavedHighlight> forSession(long sessionId) {
		return highlights.findBySessionIdAndReviewStatusOrderByIdAsc(sessionId, CONFIRMED)
			.stream()
			.map(HighlightService::saved)
			.toList();
	}

	@Override
	@Transactional(readOnly = true)
	public List<HighlightText> confirmedOf(long sessionId) {
		return highlights.findBySessionIdAndReviewStatusAndDeletedAtIsNullOrderByIdAsc(sessionId, CONFIRMED)
			.stream()
			.map(h -> new HighlightText(h.id(), h.publicId(), h.shownText()))
			.toList();
	}

	@Override
	@Transactional(readOnly = true)
	public Optional<Long> firstConfirmedSessionId(long userId) {
		return highlights.findFirstByUserIdAndReviewStatusOrderByIdAsc(userId, CONFIRMED).map(Highlight::sessionId);
	}

	@Override
	@Transactional(readOnly = true)
	public List<HighlightRef> refs(Collection<Long> highlightIds) {
		if (highlightIds.isEmpty()) {
			return List.of();
		}
		List<Highlight> rows = highlights.findAllById(highlightIds);
		Map<Long, Integer> pages = photos
			.forSessions(rows.stream().map(Highlight::sessionId).distinct().toList())
			.stream()
			.filter(p -> p.pageNumber() != null)
			.collect(Collectors.toMap(PhotoRef::id, PhotoRef::pageNumber));
		return rows.stream()
			.map(h -> new HighlightRef(h.id(), h.publicId(), h.shownText(), pages.get(h.imageId())))
			.toList();
	}

	private static SavedHighlight saved(Highlight h) {
		return new SavedHighlight(h.id(), h.publicId(), h.sentenceCount(), CONFIRMED.equals(h.reviewStatus()));
	}

}
