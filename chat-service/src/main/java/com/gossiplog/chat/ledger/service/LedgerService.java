package com.gossiplog.chat.ledger.service;

import com.gossiplog.chat.ledger.dto.CoverView;
import com.gossiplog.chat.ledger.dto.CreateBookRequest;
import com.gossiplog.chat.ledger.dto.EntryInput;
import com.gossiplog.chat.ledger.dto.EntryView;
import com.gossiplog.chat.ledger.dto.ItemInput;
import com.gossiplog.chat.ledger.dto.ItemPatch;
import com.gossiplog.chat.ledger.dto.ItemView;
import com.gossiplog.chat.ledger.dto.JoinRequest;
import com.gossiplog.chat.ledger.dto.MemberView;
import com.gossiplog.chat.ledger.dto.MonthView;
import com.gossiplog.chat.ledger.dto.SeatTotal;
import com.gossiplog.chat.ledger.entity.LedgerBook;
import com.gossiplog.chat.ledger.entity.LedgerEntry;
import com.gossiplog.chat.ledger.entity.LedgerItem;
import com.gossiplog.chat.ledger.entity.LedgerItemKind;
import com.gossiplog.chat.ledger.entity.LedgerMember;
import com.gossiplog.chat.ledger.exception.LedgerException;
import com.gossiplog.chat.ledger.repository.LedgerBookRepository;
import com.gossiplog.chat.ledger.repository.LedgerEntryRepository;
import com.gossiplog.chat.ledger.repository.LedgerItemRepository;
import com.gossiplog.chat.ledger.repository.LedgerMemberRepository;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.security.SecureRandom;
import java.time.Clock;
import java.time.YearMonth;
import java.time.ZoneId;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.TreeMap;
import java.util.function.Function;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

/**
 * 부부 공동 장부. 담당자와 낸 사람은 사용자 ID가 아니라 장부 안의 자리(1·2)로 저장한다.
 * 구성원이 아닌 요청은 장부가 있다는 사실도 드러내지 않도록 모두 404로 답한다.
 */
@Service
public class LedgerService {

    private static final String CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    private static final int CODE_LENGTH = 8;
    private static final String EMPTY_SEAT_NAME = "상대";
    private static final String OTHER_ITEM_NAME = "기타";
    private static final int OTHER_SORT = 9999;
    private static final long MAX_AMOUNT = 100_000_000L;
    private static final Pattern MONTH = Pattern.compile("^\\d{4}-(0[1-9]|1[0-2])$");

    private final LedgerBookRepository bookRepository;
    private final LedgerMemberRepository memberRepository;
    private final LedgerItemRepository itemRepository;
    private final LedgerEntryRepository entryRepository;
    private final Clock clock;
    private final SecureRandom random = new SecureRandom();

    @Autowired
    public LedgerService(LedgerBookRepository bookRepository, LedgerMemberRepository memberRepository,
                         LedgerItemRepository itemRepository, LedgerEntryRepository entryRepository) {
        this(bookRepository, memberRepository, itemRepository, entryRepository,
                Clock.system(ZoneId.of("Asia/Seoul")));
    }

    LedgerService(LedgerBookRepository bookRepository, LedgerMemberRepository memberRepository,
                  LedgerItemRepository itemRepository, LedgerEntryRepository entryRepository, Clock clock) {
        this.bookRepository = bookRepository;
        this.memberRepository = memberRepository;
        this.itemRepository = itemRepository;
        this.entryRepository = entryRepository;
        this.clock = clock;
    }

    // ───────── 장부 만들기·합류·나가기 ─────────

    @Transactional
    public MonthView create(String userId, String username, CreateBookRequest req) {
        if (memberRepository.findByUserId(userId).isPresent()) {
            throw alreadyInBook();
        }
        List<ItemInput> inputs = req == null || req.items() == null ? List.of() : req.items();
        inputs.forEach(this::validateItem);

        LedgerBook book = bookRepository.save(new LedgerBook(null, newInviteCode(), clock.instant()));
        try {
            memberRepository.saveAndFlush(new LedgerMember(null, book.getId(), 1, userId, displayName(username),
                    clock.instant()));
        } catch (DataIntegrityViolationException e) {
            throw alreadyInBook();
        }
        memberRepository.save(new LedgerMember(null, book.getId(), 2, null, EMPTY_SEAT_NAME, null));
        int order = 0;
        for (ItemInput in : inputs) {
            itemRepository.save(new LedgerItem(null, book.getId(), in.name().trim(), in.ownerSeat(),
                    LedgerItemKind.valueOf(in.kind()), in.fixedAmount(), in.dueDay(), order++, false, false));
        }
        itemRepository.save(new LedgerItem(null, book.getId(), OTHER_ITEM_NAME, null, LedgerItemKind.VARIABLE,
                null, null, OTHER_SORT, false, true));
        return month(userId, null);
    }

    @Transactional
    public MonthView join(String userId, String username, JoinRequest req) {
        if (memberRepository.findByUserId(userId).isPresent()) {
            throw alreadyInBook();
        }
        String code = req == null || req.inviteCode() == null ? "" : req.inviteCode().trim().toUpperCase();
        LedgerBook book = bookRepository.findByInviteCode(code)
                .orElseThrow(() -> new LedgerException(404, "INVITE_NOT_FOUND", "invite code not found"));
        LedgerMember seat = memberRepository.findByBookIdOrderBySeat(book.getId()).stream()
                .filter(m -> m.getUserId() == null)
                .findFirst()
                .orElseThrow(LedgerService::bookFull);
        int claimed;
        try {
            claimed = memberRepository.claimSeat(seat.getId(), userId, displayName(username), clock.instant());
        } catch (DataIntegrityViolationException e) {
            throw alreadyInBook();
        }
        if (claimed == 0) {
            throw bookFull();
        }
        return month(userId, null);
    }

    @Transactional
    public void leave(String userId) {
        LedgerMember me = member(userId);
        me.setUserId(null);
        me.setJoinedAt(null);
        me.setDisplayName(EMPTY_SEAT_NAME);
        memberRepository.save(me);
        // 나간 사람이 옛 코드로 다시 들어오지 못하게 코드를 바꾼다.
        LedgerBook book = bookRepository.findById(me.getBookId()).orElseThrow(LedgerException::notFound);
        book.setInviteCode(newInviteCode());
        bookRepository.save(book);
    }

    // ───────── 조회 ─────────

    @Transactional(readOnly = true)
    public MonthView month(String userId, String month) {
        LedgerMember me = member(userId);
        YearMonth ym = parseMonth(month);
        Long bookId = me.getBookId();
        LedgerBook book = bookRepository.findById(bookId).orElseThrow(LedgerException::notFound);

        List<LedgerItem> items = itemRepository.findByBookIdOrderBySortOrderAscIdAsc(bookId);
        List<LedgerEntry> current = entriesIn(bookId, ym);
        Map<Long, List<LedgerEntry>> byItem = current.stream().collect(Collectors.groupingBy(LedgerEntry::getItemId));
        Map<Long, Long> lastMonth = entriesIn(bookId, ym.minusMonths(1)).stream()
                .collect(Collectors.groupingBy(LedgerEntry::getItemId, Collectors.summingLong(LedgerEntry::getAmount)));

        List<ItemView> itemViews = items.stream()
                .filter(i -> !i.isArchived() || byItem.containsKey(i.getId()))
                .map(i -> {
                    List<LedgerEntry> es = byItem.getOrDefault(i.getId(), List.of());
                    long sum = es.stream().mapToLong(LedgerEntry::getAmount).sum();
                    boolean paid = i.getKind() == LedgerItemKind.FIXED && !es.isEmpty();
                    return new ItemView(i.getId(), i.getName(), i.getOwnerSeat(), i.getKind().name(),
                            i.getFixedAmount(), i.getDueDay(), i.isOther(), i.isArchived(), paid, sum, es.size(),
                            lastMonth.get(i.getId()), lastMonth.getOrDefault(i.getId(), 0L));
                })
                .toList();

        List<SeatTotal> totals = List.of(1, 2).stream()
                .map(seat -> new SeatTotal(seat, current.stream()
                        .filter(e -> e.getPayerSeat() == seat).mapToLong(LedgerEntry::getAmount).sum()))
                .toList();

        Map<List<Integer>, Long> coverSums = new TreeMap<>(Comparator.<List<Integer>>comparingInt(k -> k.get(0))
                .thenComparingInt(k -> k.get(1)));
        current.stream().filter(LedgerService::isCover).forEach(e ->
                coverSums.merge(List.of(e.getPayerSeat(), e.getOwnerSeat()), e.getAmount(), Long::sum));
        List<CoverView> covers = coverSums.entrySet().stream()
                .map(en -> new CoverView(en.getKey().get(0), en.getKey().get(1), en.getValue()))
                .toList();

        List<MemberView> members = memberRepository.findByBookIdOrderBySeat(bookId).stream()
                .map(m -> new MemberView(m.getSeat(), m.getDisplayName(), m.getUserId() != null))
                .toList();

        long prevTotal = lastMonth.values().stream().mapToLong(Long::longValue).sum();
        return new MonthView(ym.toString(), me.getSeat(), book.getInviteCode(), members, totals, itemViews, covers,
                prevTotal);
    }

    @Transactional(readOnly = true)
    public List<EntryView> entries(String userId, String month, Long itemId) {
        LedgerMember me = member(userId);
        Long bookId = me.getBookId();
        if (itemId != null) {
            ownItem(bookId, itemId);
        }
        Map<Long, LedgerItem> items = itemMap(bookId);
        return entriesIn(bookId, parseMonth(month)).stream()
                .filter(e -> itemId == null || e.getItemId().equals(itemId))
                .map(e -> toView(e, items.get(e.getItemId())))
                .toList();
    }

    /** 설정 화면용: 보관한 항목까지 모든 항목. 월 집계는 비워 둔다. */
    @Transactional(readOnly = true)
    public List<ItemView> items(String userId) {
        return itemRepository.findByBookIdOrderBySortOrderAscIdAsc(member(userId).getBookId()).stream()
                .map(i -> new ItemView(i.getId(), i.getName(), i.getOwnerSeat(), i.getKind().name(),
                        i.getFixedAmount(), i.getDueDay(), i.isOther(), i.isArchived(), false, 0, 0, null, 0))
                .toList();
    }

    // ───────── 항목 ─────────

    @Transactional
    public ItemView addItem(String userId, ItemInput in) {
        Long bookId = member(userId).getBookId();
        validateItem(in);
        int order = itemRepository.findByBookIdOrderBySortOrderAscIdAsc(bookId).stream()
                .filter(i -> !i.isOther())
                .mapToInt(LedgerItem::getSortOrder).max().orElse(-1) + 1;
        LedgerItem item = itemRepository.save(new LedgerItem(null, bookId, in.name().trim(), in.ownerSeat(),
                LedgerItemKind.valueOf(in.kind()), in.fixedAmount(), in.dueDay(), order, false, false));
        return new ItemView(item.getId(), item.getName(), item.getOwnerSeat(), item.getKind().name(),
                item.getFixedAmount(), item.getDueDay(), false, false, false, 0, 0, null, 0);
    }

    @Transactional
    public void patchItem(String userId, long itemId, ItemPatch p) {
        LedgerItem item = ownItem(member(userId).getBookId(), itemId);
        if (p == null) {
            return;
        }
        boolean ownerChange = p.ownerSeat() != null || Boolean.TRUE.equals(p.clearOwner());
        boolean shapeChange = p.kind() != null || p.fixedAmount() != null
                || Boolean.TRUE.equals(p.clearFixedAmount()) || p.dueDay() != null
                || Boolean.TRUE.equals(p.clearDueDay());
        if (item.isOther() && (Boolean.TRUE.equals(p.archived()) || ownerChange || shapeChange)) {
            throw LedgerException.validation("기타 항목은 이름만 바꿀 수 있다");
        }
        if (p.name() != null) {
            item.setName(validName(p.name()));
        }
        if (Boolean.TRUE.equals(p.clearOwner())) {
            item.setOwnerSeat(null);
        } else if (p.ownerSeat() != null) {
            item.setOwnerSeat(validSeat(p.ownerSeat(), "ownerSeat"));
        }
        if (p.kind() != null) {
            item.setKind(validKind(p.kind()));
        }
        if (Boolean.TRUE.equals(p.clearFixedAmount())) {
            item.setFixedAmount(null);
        } else if (p.fixedAmount() != null) {
            item.setFixedAmount(validAmount(p.fixedAmount()));
        }
        if (Boolean.TRUE.equals(p.clearDueDay())) {
            item.setDueDay(null);
        } else if (p.dueDay() != null) {
            item.setDueDay(validDueDay(p.dueDay()));
        }
        if (p.archived() != null) {
            item.setArchived(p.archived());
        }
        itemRepository.save(item);
    }

    // ───────── 기록 ─────────

    @Transactional
    public EntryView addEntry(String userId, EntryInput in) {
        LedgerMember me = member(userId);
        validateEntry(in);
        LedgerItem item = activeItem(me.getBookId(), in.itemId());
        int payer = in.payerSeat() != null ? in.payerSeat() : defaultPayer(item, me.getSeat());
        LedgerEntry entry = entryRepository.save(new LedgerEntry(null, me.getBookId(), item.getId(), payer,
                item.getOwnerSeat(), in.amount(), in.spentOn(), blankToNull(in.memo()), userId, clock.instant()));
        return toView(entry, item);
    }

    @Transactional
    public EntryView patchEntry(String userId, long entryId, EntryInput in) {
        LedgerMember me = member(userId);
        LedgerEntry entry = ownEntry(me.getBookId(), entryId);
        validateEntry(in);
        LedgerItem item = item(me.getBookId(), in.itemId(), entry.getItemId());
        if (!item.getId().equals(entry.getItemId())) {
            entry.setItemId(item.getId());
            entry.setOwnerSeat(item.getOwnerSeat());
        }
        if (in.payerSeat() != null) {
            entry.setPayerSeat(in.payerSeat());
        }
        entry.setAmount(in.amount());
        entry.setSpentOn(in.spentOn());
        entry.setMemo(blankToNull(in.memo()));
        return toView(entryRepository.save(entry), item);
    }

    @Transactional
    public void deleteEntry(String userId, long entryId) {
        entryRepository.delete(ownEntry(member(userId).getBookId(), entryId));
    }

    // ───────── 내부 ─────────

    private LedgerMember member(String userId) {
        if (userId == null) {
            throw LedgerException.notFound();
        }
        return memberRepository.findByUserId(userId).orElseThrow(LedgerException::notFound);
    }

    private LedgerItem ownItem(Long bookId, Long itemId) {
        return itemRepository.findById(itemId)
                .filter(i -> i.getBookId().equals(bookId))
                .orElseThrow(LedgerException::notFound);
    }

    /** 보관한 항목에는 새 기록을 넣지 않는다. */
    private LedgerItem activeItem(Long bookId, Long itemId) {
        LedgerItem item = ownItem(bookId, itemId);
        if (item.isArchived()) {
            throw LedgerException.validation("보관한 항목에는 기록할 수 없다");
        }
        return item;
    }

    /** 기록 수정: 원래 항목이면 보관됐어도 그대로 두고, 다른 항목으로 옮길 때만 보관 여부를 본다. */
    private LedgerItem item(Long bookId, Long itemId, Long currentItemId) {
        return itemId.equals(currentItemId) ? ownItem(bookId, itemId) : activeItem(bookId, itemId);
    }

    private LedgerEntry ownEntry(Long bookId, long entryId) {
        return entryRepository.findById(entryId)
                .filter(e -> e.getBookId().equals(bookId))
                .orElseThrow(LedgerException::notFound);
    }

    private Map<Long, LedgerItem> itemMap(Long bookId) {
        return itemRepository.findByBookIdOrderBySortOrderAscIdAsc(bookId).stream()
                .collect(Collectors.toMap(LedgerItem::getId, Function.identity()));
    }

    private List<LedgerEntry> entriesIn(Long bookId, YearMonth ym) {
        return entryRepository.findByBookIdAndSpentOnBetweenOrderBySpentOnDescIdDesc(
                bookId, ym.atDay(1), ym.atEndOfMonth());
    }

    private static boolean isCover(LedgerEntry e) {
        return e.getOwnerSeat() != null && e.getPayerSeat() != e.getOwnerSeat();
    }

    private static int defaultPayer(LedgerItem item, int mySeat) {
        if (item.getKind() == LedgerItemKind.FIXED && item.getOwnerSeat() != null) {
            return item.getOwnerSeat();
        }
        return mySeat;
    }

    private static EntryView toView(LedgerEntry e, LedgerItem item) {
        return new EntryView(e.getId(), e.getItemId(), item == null ? "" : item.getName(), e.getPayerSeat(),
                e.getOwnerSeat(), isCover(e), e.getAmount(), e.getSpentOn(), e.getMemo());
    }

    private YearMonth parseMonth(String month) {
        if (month == null || month.isBlank()) {
            return YearMonth.now(clock);
        }
        if (!MONTH.matcher(month).matches()) {
            throw LedgerException.validation("month must be YYYY-MM");
        }
        return YearMonth.parse(month);
    }

    private String newInviteCode() {
        while (true) {
            StringBuilder sb = new StringBuilder(CODE_LENGTH);
            for (int i = 0; i < CODE_LENGTH; i++) {
                sb.append(CODE_ALPHABET.charAt(random.nextInt(CODE_ALPHABET.length())));
            }
            String code = sb.toString();
            if (!bookRepository.existsByInviteCode(code)) {
                return code;
            }
        }
    }

    private static String displayName(String username) {
        if (username == null || username.isBlank()) {
            return "사용자";
        }
        String trimmed = username.trim();
        return trimmed.length() > 40 ? trimmed.substring(0, 40) : trimmed;
    }

    private void validateItem(ItemInput in) {
        if (in == null) {
            throw LedgerException.validation("item required");
        }
        validName(in.name());
        if (in.ownerSeat() != null) {
            validSeat(in.ownerSeat(), "ownerSeat");
        }
        validKind(in.kind());
        if (in.fixedAmount() != null) {
            validAmount(in.fixedAmount());
        }
        if (in.dueDay() != null) {
            validDueDay(in.dueDay());
        }
    }

    private static void validateEntry(EntryInput in) {
        if (in == null || in.itemId() == null) {
            throw LedgerException.validation("itemId required");
        }
        if (in.amount() == null) {
            throw LedgerException.validation("amount required");
        }
        validAmount(in.amount());
        if (in.spentOn() == null) {
            throw LedgerException.validation("spentOn required");
        }
        if (in.memo() != null && in.memo().length() > 200) {
            throw LedgerException.validation("memo must be at most 200 characters");
        }
        if (in.payerSeat() != null) {
            validSeat(in.payerSeat(), "payerSeat");
        }
    }

    private static String validName(String name) {
        String trimmed = name == null ? "" : name.trim();
        if (trimmed.isEmpty() || trimmed.length() > 40) {
            throw LedgerException.validation("name must be 1-40 characters");
        }
        return trimmed;
    }

    private static int validSeat(int seat, String field) {
        if (seat != 1 && seat != 2) {
            throw LedgerException.validation(field + " must be 1 or 2");
        }
        return seat;
    }

    private static LedgerItemKind validKind(String kind) {
        try {
            return LedgerItemKind.valueOf(Objects.requireNonNull(kind));
        } catch (RuntimeException e) {
            throw LedgerException.validation("kind must be FIXED or VARIABLE");
        }
    }

    private static long validAmount(long amount) {
        if (amount < 1 || amount > MAX_AMOUNT) {
            throw LedgerException.validation("amount must be 1-100000000");
        }
        return amount;
    }

    private static int validDueDay(int day) {
        if (day < 1 || day > 31) {
            throw LedgerException.validation("dueDay must be 1-31");
        }
        return day;
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    private static LedgerException alreadyInBook() {
        return LedgerException.conflict("ALREADY_IN_BOOK", "already in a ledger");
    }

    private static LedgerException bookFull() {
        return LedgerException.conflict("BOOK_FULL", "ledger is full");
    }
}
