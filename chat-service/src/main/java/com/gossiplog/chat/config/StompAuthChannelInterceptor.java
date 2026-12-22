package com.gossiplog.chat.config;

import com.gossiplog.chat.service.room.RoomMembershipChecker;
import io.jsonwebtoken.Claims;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.MessageDeliveryException;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.stereotype.Component;

import java.security.Principal;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Inbound STOMP channel interceptor that handles:
 * <ol>
 *   <li><b>CONNECT</b> — establishes the session identity and promotes it to
 *       {@link Principal} so that {@code convertAndSendToUser} works. The
 *       identity comes from the gateway-verified handshake
 *       ({@code sessionAttributes.userId}) or, when the handshake carried none
 *       (browser clients cannot set handshake headers), from a native STOMP
 *       header {@code Authorization: Bearer <jwt>} validated with the same
 *       secret and blacklist the REST path uses. A CONNECT with neither is
 *       rejected (ERROR frame + session close).</li>
 *   <li><b>SUBSCRIBE</b> — authorizes room-topic subscriptions against
 *       {@link RoomMembershipChecker}. Non-members silently have their
 *       SUBSCRIBE frame dropped (returns {@code null}) rather than throwing,
 *       to avoid killing the WebSocket session on edge-case timing issues.</li>
 * </ol>
 *
 * <p>SUBSCRIBE is allow-listed: {@code /user/queue/...} (no membership check)
 * and {@code /topic/chat/{roomId}} plus the sub-topics the server publishes
 * (membership-checked). Anything else, and any destination with an Ant
 * wildcard or template character, is dropped. SEND is accepted only for
 * {@code /app/...} so clients can never publish to the broker directly.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class StompAuthChannelInterceptor implements ChannelInterceptor {

    private static final String BEARER_PREFIX = "Bearer ";

    /**
     * CONNECT rejection text sent in the STOMP ERROR frame. The frontend
     * ({@code isUnauthorizedStompError} in {@code stomp_support.dart}) stops
     * reconnecting only when the frame contains "unauthorized" — keep the two in sync.
     */
    static final String CONNECT_REJECTED_MESSAGE = "Unauthorized";

    private final RoomMembershipChecker membershipChecker;
    private final JwtUtil jwtUtil;
    private final TokenBlacklistService tokenBlacklistService;

    /**
     * Matches {@code /topic/chat/{roomId}} and any sub-path
     * (e.g. {@code /topic/chat/room-1/typing}, {@code /topic/chat/room-1/thread/t1}).
     * Capture group 1 = roomId.
     */
    private static final Pattern ROOM_TOPIC_PATTERN =
            Pattern.compile("^/topic/chat/([^/]+)(?:/(?:errors|read-receipts|typing|presence|members))?$");

    /** Per-user queues; resolved by the user-destination handler to the subscriber's own session. */
    private static final Pattern USER_QUEUE_PATTERN = Pattern.compile("^/user/queue/[^/]+$");

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        StompHeaderAccessor accessor =
                MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
        if (accessor == null) return message;

        StompCommand command = accessor.getCommand();
        if (command == null) return message;

        return switch (command) {
            case CONNECT -> handleConnect(message, accessor);
            case SUBSCRIBE -> handleSubscribe(message, accessor);
            case SEND -> handleSend(message, accessor);
            default -> message;
        };
    }

    /**
     * CONNECT: session identity from the handshake wins; otherwise a valid
     * Bearer token in the native {@code Authorization} header; otherwise reject.
     */
    private Message<?> handleConnect(Message<?> message, StompHeaderAccessor accessor) {
        Map<String, Object> attrs = accessor.getSessionAttributes();
        String userId = attrs != null ? (String) attrs.get("userId") : null;
        if (userId == null || userId.isBlank()) {
            Claims claims = authenticateBearer(accessor);
            if (claims == null) {
                log.warn("STOMP CONNECT rejected: no gateway identity and no valid Bearer token (session={})",
                        accessor.getSessionId());
                throw new MessageDeliveryException(message, CONNECT_REJECTED_MESSAGE);
            }
            userId = claims.getSubject();
            if (attrs != null) {
                String username = claims.get("username", String.class);
                attrs.put("userId", userId);
                attrs.put("username", username != null && !username.isBlank() ? username : userId);
            }
        }
        final String uid = userId;
        accessor.setUser(() -> uid);
        return message;
    }

    /** @return verified, non-blacklisted claims with a subject, or {@code null}. */
    private Claims authenticateBearer(StompHeaderAccessor accessor) {
        String header = accessor.getFirstNativeHeader("Authorization");
        if (header == null) {
            header = accessor.getFirstNativeHeader("authorization");
        }
        if (header == null || !header.startsWith(BEARER_PREFIX)) {
            return null;
        }
        Claims claims;
        try {
            claims = jwtUtil.parseToken(header.substring(BEARER_PREFIX.length()).trim());
        } catch (Exception e) {
            log.debug("STOMP CONNECT JWT 검증 실패: {}", e.getMessage());
            return null;
        }
        if (claims.getSubject() == null || claims.getSubject().isBlank()) {
            return null;
        }
        String jti = claims.getId();
        if (jti != null && tokenBlacklistService.isBlacklisted(jti)) {
            log.debug("STOMP CONNECT blacklisted token rejected: jti={}", jti);
            return null;
        }
        return claims;
    }

    /**
     * SEND 프레임 한도(세션당 토큰 버킷). gateway는 WebSocket 라우트에 레이트 리밋을 걸지 않으므로
     * 연결 하나로 메시지를 쏟아붓는 것은 여기서 막는다. 정상 클라이언트는 타이핑(500ms 디바운스, 초당 2회 이하),
     * 직접 보내는 메시지, 받은 메시지마다 보내는 읽음 표시 정도라 초당 10회·버스트 30이면 닿지 않는다.
     * 세션 속성에 두어 세션이 끝나면 같이 사라진다. 세션 수는 frontend nginx의 IP당 연결 수 제한이 묶는다.
     */
    static final int SEND_PER_SECOND = 10;
    static final int SEND_BURST = 30;
    private static final String SEND_BUCKET_ATTR = "stompSendBucket";

    /** SEND: only application destinations; broker destinations are client-unpublishable. */
    private Message<?> handleSend(Message<?> message, StompHeaderAccessor accessor) {
        String destination = accessor.getDestination();
        if (destination == null || !destination.startsWith("/app/")) {
            log.warn("STOMP SEND rejected: destination={} session={}", destination, accessor.getSessionId());
            return null;
        }
        Map<String, Object> attrs = accessor.getSessionAttributes();
        if (attrs != null) {
            SendBucket bucket = (SendBucket) attrs.computeIfAbsent(
                    SEND_BUCKET_ATTR, k -> new SendBucket(System.nanoTime()));
            if (!bucket.tryAcquire(System.nanoTime())) {
                if (bucket.markWarned()) {
                    log.warn("STOMP SEND rate limit exceeded, dropping frames: user={} session={}",
                            attrs.get("userId"), accessor.getSessionId());
                }
                return null;
            }
        }
        return message;
    }

    /** 초당 {@link #SEND_PER_SECOND}개씩 채워지고 {@link #SEND_BURST}개까지 쌓이는 토큰 버킷. */
    static final class SendBucket {
        private static final double NANOS_PER_TOKEN = 1_000_000_000.0 / SEND_PER_SECOND;
        private double tokens = SEND_BURST;
        private long lastNanos;
        private boolean warned;

        SendBucket(long nowNanos) {
            this.lastNanos = nowNanos;
        }

        synchronized boolean tryAcquire(long nowNanos) {
            tokens = Math.min(SEND_BURST, tokens + (nowNanos - lastNanos) / NANOS_PER_TOKEN);
            lastNanos = nowNanos;
            if (tokens >= 1) {
                tokens -= 1;
                warned = false;
                return true;
            }
            return false;
        }

        /** 초과 구간마다 경고 로그를 한 번만 남긴다(폭주가 로그 폭주로 번지지 않게). */
        synchronized boolean markWarned() {
            boolean first = !warned;
            warned = true;
            return first;
        }
    }

    /**
     * SUBSCRIBE: authorize room-topic destinations against membership.
     * Returns {@code null} to silently drop the frame if the user is not a member.
     */
    private Message<?> handleSubscribe(Message<?> message, StompHeaderAccessor accessor) {
        String destination = accessor.getDestination();
        if (destination == null || destination.indexOf('*') >= 0 || destination.indexOf('?') >= 0
                || destination.indexOf('{') >= 0) {
            log.warn("STOMP SUBSCRIBE rejected: wildcard or missing destination={}", destination);
            return null;
        }
        if (USER_QUEUE_PATTERN.matcher(destination).matches()) {
            return message;
        }

        Matcher matcher = ROOM_TOPIC_PATTERN.matcher(destination);
        if (!matcher.matches()) {
            log.warn("STOMP SUBSCRIBE rejected: destination not allow-listed: {}", destination);
            return null;
        }

        String roomId = matcher.group(1);
        if (roomId.isBlank()) {
            log.warn("STOMP SUBSCRIBE rejected: empty roomId in destination={}", destination);
            return null;
        }

        String userId = extractUserId(accessor);
        if (userId == null || userId.isBlank()) {
            log.warn("STOMP SUBSCRIBE rejected: no userId in session for destination={}", destination);
            return null;
        }

        if (!membershipChecker.isMember(roomId, userId)) {
            log.warn("STOMP SUBSCRIBE rejected: non-member user={} room={} destination={}",
                    userId, roomId, destination);
            return null;
        }

        return message;
    }

    private String extractUserId(StompHeaderAccessor accessor) {
        // Try Principal first (set during CONNECT)
        Principal user = accessor.getUser();
        if (user != null && user.getName() != null && !user.getName().isBlank()) {
            return user.getName();
        }
        // Fall back to session attributes (always available from handshake)
        Map<String, Object> attrs = accessor.getSessionAttributes();
        if (attrs != null) {
            return (String) attrs.get("userId");
        }
        return null;
    }
}
