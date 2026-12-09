package com.gossiplog.chat.ledger.repository;

import com.gossiplog.chat.ledger.entity.LedgerItem;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface LedgerItemRepository extends JpaRepository<LedgerItem, Long> {

    List<LedgerItem> findByBookIdOrderBySortOrderAscIdAsc(Long bookId);
}
