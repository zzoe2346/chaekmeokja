package com.chaekmeokja.user;

/**
 * 다른 모듈에 보여 주는 계정. 이메일 전문은 내보내지 않고 가린 값만 둔다.
 *
 * @param id 내부 ID. 모듈 사이 참조에만 쓰고 API로 내보내지 않는다
 * @param publicId API로 내보내는 ID(us_…)
 * @param emailMasked 가린 이메일. 이메일이 없는 계정이면 {@code null}
 */
public record UserAccount(long id, String publicId, String emailMasked) {
}
