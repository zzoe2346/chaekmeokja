package com.chaekmeokja.action;

/**
 * 다른 모듈이 쓰는 해보기(spec "다른 모듈에 채우는 것"). 사용자·책은 내부 ID로 받는다.
 */
public interface Actions {

	/** 그 책의 저장한 해보기({@code todo}·{@code done}) 수, 지운 것 빼고(LIB-04 {@code actionCount}) */
	int countForBook(long userId, long bookId);

}
