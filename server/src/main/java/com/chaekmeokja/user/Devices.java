package com.chaekmeokja.user;

import java.util.List;

/**
 * 다른 모듈이 푸시를 받을 기기를 읽는 공개 인터페이스. reminder가 복습 푸시를 보낼 때 쓴다(RVW-01).
 */
public interface Devices {

    /** 그 계정에 등록된 기기, 등록 순서는 정하지 않는다. 없으면 빈 목록 */
    List<PushTarget> pushTargets(long userId);

    /**
     * 기기 행을 지운다. 애플이 무효라고 답한 토큰(410 등)이라 다시 보내지 않게 한다. 그 사이 같은 기기가 새 토큰이나 다른 계정으로 다시
     * 등록됐으면 지우지 않는다(토큰이 같을 때만). 없으면 아무것도 하지 않는다
     */
    void remove(String deviceId, String pushToken);
}
