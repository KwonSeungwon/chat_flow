package com.gossiplog.chat.ledger.service;

import com.gossiplog.chat.ledger.dto.CoverView;
import com.gossiplog.chat.ledger.dto.CreateBookRequest;
import com.gossiplog.chat.ledger.dto.EntryInput;
import com.gossiplog.chat.ledger.dto.EntryView;
import com.gossiplog.chat.ledger.dto.ItemInput;
import com.gossiplog.chat.ledger.dto.ItemPatch;
import com.gossiplog.chat.ledger.dto.ItemView;
import com.gossiplog.chat.ledger.dto.JoinRequest;
import com.gossiplog.chat.ledger.dto.MonthView;
import com.gossiplog.chat.ledger.dto.SeatTotal;
import com.gossiplog.chat.ledger.exception.LedgerException;
import com.gossiplog.chat.ledger.repository.LedgerBookRepository;
import com.gossiplog.chat.ledger.repository.LedgerEntryRepository;
import com.gossiplog.chat.ledger.repository.LedgerItemRepository;
import com.gossiplog.chat.ledger.repository.LedgerMemberRepository;
import com.gossiplog.chat.repository.RepositoryTestConfig;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.ContextConfiguration;

import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DataJpaTest
@ContextConfiguration(classes = RepositoryTestConfig.class)
@ActiveProfiles("test")
class LedgerServiceTest {

    private static final String A = "user-a";
    private static final String B = "user-b";
    private static final String C = "user-c";
    private static final LocalDate TODAY = LocalDate.of(2026, 12, 9);

    @Autowired
    private LedgerBookRepository bookRepository;
    @Autowired
    private LedgerMemberRepository memberRepository;
    @Autowired
    private LedgerItemRepository itemRepository;
    @Autowired
    private LedgerEntryRepository entryRepository;

    private LedgerService service;

    @BeforeEach
    void setUp() {
        ZoneId zone = ZoneId.of("Asia/Seoul");
        Clock clock = Clock.fixed(ZonedDateTime.of(2026, 12, 9, 12, 0, 0, 0, zone).toInstant(), zone);
        service = new LedgerService(bookRepository, memberRepository, itemRepository, entryRepository, clock);
    }

    private MonthView createDefault() {
        return service.create(A, "지수", new CreateBookRequest(List.of(
                new ItemInput("월세", 1, "FIXED", 850_000L, 25),
                new ItemInput("공과금", 1, "FIXED", null, null),
                new ItemInput("장보기", 2, "VARIABLE", null, null))));
    }

    private ItemView item(MonthView view, String name) {
        return view.items().stream().filter(i -> i.name().equals(name)).findFirst().orElseThrow();
    }

    private long total(MonthView view, int seat) {
        return view.totals().stream().filter(t -> t.seat() == seat).mapToLong(SeatTotal::amount).sum();
    }

    private int code(Runnable r) {
        try {
            r.run();
        } catch (LedgerException e) {
            return e.getStatus();
        }
        throw new AssertionError("expected LedgerException");
    }

    @Test
    void createMakesTwoSeatsAndOtherItem() {
        MonthView view = createDefault();

        assertThat(view.mySeat()).isEqualTo(1);
        assertThat(view.month()).isEqualTo("2026-12");
        assertThat(view.inviteCode()).hasSize(8).matches("[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}");
        assertThat(view.members()).extracting("seat", "name", "joined")
                .containsExactly(org.assertj.core.groups.Tuple.tuple(1, "지수", true),
                        org.assertj.core.groups.Tuple.tuple(2, "상대", false));
        assertThat(view.items()).extracting(ItemView::name).containsExactly("월세", "공과금", "장보기", "기타");
        assertThat(item(view, "기타").other()).isTrue();
        assertThat(item(view, "기타").ownerSeat()).isNull();
    }

    @Test
    void joinFillsEmptySeat() {
        String code = createDefault().inviteCode();

        MonthView view = service.join(B, "민호", new JoinRequest(code.toLowerCase()));

        assertThat(view.mySeat()).isEqualTo(2);
        assertThat(view.members().get(1).name()).isEqualTo("민호");
        assertThat(view.members().get(1).joined()).isTrue();
    }

    @Test
    void thirdUserGetsBookFull() {
        String code = createDefault().inviteCode();
        service.join(B, "민호", new JoinRequest(code));

        assertThatThrownBy(() -> service.join(C, "철수", new JoinRequest(code)))
                .isInstanceOf(LedgerException.class).hasFieldOrPropertyWithValue("code", "BOOK_FULL");
    }

    @Test
    void unknownInviteCodeIs404() {
        assertThatThrownBy(() -> service.join(B, "민호", new JoinRequest("ZZZZ9999")))
                .hasFieldOrPropertyWithValue("code", "INVITE_NOT_FOUND");
    }

    @Test
    void memberCannotCreateOrJoinAgain() {
        String code = createDefault().inviteCode();

        assertThatThrownBy(this::createDefault).hasFieldOrPropertyWithValue("code", "ALREADY_IN_BOOK");
        assertThatThrownBy(() -> service.join(A, "지수", new JoinRequest(code)))
                .hasFieldOrPropertyWithValue("code", "ALREADY_IN_BOOK");
    }

    @Test
    void nonMemberGets404() {
        MonthView view = createDefault();
        long itemId = item(view, "장보기").id();

        assertThat(code(() -> service.month(C, null))).isEqualTo(404);
        assertThat(code(() -> service.addEntry(C, new EntryInput(itemId, 1000L, TODAY, null, null)))).isEqualTo(404);
        assertThat(code(() -> service.entries(C, null, null))).isEqualTo(404);
    }

    @Test
    void fixedPayDefaultsToOwner() {
        MonthView view = createDefault();
        service.join(B, "민호", new JoinRequest(view.inviteCode()));

        EntryView e = service.addEntry(B, new EntryInput(item(view, "월세").id(), 850_000L, TODAY, null, null));

        assertThat(e.payerSeat()).isEqualTo(1);
        assertThat(e.cover()).isFalse();
    }

    @Test
    void variableDefaultsToRequester() {
        MonthView view = createDefault();
        service.join(B, "민호", new JoinRequest(view.inviteCode()));

        EntryView mine = service.addEntry(B, new EntryInput(item(view, "장보기").id(), 50_000L, TODAY, "이마트", null));
        EntryView cover = service.addEntry(A, new EntryInput(item(view, "장보기").id(), 45_000L, TODAY, null, null));

        assertThat(mine.payerSeat()).isEqualTo(2);
        assertThat(mine.cover()).isFalse();
        assertThat(cover.payerSeat()).isEqualTo(1);
        assertThat(cover.cover()).isTrue();
    }

    @Test
    void coverUsesOwnerSnapshotAfterReassign() {
        MonthView view = createDefault();
        long groceries = item(view, "장보기").id();
        service.addEntry(A, new EntryInput(groceries, 45_000L, TODAY, null, null));

        service.patchItem(A, groceries, new ItemPatch(null, 1, null, null, null, null, null, null, null));

        MonthView after = service.month(A, null);
        assertThat(after.covers()).containsExactly(new CoverView(1, 2, 45_000L));
        assertThat(service.entries(A, null, groceries).get(0).cover()).isTrue();
    }

    @Test
    void otherItemIsNeverCover() {
        MonthView view = createDefault();

        EntryView e = service.addEntry(A, new EntryInput(item(view, "기타").id(), 9_000L, TODAY, null, 2));

        assertThat(e.cover()).isFalse();
        assertThat(service.month(A, null).covers()).isEmpty();
    }

    @Test
    void paidAndLastMonthAmount() {
        MonthView view = createDefault();
        long utilities = item(view, "공과금").id();
        service.addEntry(A, new EntryInput(utilities, 184_000L, LocalDate.of(2026, 11, 30), null, null));

        MonthView dec = service.month(A, null);
        assertThat(item(dec, "공과금").paid()).isFalse();
        assertThat(item(dec, "공과금").lastMonthAmount()).isEqualTo(184_000L);
        assertThat(item(dec, "월세").lastMonthAmount()).isNull();

        service.addEntry(A, new EntryInput(utilities, 190_000L, TODAY, null, null));
        assertThat(item(service.month(A, null), "공과금").paid()).isTrue();
        assertThat(item(service.month(A, "2026-11"), "공과금").paid()).isTrue();
    }

    @Test
    void prevMonthTotalsForComparison() {
        MonthView view = createDefault();
        long rent = item(view, "월세").id();
        long groceries = item(view, "장보기").id();
        long other = item(view, "기타").id();
        service.addEntry(A, new EntryInput(rent, 850_000L, LocalDate.of(2026, 11, 25), null, null));
        service.addEntry(A, new EntryInput(groceries, 30_000L, LocalDate.of(2026, 11, 2), null, null));
        service.addEntry(A, new EntryInput(groceries, 20_000L, LocalDate.of(2026, 11, 30), null, null));
        service.addEntry(A, new EntryInput(other, 5_000L, LocalDate.of(2026, 10, 31), null, null));
        service.addEntry(A, new EntryInput(groceries, 70_000L, TODAY, null, null));

        MonthView dec = service.month(A, null);
        assertThat(dec.prevTotal()).isEqualTo(900_000L);
        assertThat(item(dec, "장보기").prevMonthTotal()).isEqualTo(50_000L);
        assertThat(item(dec, "월세").prevMonthTotal()).isEqualTo(850_000L);
        assertThat(item(dec, "공과금").prevMonthTotal()).isZero();
        assertThat(item(dec, "기타").prevMonthTotal()).isZero();

        MonthView nov = service.month(A, "2026-11");
        assertThat(nov.prevTotal()).isEqualTo(5_000L);
        assertThat(item(nov, "기타").prevMonthTotal()).isEqualTo(5_000L);
    }

    @Test
    void prevTotalIncludesArchivedItemsWithoutRows() {
        MonthView view = createDefault();
        long groceries = item(view, "장보기").id();
        service.addEntry(A, new EntryInput(groceries, 40_000L, LocalDate.of(2026, 11, 3), null, null));
        service.patchItem(A, groceries, new ItemPatch(null, null, null, null, null, null, null, true, null));

        MonthView dec = service.month(A, null);
        assertThat(dec.items()).extracting(ItemView::name).doesNotContain("장보기");
        assertThat(dec.prevTotal()).isEqualTo(40_000L);
    }

    @Test
    void totalsAndCoversByPayer() {
        MonthView view = createDefault();
        service.join(B, "민호", new JoinRequest(view.inviteCode()));
        long rent = item(view, "월세").id();
        long groceries = item(view, "장보기").id();
        service.addEntry(A, new EntryInput(rent, 850_000L, TODAY, null, null));
        service.addEntry(B, new EntryInput(groceries, 68_000L, TODAY, null, null));
        service.addEntry(B, new EntryInput(groceries, 24_000L, TODAY.minusDays(1), null, null));
        service.addEntry(B, new EntryInput(rent, 10_000L, TODAY, null, 2));

        MonthView dec = service.month(B, null);
        assertThat(total(dec, 1)).isEqualTo(850_000L);
        assertThat(total(dec, 2)).isEqualTo(102_000L);
        assertThat(dec.covers()).containsExactly(new CoverView(2, 1, 10_000L));
        assertThat(item(dec, "장보기").monthTotal()).isEqualTo(92_000L);
        assertThat(item(dec, "장보기").count()).isEqualTo(2);
    }

    @Test
    void monthViewWithEmptySeat() {
        MonthView view = createDefault();
        service.addEntry(A, new EntryInput(item(view, "장보기").id(), 30_000L, TODAY, null, null));

        MonthView dec = service.month(A, "2026-12");
        assertThat(dec.members().get(1).joined()).isFalse();
        assertThat(total(dec, 1)).isEqualTo(30_000L);
        assertThat(total(dec, 2)).isZero();
    }

    @Test
    void foreignEntryIs404() {
        MonthView mine = createDefault();
        EntryView e = service.addEntry(A, new EntryInput(item(mine, "장보기").id(), 30_000L, TODAY, null, null));
        MonthView other = service.create(C, "철수", new CreateBookRequest(List.of()));
        long otherItem = item(other, "기타").id();

        assertThat(code(() -> service.deleteEntry(C, e.id()))).isEqualTo(404);
        assertThat(code(() -> service.patchEntry(C, e.id(),
                new EntryInput(otherItem, 1L, TODAY, null, null)))).isEqualTo(404);
        assertThat(code(() -> service.addEntry(A, new EntryInput(otherItem, 1L, TODAY, null, null)))).isEqualTo(404);
        assertThat(code(() -> service.patchItem(C, item(mine, "장보기").id(),
                new ItemPatch("x", null, null, null, null, null, null, null, null)))).isEqualTo(404);
        assertThat(entryRepository.findById(e.id())).get().extracting("amount").isEqualTo(30_000L);
    }

    @Test
    void archivedItemStillCountsInPastMonth() {
        MonthView view = createDefault();
        long groceries = item(view, "장보기").id();
        service.addEntry(A, new EntryInput(groceries, 40_000L, LocalDate.of(2026, 11, 3), null, null));

        service.patchItem(A, groceries, new ItemPatch(null, null, null, null, null, null, null, true, null));

        assertThat(service.month(A, null).items()).extracting(ItemView::name).doesNotContain("장보기");
        MonthView nov = service.month(A, "2026-11");
        assertThat(item(nov, "장보기").archived()).isTrue();
        assertThat(total(nov, 1)).isEqualTo(40_000L);
        assertThat(service.entries(A, "2026-11", null)).hasSize(1);
    }

    @Test
    void dueDayCanBeSetAndCleared() {
        MonthView view = createDefault();
        long utilities = item(view, "공과금").id();

        service.patchItem(A, utilities, new ItemPatch(null, null, null, null, null, null, 15, null, null));
        assertThat(item(service.month(A, null), "공과금").dueDay()).isEqualTo(15);

        service.patchItem(A, utilities, new ItemPatch(null, null, null, null, null, null, null, null, true));
        assertThat(item(service.month(A, null), "공과금").dueDay()).isNull();

        // 둘 다 보내면 지우기가 이긴다.
        service.patchItem(A, utilities, new ItemPatch(null, null, null, null, null, null, 20, null, true));
        assertThat(item(service.month(A, null), "공과금").dueDay()).isNull();
    }

    @Test
    void leaveKeepsDataAndReopensSeat() {
        MonthView view = createDefault();
        service.join(B, "민호", new JoinRequest(view.inviteCode()));
        service.addEntry(B, new EntryInput(item(view, "장보기").id(), 30_000L, TODAY, null, null));

        service.leave(B);

        assertThat(code(() -> service.month(B, null))).isEqualTo(404);
        MonthView after = service.month(A, null);
        assertThat(after.members().get(1).joined()).isFalse();
        assertThat(total(after, 2)).isEqualTo(30_000L);
        assertThatThrownBy(() -> service.join(C, "철수", new JoinRequest(view.inviteCode())))
                .hasFieldOrPropertyWithValue("code", "INVITE_NOT_FOUND");
        assertThat(after.inviteCode()).isNotEqualTo(view.inviteCode());
        assertThat(service.join(C, "철수", new JoinRequest(after.inviteCode())).mySeat()).isEqualTo(2);
        assertThat(service.create(B, "민호", new CreateBookRequest(List.of())).mySeat()).isEqualTo(1);
    }

    @Test
    void archivedItemRejectsNewEntries() {
        MonthView view = createDefault();
        long groceries = item(view, "장보기").id();
        EntryView e = service.addEntry(A, new EntryInput(item(view, "공과금").id(), 1000L, TODAY, null, null));
        service.patchItem(A, groceries, new ItemPatch(null, null, null, null, null, null, null, true, null));

        assertThat(code(() -> service.addEntry(A, new EntryInput(groceries, 1000L, TODAY, null, null))))
                .isEqualTo(400);
        assertThat(code(() -> service.patchEntry(A, e.id(), new EntryInput(groceries, 1000L, TODAY, null, null))))
                .isEqualTo(400);
        assertThat(service.month(A, null).items()).extracting(ItemView::name).doesNotContain("장보기");
    }

    @Test
    void otherItemKindAndAmountAreFixed() {
        MonthView view = createDefault();
        long other = item(view, "기타").id();

        assertThat(code(() -> service.patchItem(A, other,
                new ItemPatch(null, null, null, "FIXED", null, null, null, null, null)))).isEqualTo(400);
        assertThat(code(() -> service.patchItem(A, other,
                new ItemPatch(null, null, null, null, 5000L, null, null, null, null)))).isEqualTo(400);
        assertThat(code(() -> service.patchItem(A, other,
                new ItemPatch(null, null, null, null, null, null, 5, null, null)))).isEqualTo(400);
        assertThat(code(() -> service.patchItem(A, other,
                new ItemPatch(null, null, null, null, null, null, null, null, true)))).isEqualTo(400);
    }

    @Test
    void amountZeroRejected() {
        MonthView view = createDefault();
        long groceries = item(view, "장보기").id();

        assertThat(code(() -> service.addEntry(A, new EntryInput(groceries, 0L, TODAY, null, null)))).isEqualTo(400);
        assertThat(code(() -> service.addEntry(A,
                new EntryInput(groceries, 100_000_001L, TODAY, null, null)))).isEqualTo(400);
        assertThat(code(() -> service.addEntry(A, new EntryInput(groceries, 1000L, null, null, null)))).isEqualTo(400);
        assertThat(code(() -> service.month(A, "2026-13"))).isEqualTo(400);
    }

    @Test
    void otherItemCannotBeArchived() {
        MonthView view = createDefault();
        long other = item(view, "기타").id();

        assertThat(code(() -> service.patchItem(A, other,
                new ItemPatch(null, null, null, null, null, null, null, true, null)))).isEqualTo(400);
        assertThat(code(() -> service.patchItem(A, other,
                new ItemPatch(null, 1, null, null, null, null, null, null, null)))).isEqualTo(400);
    }

    @Test
    void patchEntryRecopiesOwnerWhenItemChanges() {
        MonthView view = createDefault();
        EntryView e = service.addEntry(A, new EntryInput(item(view, "장보기").id(), 30_000L, TODAY, null, null));
        assertThat(e.cover()).isTrue();

        EntryView moved = service.patchEntry(A, e.id(),
                new EntryInput(item(view, "공과금").id(), 31_000L, TODAY, "수정", 1));

        assertThat(moved.ownerSeat()).isEqualTo(1);
        assertThat(moved.cover()).isFalse();
        assertThat(moved.amount()).isEqualTo(31_000L);
    }

    @Test
    void itemsIncludesArchivedForSettings() {
        MonthView view = createDefault();
        long groceries = item(view, "장보기").id();
        service.patchItem(A, groceries, new ItemPatch(null, null, null, null, null, null, null, true, null));

        List<ItemView> all = service.items(A);

        assertThat(all).extracting(ItemView::name).containsExactly("월세", "공과금", "장보기", "기타");
        assertThat(all.get(2).archived()).isTrue();
        assertThat(code(() -> service.items(C))).isEqualTo(404);
    }
}
