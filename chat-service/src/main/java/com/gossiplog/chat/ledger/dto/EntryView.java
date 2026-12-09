package com.gossiplog.chat.ledger.dto;

import java.time.LocalDate;

public record EntryView(long id, long itemId, String itemName, int payerSeat, Integer ownerSeat, boolean cover,
                        long amount, LocalDate spentOn, String memo) {
}
