package com.gossiplog.chat.ledger.repository;

import com.gossiplog.chat.ledger.entity.LedgerMember;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface LedgerMemberRepository extends JpaRepository<LedgerMember, Long> {

    Optional<LedgerMember> findByUserId(String userId);

    List<LedgerMember> findByBookIdOrderBySeat(Long bookId);

    /** 빈 자리일 때만 차지한다. 동시에 합류하면 한 명만 1을 받는다. */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("update LedgerMember m set m.userId = :userId, m.displayName = :name, m.joinedAt = :at "
            + "where m.id = :id and m.userId is null")
    int claimSeat(@Param("id") Long id, @Param("userId") String userId, @Param("name") String name,
                  @Param("at") Instant at);
}
