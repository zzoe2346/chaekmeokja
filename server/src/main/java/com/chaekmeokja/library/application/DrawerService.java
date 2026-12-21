package com.chaekmeokja.library.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.photo.PhotoRef;
import com.chaekmeokja.photo.Photos;
import com.chaekmeokja.session.DrawerSession;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 서랍({@code GET /drawer}): 스캔에서 "나중에 고르기"로 남긴, 책을 아직 고르지 않은 사진 묶음. 세션은 session, 사진은 photo에서
 * 모은다. 표가 없다.
 */
@Service
public class DrawerService {

    /** 묶음마다 미리 보여 줄 사진 수(화면 모양). 정책 숫자가 아니다 */
    static final int PREVIEW_PHOTOS = 3;

    private final Sessions sessions;

    private final Photos photos;

    private final UserAccounts userAccounts;

    private final PolicyProperties policies;

    DrawerService(Sessions sessions, Photos photos, UserAccounts userAccounts, PolicyProperties policies) {
        this.sessions = sessions;
        this.photos = photos;
        this.userAccounts = userAccounts;
        this.policies = policies;
    }

    /**
     * 내 책 없는 세션 중 {@code done}이 아닌 것, 시작 최근 순으로 최대 {@code drawer-limit}개와 서랍 전체의 사진 수. 만료 세션을
     * 닫으므로(SES-04) 쓰기 트랜잭션이다.
     */
    @Transactional
    public Drawer drawer(String userPublicId) {
        long userId = userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
                .id();
        List<DrawerSession> drawer = sessions.drawer(userId, policies.drawerLimit());
        if (drawer.isEmpty()) {
            return new Drawer(List.of(), 0);
        }
        Map<Long, List<String>> previews = photos
                .forSessions(drawer.stream().map(DrawerSession::id).toList())
                .stream()
                .sorted(Comparator.comparingInt(PhotoRef::shotOrder))
                .collect(Collectors.groupingBy(
                        PhotoRef::sessionId, Collectors.mapping(PhotoRef::publicId, Collectors.toList())));
        List<DrawerItem> items = drawer.stream()
                .map(s -> new DrawerItem(
                        s.publicId(),
                        s.startedAt(),
                        s.photoCount(),
                        previews.getOrDefault(s.id(), List.of()).stream()
                                .limit(PREVIEW_PHOTOS)
                                .toList()))
                .toList();
        return new Drawer(items, sessions.drawerPhotoCount(userId));
    }
}
