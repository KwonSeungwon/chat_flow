package com.gossiplog.gateway.config;

import org.junit.jupiter.api.Test;
import org.springframework.cloud.gateway.filter.ratelimit.KeyResolver;
import org.springframework.mock.http.server.reactive.MockServerHttpRequest;
import org.springframework.mock.web.server.MockServerWebExchange;

import java.net.InetSocketAddress;

import static org.junit.jupiter.api.Assertions.assertEquals;

class RateLimiterConfigTest {

    private final KeyResolver resolver = new RateLimiterConfig().userKeyResolver();

    private String keyOf(MockServerHttpRequest.BaseBuilder<?> builder) {
        return resolver.resolve(MockServerWebExchange.from(builder.build())).block();
    }

    @Test
    void authenticatedRequest_keyedByUserId() {
        // X-User-Id는 JwtAuthenticationWebFilter가 클라이언트 값을 지우고 토큰에서 다시 넣는다.
        assertEquals("user:42", keyOf(MockServerHttpRequest.get("/api/chat/rooms")
                .header("X-User-Id", "42")
                .header("CF-Connecting-IP", "203.0.113.7")));
    }

    @Test
    void anonymousRequest_keyedByClientIp() {
        assertEquals("ip:203.0.113.7", keyOf(MockServerHttpRequest.post("/api/fcm/unsubscribe-all")
                .header("CF-Connecting-IP", "203.0.113.7")
                .remoteAddress(new InetSocketAddress("10.42.0.9", 1))));
    }

    @Test
    void anonymousRequest_forgedXForwardedFor_doesNotChangeKey() {
        // 익명 요청이 XFF만 바꿔 보내도 같은 버킷에 들어가야 한다.
        String a = keyOf(MockServerHttpRequest.post("/api/fcm/unsubscribe-all")
                .header("X-Forwarded-For", "1.1.1.1")
                .remoteAddress(new InetSocketAddress("10.42.0.9", 1)));
        String b = keyOf(MockServerHttpRequest.post("/api/fcm/unsubscribe-all")
                .header("X-Forwarded-For", "2.2.2.2")
                .remoteAddress(new InetSocketAddress("10.42.0.9", 1)));
        assertEquals("ip:10.42.0.9", a);
        assertEquals(a, b);
    }
}
