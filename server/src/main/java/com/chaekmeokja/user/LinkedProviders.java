package com.chaekmeokja.user;

import java.util.List;

/**
 * 계정에 연결된 로그인 공급자. 공급자 연결은 auth가 가지고 있어 auth가 구현한다.
 * <p>
 * user가 auth를 직접 부르면 auth → user(계정 만들기)와 함께 순환이 생겨서, user는 이 인터페이스만 알고 auth가 구현한다.
 */
public interface LinkedProviders {

    /** 연결한 순서대로. 예: {@code ["apple"]} */
    List<String> of(long userId);

    /**
     * 계정 삭제(SET-05): 그 계정의 리프레시 토큰을 모두 폐기하고 공급자 연결을 지운다. 지우기 전에 암호화한 애플 리프레시 토큰을 꺼내 돌려준다.
     * 부르는 쪽 트랜잭션에 함께 묶인다(삭제가 실패하면 함께 되돌린다). 같은 계정의 토큰 갱신과는 줄을 세워, 삭제 뒤 살아 있는 토큰이 없다.
     */
    DisconnectedProviders disconnect(long userId);

    /**
     * 계정 삭제가 커밋된 뒤 공급자 쪽 토큰을 해지한다(애플, D01). 트랜잭션 밖에서 부른다(외부 HTTP). 실패해도 던지지 않는다.
     */
    void revokeAtProviders(DisconnectedProviders disconnected);
}
