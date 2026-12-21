package com.chaekmeokja.sample.application;

import com.chaekmeokja.book.BookRef;
import com.chaekmeokja.book.Books;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.photo.PhotoRef;
import com.chaekmeokja.photo.Photos;
import com.chaekmeokja.photo.StagedPhoto;
import com.chaekmeokja.review.Reviews;
import com.chaekmeokja.sample.domain.SampleBook;
import com.chaekmeokja.sample.domain.SampleBookLock;
import com.chaekmeokja.sample.domain.SampleBookRepository;
import com.chaekmeokja.session.SessionRef;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;
import java.time.Clock;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 온보딩 예시 책을 만든다({@code POST /onboarding/sample-book}). 책 하나(읽는 중), 끝난 스캔 세션 하나({@code reviewing}), 분석이 끝난
 * 사진 한 장, 문장 다섯 줄. 앱은 이 세션으로 되짚어 보기 조회 → 임시 저장 → 완료 → 요약을 그대로 쓴다. 작업 큐는 쓰지 않는다.
 * <p>
 * 멱등: 같은 사용자가 다시 부르면 처음 만든 것을 돌려준다. 사용자가 그 책을 지웠으면 기억한 행을 지우고 새로 만든다.
 * <p>
 * 순서: ① 기억한 것이 살아 있으면 바로 돌려준다 → ② 사진 파일을 저장소에 올린다(외부 호출, 트랜잭션 밖) → ③ 한 트랜잭션에서 사용자 잠금을
 * 잡고 다시 본 뒤 만든다. 동시에 두 요청이 오면 뒤 요청은 잠금 뒤에서 앞 요청이 만든 것을 보고 돌려준다. ③에서 올린 파일을 쓰지 않았거나
 * ③이 실패하면 그 파일은 지울 목록({@code storage_deletions})에 넣어 예약 작업이 지운다.
 */
@Service
public class SampleBookService {

    private static final Logger log = LoggerFactory.getLogger(SampleBookService.class);

    static final String TITLE = "하늘과 바람과 별과 시";

    static final String AUTHOR = "윤동주";

    /** 예시 사진 행의 {@code idempotency_key}·{@code request_hash}. 사용자마다 예시 사진은 하나다 */
    static final String PHOTO_KEY = "sample-seosi";

    private final SampleBookRepository samples;

    private final SampleBookLock lock;

    private final SamplePage page;

    private final UserAccounts userAccounts;

    private final Books books;

    private final Sessions sessions;

    private final Photos photos;

    private final Reviews reviews;

    private final TransactionTemplate tx;

    private final Clock clock;

    SampleBookService(
            SampleBookRepository samples,
            SampleBookLock lock,
            SamplePage page,
            UserAccounts userAccounts,
            Books books,
            Sessions sessions,
            Photos photos,
            Reviews reviews,
            PlatformTransactionManager transactions,
            Clock clock) {
        this.samples = samples;
        this.lock = lock;
        this.page = page;
        this.userAccounts = userAccounts;
        this.books = books;
        this.sessions = sessions;
        this.photos = photos;
        this.reviews = reviews;
        this.tx = new TransactionTemplate(transactions);
        this.clock = clock;
    }

    /** @throws BusinessException 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED */
    public SampleBookView create(String userPublicId) {
        long userId = userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
                .id();
        Optional<SampleBookView> existing = tx.execute(status -> alive(userId));
        if (existing.isPresent()) {
            return existing.get();
        }
        StagedPhoto staged = photos.stage(page.jpeg(), SamplePage.CONTENT_TYPE);
        Created created;
        try {
            created = tx.execute(status -> createLocked(userId, staged));
        } catch (RuntimeException e) {
            try {
                photos.discard(staged);
            } catch (RuntimeException discardFailure) {
                // 원래 예외를 가리지 않는다
                e.addSuppressed(discardFailure);
            }
            throw e;
        }
        if (!created.usedStaged()) {
            discardQuietly(staged);
        }
        return created.view();
    }

    private record Created(SampleBookView view, boolean usedStaged) {}

    private Created createLocked(long userId, StagedPhoto staged) {
        lock.lock(userId);
        Optional<SampleBookView> existing = alive(userId);
        if (existing.isPresent()) {
            return new Created(existing.get(), false);
        }
        BookRef book = books.findOrAdd(userId, TITLE, AUTHOR);
        SessionRef session = sessions.addEndedScan(userId, book.id(), 1);
        PhotoRef photo = photos.addStaged(userId, session.id(), 1, staged, PHOTO_KEY);
        reviews.addSentences(photo.id(), page.sentences());
        samples.saveAndFlush(SampleBook.of(userId, book.id(), session.id(), photo.id(), clock.instant()));
        return new Created(new SampleBookView(book.publicId(), session.publicId(), photo.publicId()), true);
    }

    /** 기억한 예시 책이 살아 있으면 그 공개 ID들. 책이 지워졌으면 기억한 행을 지우고 빈 값. 트랜잭션 안에서 부른다 */
    private Optional<SampleBookView> alive(long userId) {
        Optional<SampleBook> saved = samples.findById(userId);
        if (saved.isEmpty()) {
            return Optional.empty();
        }
        SampleBook sample = saved.get();
        Optional<String> bookId = books.publicId(sample.bookId());
        Optional<String> photoId = photos.publicIdOf(sample.imageId());
        if (bookId.isEmpty() || photoId.isEmpty()) {
            samples.deleteOfUser(userId);
            return Optional.empty();
        }
        return Optional.of(new SampleBookView(bookId.get(), sessions.publicIdOf(sample.sessionId()), photoId.get()));
    }

    /** 쓰지 않은 파일을 지울 목록에 넣는다. 실패해도 응답은 그대로 준다(파일 하나가 저장소에 남을 뿐이다) */
    private void discardQuietly(StagedPhoto staged) {
        try {
            photos.discard(staged);
        } catch (RuntimeException e) {
            log.warn("예시 책 사진 정리 실패: {}", e.getClass().getSimpleName());
        }
    }
}
