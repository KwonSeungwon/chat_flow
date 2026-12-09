package com.gossiplog.chat.ledger.repository;

import com.gossiplog.chat.ledger.entity.LedgerMember;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface LedgerMemberRepository extends JpaRepository<LedgerMember, Long> {

    Optional<LedgerMember> findByUserId(String userId);

    List<LedgerMember> findByBookIdOrderBySeat(Long bookId);
}
