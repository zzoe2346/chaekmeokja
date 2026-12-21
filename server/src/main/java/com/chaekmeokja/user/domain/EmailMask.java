package com.chaekmeokja.user.domain;

/**
 * 화면에 보여 줄 가린 이메일. API 예시 {@code tj***@icloud.com}처럼 앞 두 글자 + {@code ***} + 도메인.
 * 앞부분이 두 글자 이하면 한 글자만 남긴다(전부 드러나지 않게). 정확한 규칙은 SET-03에서 정한다.
 */
final class EmailMask {

    private EmailMask() {}

    static String mask(String email) {
        if (email == null) {
            return null;
        }
        int at = email.indexOf('@');
        if (at <= 0) {
            return "***";
        }
        int keep = at <= 2 ? 1 : 2;
        return email.substring(0, keep) + "***" + email.substring(at);
    }
}
