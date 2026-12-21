package com.chaekmeokja.user.api;

/**
 * {@code DELETE /me} 본문. 검사는 서비스가 한다(사유 최대 길이가 설정 값이라서).
 *
 * @param confirm 두 번 확인 값. 정확히 {@code "DELETE"}
 * @param reason 선택
 */
record DeleteAccountRequest(String confirm, Reason reason) {

    /** @param code {@code not_using}·{@code missing_feature}·{@code privacy}·{@code hard_to_use}·{@code other} */
    record Reason(String code, String text) {}
}
