package com.chaekmeokja.user.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.LocalDate;

/**
 * 계정 삭제 사유(ACCOUNT_DELETION_REASONS, SET-05). 누가 지웠는지 알 수 없게 사용자 ID 없이, 날짜(UTC)만 남긴다.
 */
@Entity
@Table(name = "account_deletion_reasons")
public class AccountDeletionReason {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private String code;

    @Column(updatable = false)
    private String text;

    @Column(nullable = false, updatable = false)
    private LocalDate deletedOn;

    protected AccountDeletionReason() {}

    public static AccountDeletionReason of(String code, String text, LocalDate deletedOn) {
        AccountDeletionReason r = new AccountDeletionReason();
        r.code = code;
        r.text = text;
        r.deletedOn = deletedOn;
        return r;
    }
}
