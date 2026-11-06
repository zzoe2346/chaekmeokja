package com.chaekmeokja.action.application;

import com.chaekmeokja.action.domain.ActionItemRepository;
import com.chaekmeokja.action.domain.SuggestionStateRepository;
import com.chaekmeokja.session.SessionsDeleting;

import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 세션을 지울 때 그 세션의 해보기·근거·제안 상태를 지운다(LIB-05, spec "책 지우기"). 세션 행을 지우기 전, 같은 트랜잭션이다.
 */
@Component
class ActionSessionsDeletingListener {

	private final ActionItemRepository items;

	private final SuggestionStateRepository states;

	ActionSessionsDeletingListener(ActionItemRepository items, SuggestionStateRepository states) {
		this.items = items;
		this.states = states;
	}

	@EventListener
	@Transactional
	public void on(SessionsDeleting event) {
		if (event.sessionIds().isEmpty()) {
			return;
		}
		items.deleteBySessions(event.sessionIds());
		states.deleteBySessions(event.sessionIds());
	}

}
