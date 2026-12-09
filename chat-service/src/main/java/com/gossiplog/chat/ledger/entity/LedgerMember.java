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

/** 장부의 자리(1·2). 아직 합류하지 않았거나 나간 자리는 userId가 null이다. */
@Entity
@Table(name = "ledger_member")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
public class LedgerMember {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "book_id", nullable = false)
    private Long bookId;

    @Column(nullable = false)
    private int seat;

    @Column(name = "user_id", length = 64, unique = true)
    private String userId;

    @Column(name = "display_name", length = 40, nullable = false)
    private String displayName;

    @Column(name = "joined_at")
    private Instant joinedAt;
}
