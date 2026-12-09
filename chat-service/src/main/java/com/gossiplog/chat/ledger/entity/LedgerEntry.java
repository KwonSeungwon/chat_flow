package com.gossiplog.chat.ledger.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import lombok.AllArgsConstructor;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;
import java.time.LocalDate;

/** 지출 기록. ownerSeat는 기록할 때의 항목 담당 자리를 복사한 값이다. */
@Entity
@Table(name = "ledger_entry")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
public class LedgerEntry {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "book_id", nullable = false)
    private Long bookId;

    @Column(name = "item_id", nullable = false)
    private Long itemId;

    @Column(name = "payer_seat", nullable = false)
    private int payerSeat;

    @Column(name = "owner_seat")
    private Integer ownerSeat;

    @Column(nullable = false)
    private long amount;

    @Column(name = "spent_on", nullable = false)
    private LocalDate spentOn;

    @Column(length = 200)
    private String memo;

    @Column(name = "created_by", length = 64, nullable = false)
    private String createdBy;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;
}
