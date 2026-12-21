package com.chaekmeokja.auth.application;

import com.chaekmeokja.user.UserAccount;
import java.util.List;

/**
 * 로그인 결과. api가 응답으로 옮긴다.
 *
 * @param providers 이 계정에 연결된 공급자
 */
public record LoginResult(
        String accessToken,
        String refreshToken,
        long expiresIn,
        boolean newUser,
        UserAccount user,
        List<String> providers) {}
