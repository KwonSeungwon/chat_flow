package com.gossiplog.chat.ledger.exception;

import lombok.Getter;

/** 장부 오류. HTTP 상태와 고정 코드를 가진다. */
@Getter
public class LedgerException extends RuntimeException {

    private final int status;
    private final String code;

    public LedgerException(int status, String code, String message) {
        super(message);
        this.status = status;
        this.code = code;
    }

    public static LedgerException notFound() {
        return new LedgerException(404, "LEDGER_NOT_FOUND", "ledger not found");
    }

    public static LedgerException validation(String message) {
        return new LedgerException(400, "VALIDATION_ERROR", message);
    }

    public static LedgerException conflict(String code, String message) {
        return new LedgerException(409, code, message);
    }
}
