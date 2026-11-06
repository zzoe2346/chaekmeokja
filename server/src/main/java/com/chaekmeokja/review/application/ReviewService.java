package com.chaekmeokja.review.application;

import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.photo.PhotoRef;
import com.chaekmeokja.photo.Photos;
import com.chaekmeokja.review.domain.PageSentence;
import com.chaekmeokja.review.domain.PageSentenceRepository;
import com.chaekmeokja.review.domain.PageSheet;
import com.chaekmeokja.session.ReviewSession;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 되짚어 보기(docs/work/2026-11-05-review-look-back/spec.md). 남의 세션과 없는 세션은 같은 404 NOT_FOUND다.
 * 문장 글은 로그에 남기지 않는다.
 */
@Service
public class ReviewService {

	/** 분석이 끝난 사진 상태. 이 사진만 마칠 수 있고 {@code progress.ready}로 센다 */
	static final Set<String> ANALYZED = Set.of("ready", "low_ocr", "failed");

	/** 분석 중인 사진 상태. 있으면 앱이 다시 부른다({@code pollAfterMs}) */
	static final Set<String> ANALYZING = Set.of("queued", "processing");

	private final Sessions sessions;

	private final Photos photos;

	private final PageSentenceRepository pageSentences;

	private final UserAccounts userAccounts;

	private final PolicyProperties policies;

	ReviewService(Sessions sessions, Photos photos, PageSentenceRepository pageSentences, UserAccounts userAccounts,
			PolicyProperties policies) {
		this.sessions = sessions;
		this.photos = photos;
		this.pageSentences = pageSentences;
		this.userAccounts = userAccounts;
		this.policies = policies;
	}

	/**
	 * 세션의 사진을 {@code shotOrder} 순으로, 표시 묶음·추천과 함께(REV-01·02·03·06). 세션 상태는 따지지 않는다.
	 * 만료 세션을 먼저 닫으므로(SES-04) 쓰기 트랜잭션이다.
	 *
	 * @throws BusinessException 없거나 남의 세션이면 404 NOT_FOUND
	 */
	@Transactional
	public ReviewView get(String userPublicId, String sessionPublicId) {
		long userId = userId(userPublicId);
		ReviewSession session = sessions.findForReview(userId, sessionPublicId);
		List<PhotoRef> refs = photos.forSession(session.id());
		Map<Long, PageSheet> sheets = sheets(refs);
		List<ReviewView.Photo> items = refs.stream().map(ref -> photo(ref, sheets.get(ref.id()))).toList();
		int ready = (int) refs.stream().filter(r -> ANALYZED.contains(r.status())).count();
		boolean analyzing = refs.stream().anyMatch(r -> ANALYZING.contains(r.status()));
		return new ReviewView(session.publicId(), session.status(), new ReviewView.Progress(refs.size(), ready),
				analyzing ? policies.reviewPollMs() : null, items);
	}

	/**
	 * 사진의 페이지 문장 전체를 {@code idx} 순으로, 표시·추천 꼬리표와 함께(REV-14). 분석 전이면 빈 목록.
	 *
	 * @throws BusinessException 없거나 남의 사진이면 404, 다시 찍기로 바뀌었으면({@code replaced}) 409 INVALID_STATE
	 */
	@Transactional(readOnly = true)
	public SentencesView sentences(String userPublicId, String photoPublicId) {
		long userId = userId(userPublicId);
		PhotoRef photo = photos.find(userId, photoPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
		if ("replaced".equals(photo.status())) {
			throw new BusinessException(ErrorCode.INVALID_STATE);
		}
		PageSheet sheet = sheets(List.of(photo)).get(photo.id());
		return new SentencesView(sheet.sentences()
			.stream()
			.map(s -> new SentencesView.Sentence(s.idx(), s.rawText(), sheet.isMarked(s.idx()),
					sheet.isRecommended(s.idx())))
			.toList());
	}

	/** 문장을 보이는 사진({@code ready})의 문장표. 다른 사진은 빈 표 */
	private Map<Long, PageSheet> sheets(List<PhotoRef> refs) {
		List<Long> readyIds = refs.stream().filter(r -> "ready".equals(r.status())).map(PhotoRef::id).toList();
		Map<Long, List<PageSentence>> byImage = readyIds.isEmpty() ? Map.of()
				: pageSentences.findByImageIdInOrderByImageIdAscIdxAsc(readyIds)
					.stream()
					.collect(Collectors.groupingBy(PageSentence::imageId));
		return refs.stream()
			.collect(Collectors.toMap(PhotoRef::id,
					r -> byImage.containsKey(r.id())
							? PageSheet.of(byImage.get(r.id()), policies.reviewRecommendedMax()) : PageSheet.empty()));
	}

	private static ReviewView.Photo photo(PhotoRef ref, PageSheet sheet) {
		List<ReviewView.Marked> marked = sheet.marked()
			.stream()
			.map(g -> new ReviewView.Marked(g.range().start(), g.range().end(), sheet.text(g.range()), g.markType()))
			.toList();
		List<ReviewView.Recommended> recommended = sheet.recommended()
			.stream()
			.map(r -> new ReviewView.Recommended(r.start(), r.end(), sheet.text(r)))
			.toList();
		int other = sheet.sentenceCount() - sheet.markedSentenceCount() - recommended.size();
		return new ReviewView.Photo(ref.publicId(), ref.shotOrder(), ref.pageNumber(), ref.status(),
				sheet.sentenceCount(), other, marked, recommended);
	}

	/** 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게) */
	private long userId(String userPublicId) {
		return userAccounts.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
			.id();
	}

}
