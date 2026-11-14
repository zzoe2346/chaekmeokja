package com.chaekmeokja.highlight.application;

import com.chaekmeokja.highlight.domain.HighlightRepository;
import com.chaekmeokja.user.AccountPurging;

import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** 계정을 완전히 지울 때 그 계정의 AI 교정 횟수와 남은 문장을 지운다(P-DATA-01, {@link AccountPurging}) */
@Component
class HighlightAccountPurgingListener {

	private final HighlightRepository highlights;

	HighlightAccountPurgingListener(HighlightRepository highlights) {
		this.highlights = highlights;
	}

	@EventListener
	@Transactional
	public void on(AccountPurging event) {
		highlights.deleteCorrectionUsageOfUser(event.userId());
		highlights.deleteAllOfUser(event.userId());
	}

}
