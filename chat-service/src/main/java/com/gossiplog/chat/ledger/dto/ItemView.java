package com.gossiplog.chat.ledger.dto;

public record ItemView(long id, String name, Integer ownerSeat, String kind, Long fixedAmount, Integer dueDay,
                       boolean other, boolean archived, boolean paid, long monthTotal, int count, Long lastMonthAmount) {
}
