package com.chaekmeokja.user;

import java.util.List;
import java.util.Optional;

/**
 * 다른 모듈이 계정을 만들고 찾는 공개 인터페이스. auth가 첫 로그인 때 계정을 만든다.
 * <p>
 * 호출한 쪽의 트랜잭션에 함께 묶인다. auth는 공급자 연결 저장이 실패하면 만든 계정도 함께 되돌린다.
 * <p>
 * 지운 계정({@code users.deleted_at}이 찍힌 계정)은 찾지 않는다(SET-05).
 */
public interface UserAccounts {

    /** 새 계정. 이메일은 공급자가 주지 않으면 {@code null}이다(P-AUTH-02) */
    UserAccount register(String email);

    /** @throws com.chaekmeokja.common.error.BusinessException 없거나 지운 계정이면 404 NOT_FOUND */
    UserAccount get(long userId);

    /**
     * 손님 계정에 공급자 이메일을 넣는다. 이미 이메일이 있거나 {@code email}이 {@code null}이면 그대로 둔다.
     * @return 바뀐 뒤의 계정. 없거나 지운 계정이면 404 NOT_FOUND
     */
    UserAccount attachEmail(long userId, String email);

    /** 내부 ID로 찾는다. 없거나 지운 계정이면 빈 값 */
    Optional<UserAccount> find(long userId);

    /** 액세스 토큰의 사용자 ID(us_…)로 찾는다. 없거나 지운 계정이면 빈 값 */
    Optional<UserAccount> findByPublicId(String publicId);

    /**
     * 액세스 토큰의 사용자 ID(us_…)를 내부 ID로 바꾼다. 로그인이 필요한 유스케이스가 맨 먼저 부른다.
     *
     * @throws com.chaekmeokja.common.error.BusinessException 토큰은 맞는데 계정이 없거나 지웠으면 401 UNAUTHORIZED(다시 로그인하게)
     */
    long requireId(String publicId);

    /** 알림 시간을 이미 물었는지(ACT-06). 없거나 지운 계정이면 {@code true}(묻지 않게) */
    boolean notificationAsked(long userId);

    /** 살아 있는 계정인지. auth 보안 설정이 요청마다 액세스 토큰의 sub로 본다 */
    boolean isActive(String publicId);

    /**
     * 복습(reminder)이 차례로 훑는 살아 있는 계정의 설정. 내부 ID가 {@code afterUserId}보다 큰 것부터 내부 ID 순으로 최대 {@code limit}개.
     * 지운 계정은 빠진다
     */
    List<ReminderProfile> reminderProfiles(long afterUserId, int limit);

    /** 그 계정의 복습 설정. 없거나 지운 계정이면 빈 값 */
    Optional<ReminderProfile> reminderProfile(long userId);
}
