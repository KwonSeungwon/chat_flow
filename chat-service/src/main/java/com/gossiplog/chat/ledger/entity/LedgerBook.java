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

/** 두 사람이 같이 쓰는 장부. 초대 코드로 상대가 합류한다. */
@Entity
@Table(name = "ledger_book")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
public class LedgerBook {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "invite_code", length = 8, nullable = false, unique = true)
    private String inviteCode;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;
}
