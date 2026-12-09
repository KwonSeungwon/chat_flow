package com.gossiplog.chat.ledger.controller;

import com.gossiplog.chat.auth.AuthHeaders;
import com.gossiplog.chat.auth.AuthenticatedUser;
import com.gossiplog.chat.auth.RequireAuth;
import com.gossiplog.chat.ledger.dto.CreateBookRequest;
import com.gossiplog.chat.ledger.dto.EntryInput;
import com.gossiplog.chat.ledger.dto.EntryView;
import com.gossiplog.chat.ledger.dto.ItemInput;
import com.gossiplog.chat.ledger.dto.ItemPatch;
import com.gossiplog.chat.ledger.dto.ItemView;
import com.gossiplog.chat.ledger.dto.JoinRequest;
import com.gossiplog.chat.ledger.dto.MonthView;
import com.gossiplog.chat.ledger.service.LedgerService;
import com.gossiplog.common.dto.ApiResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/** 부부 공동 장부 API. 구성원이 아니면 모두 404 LEDGER_NOT_FOUND. */
@RestController
@RequestMapping("/api/ledger")
@RequiredArgsConstructor
public class LedgerController {

    private final LedgerService service;

    @RequireAuth
    @GetMapping("/month")
    public ResponseEntity<ApiResponse<MonthView>> month(@AuthenticatedUser String userId,
                                                        @RequestParam(required = false) String month) {
        return ResponseEntity.ok(ApiResponse.ok(service.month(userId, month)));
    }

    @RequireAuth
    @PostMapping("/books")
    public ResponseEntity<ApiResponse<MonthView>> create(
            @AuthenticatedUser String userId,
            @RequestHeader(value = AuthHeaders.X_USERNAME, required = false) String username,
            @RequestBody CreateBookRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(service.create(userId, AuthHeaders.decodeUsername(username), request)));
    }

    @RequireAuth
    @PostMapping("/join")
    public ResponseEntity<ApiResponse<MonthView>> join(
            @AuthenticatedUser String userId,
            @RequestHeader(value = AuthHeaders.X_USERNAME, required = false) String username,
            @RequestBody JoinRequest request) {
        return ResponseEntity.ok(ApiResponse.ok(service.join(userId, AuthHeaders.decodeUsername(username), request)));
    }

    @RequireAuth
    @PostMapping("/leave")
    public ResponseEntity<ApiResponse<Void>> leave(@AuthenticatedUser String userId) {
        service.leave(userId);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }

    @RequireAuth
    @GetMapping("/items")
    public ResponseEntity<ApiResponse<List<ItemView>>> items(@AuthenticatedUser String userId) {
        return ResponseEntity.ok(ApiResponse.ok(service.items(userId)));
    }

    @RequireAuth
    @PostMapping("/items")
    public ResponseEntity<ApiResponse<ItemView>> addItem(@AuthenticatedUser String userId,
                                                         @RequestBody ItemInput request) {
        return ResponseEntity.ok(ApiResponse.ok(service.addItem(userId, request)));
    }

    @RequireAuth
    @PatchMapping("/items/{id}")
    public ResponseEntity<ApiResponse<Void>> patchItem(@AuthenticatedUser String userId, @PathVariable long id,
                                                       @RequestBody ItemPatch request) {
        service.patchItem(userId, id, request);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }

    @RequireAuth
    @GetMapping("/entries")
    public ResponseEntity<ApiResponse<List<EntryView>>> entries(@AuthenticatedUser String userId,
                                                                @RequestParam(required = false) String month,
                                                                @RequestParam(required = false) Long itemId) {
        return ResponseEntity.ok(ApiResponse.ok(service.entries(userId, month, itemId)));
    }

    @RequireAuth
    @PostMapping("/entries")
    public ResponseEntity<ApiResponse<EntryView>> addEntry(@AuthenticatedUser String userId,
                                                           @RequestBody EntryInput request) {
        return ResponseEntity.ok(ApiResponse.ok(service.addEntry(userId, request)));
    }

    @RequireAuth
    @PatchMapping("/entries/{id}")
    public ResponseEntity<ApiResponse<EntryView>> patchEntry(@AuthenticatedUser String userId, @PathVariable long id,
                                                             @RequestBody EntryInput request) {
        return ResponseEntity.ok(ApiResponse.ok(service.patchEntry(userId, id, request)));
    }

    @RequireAuth
    @DeleteMapping("/entries/{id}")
    public ResponseEntity<ApiResponse<Void>> deleteEntry(@AuthenticatedUser String userId, @PathVariable long id) {
        service.deleteEntry(userId, id);
        return ResponseEntity.ok(ApiResponse.ok(null));
    }
}
