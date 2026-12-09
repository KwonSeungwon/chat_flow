package com.gossiplog.chat.ledger.dto;

public record ItemInput(String name, Integer ownerSeat, String kind, Long fixedAmount, Integer dueDay) {
}
