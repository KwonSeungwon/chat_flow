package com.gossiplog.chat.ledger.dto;

/** 빈 필드는 그대로 둔다. clearFixedAmount=true면 고정 금액을, clearDueDay=true면 납부일을 지운다. */
public record ItemPatch(String name, Integer ownerSeat, Boolean clearOwner, String kind, Long fixedAmount,
                        Boolean clearFixedAmount, Integer dueDay, Boolean archived,
                        Boolean clearDueDay) {
}
