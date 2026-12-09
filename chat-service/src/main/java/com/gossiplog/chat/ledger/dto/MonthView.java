package com.gossiplog.chat.ledger.dto;

import java.util.List;

public record MonthView(String month, int mySeat, String inviteCode, List<MemberView> members,
                        List<SeatTotal> totals, List<ItemView> items, List<CoverView> covers) {
}
