package com.gossiplog.chat.ledger.repository;

import com.gossiplog.chat.ledger.entity.LedgerBook;
import com.gossiplog.chat.ledger.entity.LedgerEntry;
import com.gossiplog.chat.ledger.entity.LedgerItem;
import com.gossiplog.chat.ledger.entity.LedgerItemKind;
import com.gossiplog.chat.ledger.entity.LedgerMember;
import com.gossiplog.chat.repository.RepositoryTestConfig;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.ContextConfiguration;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

@DataJpaTest
@ContextConfiguration(classes = RepositoryTestConfig.class)
@ActiveProfiles("test")
class LedgerRepositoryTest {

    @Autowired
    private LedgerBookRepository bookRepository;
    @Autowired
    private LedgerMemberRepository memberRepository;
    @Autowired
    private LedgerItemRepository itemRepository;
    @Autowired
    private LedgerEntryRepository entryRepository;

    @Test
    void savesBookWithSeatsItemsAndEntries() {
        LedgerBook book = bookRepository.save(new LedgerBook(null, "ABCD2345", Instant.now()));
        memberRepository.save(new LedgerMember(null, book.getId(), 1, "user-a", "지수", Instant.now()));
        memberRepository.save(new LedgerMember(null, book.getId(), 2, null, "상대", null));
        LedgerItem rent = itemRepository.save(new LedgerItem(null, book.getId(), "월세", 1,
                LedgerItemKind.FIXED, 850_000L, 25, 0, false, false));
        entryRepository.save(new LedgerEntry(null, book.getId(), rent.getId(), 1, 1, 850_000L,
                LocalDate.of(2026, 12, 25), null, "user-a", Instant.now()));
        entryRepository.save(new LedgerEntry(null, book.getId(), rent.getId(), 1, 1, 850_000L,
                LocalDate.of(2026, 11, 25), null, "user-a", Instant.now()));

        assertThat(memberRepository.findByUserId("user-a")).get()
                .extracting(LedgerMember::getBookId).isEqualTo(book.getId());
        assertThat(memberRepository.findByBookIdOrderBySeat(book.getId()))
                .extracting(LedgerMember::getSeat).containsExactly(1, 2);
        assertThat(bookRepository.findByInviteCode("ABCD2345")).isPresent();
        assertThat(itemRepository.findByBookIdOrderBySortOrderAscIdAsc(book.getId())).hasSize(1);

        List<LedgerEntry> december = entryRepository.findByBookIdAndSpentOnBetweenOrderBySpentOnDescIdDesc(
                book.getId(), LocalDate.of(2026, 12, 1), LocalDate.of(2026, 12, 31));
        assertThat(december).hasSize(1);
    }

    @Test
    void twoEmptySeatsInDifferentBooksCoexist() {
        LedgerBook a = bookRepository.save(new LedgerBook(null, "AAAA2222", Instant.now()));
        LedgerBook b = bookRepository.save(new LedgerBook(null, "BBBB3333", Instant.now()));
        memberRepository.save(new LedgerMember(null, a.getId(), 2, null, "상대", null));
        memberRepository.save(new LedgerMember(null, b.getId(), 2, null, "상대", null));
        memberRepository.flush();

        assertThat(memberRepository.count()).isEqualTo(2);
    }
}
