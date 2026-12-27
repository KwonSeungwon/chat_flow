package com.gossiplog.chat.ledger.controller;

import com.gossiplog.chat.auth.AuthInterceptor;
import com.gossiplog.chat.auth.AuthenticatedUserResolver;
import com.gossiplog.chat.auth.TestAuthFilter;
import com.gossiplog.chat.controller.RoomMembershipGuard;
import com.gossiplog.chat.exception.GlobalExceptionHandler;
import com.gossiplog.chat.ledger.dto.CoverView;
import com.gossiplog.chat.ledger.dto.EntryInput;
import com.gossiplog.chat.ledger.dto.EntryView;
import com.gossiplog.chat.ledger.dto.ItemView;
import com.gossiplog.chat.ledger.dto.JoinRequest;
import com.gossiplog.chat.ledger.dto.MemberView;
import com.gossiplog.chat.ledger.dto.MonthView;
import com.gossiplog.chat.ledger.dto.SeatTotal;
import com.gossiplog.chat.ledger.exception.LedgerException;
import com.gossiplog.chat.ledger.service.LedgerService;
import com.fasterxml.jackson.databind.SerializationFeature;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.MediaType;
import org.springframework.http.converter.json.Jackson2ObjectMapperBuilder;
import org.springframework.http.converter.json.MappingJackson2HttpMessageConverter;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.time.LocalDate;
import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@ExtendWith(MockitoExtension.class)
class LedgerControllerTest {

    private static final String USER = "user-1";

    @Mock
    private LedgerService service;
    @Mock
    private RoomMembershipGuard membershipGuard;

    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.standaloneSetup(new LedgerController(service))
                .setCustomArgumentResolvers(new AuthenticatedUserResolver())
                .addFilters(TestAuthFilter.fromUserIdHeader())
                .addInterceptors(new AuthInterceptor(membershipGuard))
                .setControllerAdvice(new GlobalExceptionHandler())
                // prod와 같게 LocalDate를 "2026-12-09" 문자열로 쓴다(write-dates-as-timestamps: false).
                .setMessageConverters(new MappingJackson2HttpMessageConverter(
                        Jackson2ObjectMapperBuilder.json()
                                .featuresToDisable(SerializationFeature.WRITE_DATES_AS_TIMESTAMPS).build()))
                .build();
    }

    private static MonthView sampleMonth() {
        return new MonthView("2026-12", 1, "ABCD2345",
                List.of(new MemberView(1, "지수", true), new MemberView(2, "상대", false)),
                List.of(new SeatTotal(1, 850_000), new SeatTotal(2, 0)),
                List.of(new ItemView(10, "월세", 1, "FIXED", 850_000L, 25, false, false, true, 850_000, 1, null, 0)),
                List.of(new CoverView(2, 1, 45_000)), 798_000);
    }

    @Test
    void missingUserHeader_returns401() throws Exception {
        mockMvc.perform(get("/api/ledger/month")).andExpect(status().isUnauthorized());
        mockMvc.perform(post("/api/ledger/entries").contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(delete("/api/ledger/entries/1")).andExpect(status().isUnauthorized());
        verifyNoInteractions(service);
    }

    @Test
    void month_returnsView() throws Exception {
        when(service.month(USER, "2026-12")).thenReturn(sampleMonth());

        mockMvc.perform(get("/api/ledger/month").param("month", "2026-12").header("X-User-Id", USER))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.mySeat").value(1))
                .andExpect(jsonPath("$.data.inviteCode").value("ABCD2345"))
                .andExpect(jsonPath("$.data.members[1].joined").value(false))
                .andExpect(jsonPath("$.data.items[0].paid").value(true))
                .andExpect(jsonPath("$.data.items[0].lastMonthAmount").isEmpty())
                .andExpect(jsonPath("$.data.items[0].prevMonthTotal").value(0))
                .andExpect(jsonPath("$.data.prevTotal").value(798_000))
                .andExpect(jsonPath("$.data.covers[0].payerSeat").value(2));
    }

    @Test
    void month_notMember_returns404() throws Exception {
        when(service.month(USER, null)).thenThrow(LedgerException.notFound());

        mockMvc.perform(get("/api/ledger/month").header("X-User-Id", USER))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("LEDGER_NOT_FOUND"));
    }

    @Test
    void join_passesUsername() throws Exception {
        when(service.join(eq(USER), eq("민호"), any(JoinRequest.class))).thenReturn(sampleMonth());

        // 게이트웨이는 X-Username을 URL 인코딩해서 넘긴다.
        mockMvc.perform(post("/api/ledger/join").header("X-User-Id", USER).header("X-Username", "%EB%AF%BC%ED%98%B8")
                        .contentType(MediaType.APPLICATION_JSON).content("{\"inviteCode\":\"abcd2345\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.month").value("2026-12"));
        verify(service).join(USER, "민호", new JoinRequest("abcd2345"));
    }

    @Test
    void addEntry_parsesDateAndReturnsView() throws Exception {
        EntryInput in = new EntryInput(10L, 68_000L, LocalDate.of(2026, 12, 9), "이마트", null);
        when(service.addEntry(USER, in)).thenReturn(
                new EntryView(5, 10, "장보기", 2, 2, false, 68_000, LocalDate.of(2026, 12, 9), "이마트"));

        mockMvc.perform(post("/api/ledger/entries").header("X-User-Id", USER)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"itemId\":10,\"amount\":68000,\"spentOn\":\"2026-12-09\",\"memo\":\"이마트\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.id").value(5))
                .andExpect(jsonPath("$.data.spentOn").value("2026-12-09"))
                .andExpect(jsonPath("$.data.cover").value(false));
    }

    @Test
    void entries_filtersByItem() throws Exception {
        when(service.entries(USER, "2026-11", 10L)).thenReturn(List.of());

        mockMvc.perform(get("/api/ledger/entries").param("month", "2026-11").param("itemId", "10")
                        .header("X-User-Id", USER))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data").isArray());
    }

    @Test
    void patchItem_deleteEntry_leave() throws Exception {
        mockMvc.perform(patch("/api/ledger/items/10").header("X-User-Id", USER)
                        .contentType(MediaType.APPLICATION_JSON).content("{\"archived\":true}"))
                .andExpect(status().isOk());
        mockMvc.perform(delete("/api/ledger/entries/5").header("X-User-Id", USER)).andExpect(status().isOk());
        mockMvc.perform(post("/api/ledger/leave").header("X-User-Id", USER)).andExpect(status().isOk());

        verify(service).patchItem(eq(USER), eq(10L), any());
        verify(service).deleteEntry(USER, 5L);
        verify(service).leave(USER);
    }

    @Test
    void create_conflict_returns409() throws Exception {
        when(service.create(eq(USER), isNull(), any()))
                .thenThrow(LedgerException.conflict("ALREADY_IN_BOOK", "already"));

        mockMvc.perform(post("/api/ledger/books").header("X-User-Id", USER)
                        .contentType(MediaType.APPLICATION_JSON).content("{\"items\":[]}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ALREADY_IN_BOOK"));
    }

    @Test
    void items_returnsAllItems() throws Exception {
        when(service.items(USER)).thenReturn(List.of(
                new ItemView(10, "월세", 1, "FIXED", 850_000L, 25, false, true, false, 0, 0, null, 0)));

        mockMvc.perform(get("/api/ledger/items").header("X-User-Id", USER))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data[0].archived").value(true));
    }
}
