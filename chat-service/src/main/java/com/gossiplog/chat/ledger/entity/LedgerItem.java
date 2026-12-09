package com.gossiplog.chat.ledger.entity;

import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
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

/** 장부 항목. ownerSeat는 담당 자리이고 "기타"(other)는 담당이 없다. */
@Entity
@Table(name = "ledger_item")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
public class LedgerItem {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "book_id", nullable = false)
    private Long bookId;

    @Column(length = 40, nullable = false)
    private String name;

    @Column(name = "owner_seat")
    private Integer ownerSeat;

    @Enumerated(EnumType.STRING)
    @Column(length = 10, nullable = false)
    private LedgerItemKind kind;

    @Column(name = "fixed_amount")
    private Long fixedAmount;

    @Column(name = "due_day")
    private Integer dueDay;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    @Column(nullable = false)
    private boolean archived;

    @Column(name = "is_other", nullable = false)
    private boolean other;
}
