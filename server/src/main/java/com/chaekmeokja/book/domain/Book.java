package com.chaekmeokja.book.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Convert;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * 서재의 책(BOOKS). 사용자는 ID 값({@code userId})으로만 가리킨다.
 * 제목·저자는 앞뒤 공백을 지운 값이고, 바꿀 때마다 비교용 키({@link BookKey})도 함께 바뀐다.
 */
@Entity
@Table(name = "books")
public class Book {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private String publicId;

    @Column(nullable = false, updatable = false)
    private Long userId;

    @Column(nullable = false)
    private String title;

    private String author;

    @Column(nullable = false)
    private String titleKey;

    @Column(nullable = false)
    private String authorKey;

    @Convert(converter = BookStatusConverter.class)
    @Column(nullable = false)
    private BookStatus status;

    private Instant lastReadAt;

    /** 책 찾기에서 고른 책의 표지 주소(https). 직접 입력한 책은 {@code null} */
    private String coverUrl;

    private String isbn;

    private String publisher;

    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    @Column(nullable = false)
    private Instant updatedAt;

    protected Book() {}

    /**
     * 제목·저자를 바꾼다(LIB-06). 값은 부르는 쪽이 앞뒤 공백을 지우고 검사한 것이다. 비교용 키도 함께 바뀐다.
     *
     * @param author 저자 없음이면 {@code null}
     */
    public void rename(String title, String author, Instant now) {
        this.title = title;
        this.author = author;
        this.titleKey = BookKey.of(title);
        this.authorKey = BookKey.of(author);
        this.updatedAt = now;
    }

    /** 책 찾기에서 고른 책의 표지 주소·ISBN·출판사로 바꾼다. 값은 부르는 쪽이 검사한 것이고 {@code null}은 지운다 */
    public void changeCatalog(String coverUrl, String isbn, String publisher, Instant now) {
        this.coverUrl = coverUrl;
        this.isbn = isbn;
        this.publisher = publisher;
        this.updatedAt = now;
    }

    /** 다 읽음(LIB-05). 이미 다 읽은 책이어도 된다 */
    public void finish(Instant now) {
        changeStatus(BookStatus.FINISHED, now);
    }

    /** 다시 읽는 중(LIB-06). 이미 읽는 중이어도 된다 */
    public void resume(Instant now) {
        changeStatus(BookStatus.READING, now);
    }

    /** 독서를 시작했다(SES-01). 다 읽은 책이면 읽는 중으로 돌리고, 마지막으로 읽은 시각을 시작 시각으로 */
    public void startReading(Instant startedAt) {
        this.status = BookStatus.READING;
        this.lastReadAt = startedAt;
        this.updatedAt = startedAt;
    }

    private void changeStatus(BookStatus status, Instant now) {
        if (this.status != status) {
            this.status = status;
            this.updatedAt = now;
        }
    }

    public Long id() {
        return id;
    }

    public String publicId() {
        return publicId;
    }

    public Long userId() {
        return userId;
    }

    public String title() {
        return title;
    }

    /** 없으면 {@code null} */
    public String author() {
        return author;
    }

    public BookStatus status() {
        return status;
    }

    /** 아직 읽기 시작하지 않았으면 {@code null} */
    public Instant lastReadAt() {
        return lastReadAt;
    }

    /** 없으면 {@code null} */
    public String coverUrl() {
        return coverUrl;
    }

    /** 없으면 {@code null} */
    public String isbn() {
        return isbn;
    }

    /** 없으면 {@code null} */
    public String publisher() {
        return publisher;
    }

    public Instant createdAt() {
        return createdAt;
    }

    /** 목록 순서의 기준 시각: 마지막으로 읽은 시각, 없으면 추가한 시각 */
    public Instant sortedAt() {
        return lastReadAt != null ? lastReadAt : createdAt;
    }
}
