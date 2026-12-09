package com.gossiplog.chat.ledger.repository;

import com.gossiplog.chat.ledger.entity.LedgerEntry;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.LocalDate;
import java.util.List;

public interface LedgerEntryRepository extends JpaRepository<LedgerEntry, Long> {

    List<LedgerEntry> findByBookIdAndSpentOnBetweenOrderBySpentOnDescIdDesc(Long bookId, LocalDate from, LocalDate to);
}
