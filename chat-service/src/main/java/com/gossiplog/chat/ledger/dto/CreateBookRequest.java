package com.gossiplog.chat.ledger.dto;

import java.util.List;

public record CreateBookRequest(List<ItemInput> items) {
}
