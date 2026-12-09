-- 공동 장부: 두 사람이 항목별 담당과 지출을 같이 본다.
CREATE TABLE ledger_book (
    id          BIGSERIAL                PRIMARY KEY,
    invite_code VARCHAR(8)               NOT NULL UNIQUE,
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE ledger_member (
    id           BIGSERIAL                PRIMARY KEY,
    book_id      BIGINT                   NOT NULL REFERENCES ledger_book (id),
    seat         INTEGER                  NOT NULL CHECK (seat IN (1, 2)),
    user_id      VARCHAR(64)              UNIQUE,
    display_name VARCHAR(40)              NOT NULL,
    joined_at    TIMESTAMP WITH TIME ZONE,
    CONSTRAINT uq_ledger_member_seat UNIQUE (book_id, seat)
);

CREATE TABLE ledger_item (
    id           BIGSERIAL   PRIMARY KEY,
    book_id      BIGINT      NOT NULL REFERENCES ledger_book (id),
    name         VARCHAR(40) NOT NULL,
    owner_seat   INTEGER,
    kind         VARCHAR(10) NOT NULL,
    fixed_amount BIGINT,
    due_day      INTEGER,
    sort_order   INTEGER     NOT NULL,
    archived     BOOLEAN     NOT NULL DEFAULT FALSE,
    is_other     BOOLEAN     NOT NULL DEFAULT FALSE
);

CREATE INDEX idx_ledger_item_book ON ledger_item (book_id);

CREATE TABLE ledger_entry (
    id         BIGSERIAL                PRIMARY KEY,
    book_id    BIGINT                   NOT NULL REFERENCES ledger_book (id),
    item_id    BIGINT                   NOT NULL REFERENCES ledger_item (id),
    payer_seat INTEGER                  NOT NULL,
    owner_seat INTEGER,
    amount     BIGINT                   NOT NULL,
    spent_on   DATE                     NOT NULL,
    memo       VARCHAR(200),
    created_by VARCHAR(64)              NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE INDEX idx_ledger_entry_book_spent ON ledger_entry (book_id, spent_on);
