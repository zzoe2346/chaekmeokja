package com.chaekmeokja.action.application;

import java.util.List;

import com.chaekmeokja.action.domain.ActionItemRepository;
import com.chaekmeokja.highlight.HighlightActions;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 문장 상세의 "이 문장에서 나온 해보기"(MY-03). highlight가 둔 인터페이스를 action이 채운다.
 */
@Service
class ActionHighlightActions implements HighlightActions {

	private final ActionItemRepository items;

	ActionHighlightActions(ActionItemRepository items) {
		this.items = items;
	}

	@Override
	@Transactional(readOnly = true)
	public List<HighlightAction> forHighlight(long userId, long highlightId) {
		return items.findSavedBySource(userId, highlightId)
			.stream()
			.map(a -> new HighlightAction(a.publicId(), a.content(), a.status()))
			.toList();
	}

}
