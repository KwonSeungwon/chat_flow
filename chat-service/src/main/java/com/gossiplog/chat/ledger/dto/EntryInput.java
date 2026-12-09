package com.gossiplog.chat.ledger.dto;

import java.time.LocalDate;

/** payerSeat가 null이면 서버가 기본값을 정한다(고정비는 담당자, 그 밖에는 요청자). */
public record EntryInput(Long itemId, Long amount, LocalDate spentOn, String memo, Integer payerSeat) {
}
