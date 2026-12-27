package com.gossiplog.chat.ledger.dto;

/** prevMonthTotal은 지난달 이 항목 기록 합(없으면 0). 지난달 대비 증감 표시에 쓴다. */
public record ItemView(long id, String name, Integer ownerSeat, String kind, Long fixedAmount, Integer dueDay,
                       boolean other, boolean archived, boolean paid, long monthTotal, int count, Long lastMonthAmount,
                       long prevMonthTotal) {
}
