package com.chaekmeokja.user;

import java.util.List;

/**
 * 계정 삭제 때 auth가 지운 공급자 연결에서 꺼낸 것. user는 안을 보지 않고, 커밋한 뒤 공급자 쪽 해지를 부를 때 그대로 돌려준다.
 *
 * @param encryptedAppleRefreshTokens 암호화한 애플 리프레시 토큰(D01). 애플 연결이 없으면 빈 목록
 */
public record DisconnectedProviders(List<String> encryptedAppleRefreshTokens) {

    public DisconnectedProviders {
        encryptedAppleRefreshTokens = List.copyOf(encryptedAppleRefreshTokens);
    }
}
