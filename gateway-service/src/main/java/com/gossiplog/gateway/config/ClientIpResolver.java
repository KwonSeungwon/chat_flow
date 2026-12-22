package com.gossiplog.gateway.config;

import org.springframework.http.server.reactive.ServerHttpRequest;

import java.net.InetSocketAddress;

/**
 * 클라이언트 IP 해석.
 *
 * 운영 경로: Cloudflare → cloudflared(노드) → frontend nginx(ClusterIP) → gateway. 노드에 공개 포트·Ingress가 없어
 * 외부 요청은 모두 Cloudflare를 거친다.
 * - CF-Connecting-IP: Cloudflare가 항상 설정(클라이언트가 보낸 값은 덮어쓴다). frontend nginx가 real_ip로 검증한
 *   $remote_addr로 다시 덮어써 gateway에 넘긴다. gateway는 ClusterIP라 외부에서는 nginx를 거쳐야만 닿는다
 *   (클러스터 안의 파드는 직접 호출할 수 있으므로 클러스터 내부는 신뢰 경계 안으로 본다).
 * - X-Real-IP는 쓰지 않는다. 구버전 nginx는 터널 홉(10.42.0.1)으로 덮어써 모든 사용자가 한 버킷이 됐다.
 * - X-Forwarded-For는 쓰지 않는다. 첫 값은 클라이언트가 위조할 수 있어 바꿔 보내면 IP 기반 제한을 피한다.
 * - CF 헤더가 없으면(로컬 개발, 클러스터 내부 호출) 직전 홉 주소를 쓴다.
 */
public final class ClientIpResolver {

    private static final String CF_CONNECTING_IP = "CF-Connecting-IP";

    private ClientIpResolver() {
    }

    /** Order: CF-Connecting-IP → remoteAddress. */
    public static String resolve(ServerHttpRequest request) {
        String cf = request.getHeaders().getFirst(CF_CONNECTING_IP);
        if (cf != null && !cf.isBlank()) {
            return cf.trim();
        }
        InetSocketAddress remote = request.getRemoteAddress();
        if (remote != null && remote.getAddress() != null) {
            return remote.getAddress().getHostAddress();
        }
        return "unknown";
    }
}
