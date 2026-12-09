package com.gossiplog.chat.ledger.repository;

import com.gossiplog.chat.ledger.entity.LedgerBook;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface LedgerBookRepository extends JpaRepository<LedgerBook, Long> {

    Optional<LedgerBook> findByInviteCode(String inviteCode);

    boolean existsByInviteCode(String inviteCode);
}
