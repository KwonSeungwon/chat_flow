package com.gossiplog.chat.ledger.dto;

import java.util.List;

/** prevTotal은 지난달 장부 전체 기록 합(보관 항목 포함). 사람별 비교 값은 두지 않는다. */
public record MonthView(String month, int mySeat, String inviteCode, List<MemberView> members,
                        List<SeatTotal> totals, List<ItemView> items, List<CoverView> covers, long prevTotal) {
}
