package com.gossiplog.chat.ledger.dto;

/** payerSeat가 ownerSeat 담당 항목을 대신 낸 금액 합. 정보로만 보인다. */
public record CoverView(int payerSeat, int ownerSeat, long amount) {
}
