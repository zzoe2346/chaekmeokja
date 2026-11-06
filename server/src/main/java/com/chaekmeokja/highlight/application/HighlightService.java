package com.chaekmeokja.highlight.application;

import java.time.Clock;
import java.time.Instant;
import java.util.List;

import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.highlight.NewHighlight;
import com.chaekmeokja.highlight.SavedHighlight;
import com.chaekmeokja.highlight.domain.Highlight;
import com.chaekmeokja.highlight.domain.HighlightRepository;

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

	HighlightService(HighlightRepository highlights, PublicIdGenerator ids, Clock clock) {
		this.highlights = highlights;
		this.ids = ids;
		this.clock = clock;
	}

	@Override
	@Transactional
	public List<SavedHighlight> confirm(List<NewHighlight> rows) {
		Instant now = clock.instant();
		return rows.stream()
			.map(r -> highlights.save(Highlight.create(ids.generate(IdPrefix.HIGHLIGHT), r.userId(), r.sessionId(),
					r.imageId(), r.start(), r.end(), r.sentenceCount(), r.text(), r.markType(), r.detectedBy(),
					r.reviewStatus(), now)))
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

	private static SavedHighlight saved(Highlight h) {
		return new SavedHighlight(h.id(), h.publicId(), h.sentenceCount(), CONFIRMED.equals(h.reviewStatus()));
	}

}
