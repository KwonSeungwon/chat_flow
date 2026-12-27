# Gossiplog

친구랑 노는 놀이터 앱. 채팅과 학습 퀴즈 게임, 공동 장부, 네컷 포토부스를 한 앱에 담았다. 웹은 https://app.gossiplog.com 에서 쓰고 Android는 APK로 설치한다.

[![CI](https://github.com/KwonSeungwon/chat_flow/actions/workflows/ci.yml/badge.svg)](https://github.com/KwonSeungwon/chat_flow/actions/workflows/ci.yml)

## 목차

- [주요 기능](#주요-기능)
- [아키텍처](#아키텍처)
- [기술 스택](#기술-스택)
- [프로젝트 구조](#프로젝트-구조)
- [로컬 실행](#로컬-실행)
- [테스트](#테스트)
- [배포 흐름](#배포-흐름)
- [문서](#문서)
- [내부 식별자](#내부-식별자)

## 주요 기능

| 기능 | 라우트 | 내용 |
| --- | --- | --- |
| 채팅 | `/chat`, `/chat/:roomId` | WebSocket(STOMP) 실시간 채팅. 공개·비밀방, DM, 답글, 반응, 수정 이력, 고정, 멘션(`/mentions`), 예약 메시지(`/scheduled`), 파일, 읽음 상태, 초대 링크(`/invite/:token`), 방 역할·밴·신고, FCM 푸시 |
| 개발 위키던전 | `/world` | 개발 지식 4지선다 퀴즈 게임. 밀리터리 테마. 던전 전투, 도감(`/world/collection`), 복습(`/world/review/:topicId`), 문제 검수(`/world/admin`) |
| 공동 장부 | `/ledger` | 통장을 합치지 않은 부부·커플이 항목마다 담당자를 정하고 누가 무엇을 냈는지 같이 보는 장부. 정산 계산은 하지 않는다 |
| 새해 네컷 | `/photobooth` | 카메라로 여덟 장을 찍어 네 장을 고르고 배경지·스티커를 얹어 세로 스트립으로 저장한다. 2027 새해 테마가 기본이고 크리스마스 테마는 "지난 시즌" 묶음에 남아 있다. 합성은 기기 안에서만 하고 사진을 서버에 올리지 않는다 |

가입은 아이디·비밀번호 또는 카카오·네이버·구글 로그인으로 한다. 카카오톡·인스타그램 같은 인앱 브라우저로 들어오면 외부 브라우저로 열도록 안내한다(구글 OAuth가 인앱 브라우저를 막기 때문).

위키던전 문제는 리포 밖 도구로 만들어 관리자 bulk API로 올리고, 관리자가 승인한 문제만 출제한다. 관리자는 chat-service 환경 변수 `GAME_ADMIN_USER_IDS`(users.user_id, 쉼표 구분)로 지정한다.

## 아키텍처

```
Flutter Web (nginx) / Android APK
        │  HTTP(Dio) · WebSocket(STOMP, /ws-native)
        ▼
Gateway Service (Spring Cloud Gateway, 8000)
  인증(JWT, 소셜 로그인), 라우팅, rate limit
        │
        ▼
Chat Service (Spring Boot, 8080)
  채팅 · game(위키던전) · ledger(공동 장부) 패키지
        │
        ├── PostgreSQL 16 (Flyway 마이그레이션)
        └── Valkey 7.2 (Redis 호환)
```

백엔드는 Gateway와 Chat 두 서비스다. 위키던전과 공동 장부는 chat-service 안의 패키지(`com.gossiplog.chat.game`, `com.gossiplog.chat.ledger`)이고, 포토부스는 프론트엔드만으로 동작한다.

## 기술 스택

| 영역 | 사용 기술 |
| --- | --- |
| 백엔드 | Java 17(소스 호환, CI는 Temurin 21), Spring Boot 3.2, Spring Cloud Gateway, Spring WebSocket(STOMP), JPA, Flyway |
| 프론트엔드 | Flutter 3.41+(pubspec.lock 기준, CI 3.41.6), Dart 3.11+, Riverpod 2.5, GoRouter 14, Dio 5, stomp_dart_client 2, camera, Flame |
| 데이터 | PostgreSQL 16(운영) / H2(chat-service 로컬), Valkey 7.2 |
| 빌드·품질 | Gradle(멀티 모듈), Checkstyle, JaCoCo, flutter_lints |
| 배포 | Docker, GHCR, Helm(umbrella chart), K3s, Cloudflare Tunnel, GitHub Actions |

## 프로젝트 구조

```
chat_flow/
├── common/                 # 공유 DTO·예외 처리 (bootJar 없음)
├── gateway-service/        # 인증, 소셜 로그인, 라우팅, rate limit
├── chat-service/           # 채팅 + game + ledger
│   └── src/main/java/com/gossiplog/chat/
│       ├── controller/ service/ entity/ repository/ ...   # 채팅
│       ├── game/           # 개발 위키던전
│       └── ledger/         # 공동 장부
├── frontend/               # Flutter Web + Android
│   ├── lib/core/           # 네트워크(Dio, STOMP), 라우터, 테마
│   ├── lib/features/       # auth, chat, command_palette, ledger, photobooth, profile, world
│   ├── lib/shared/         # 모델, 놀이터 로비 카드, 공용 위젯
│   ├── web/                # index.html, gossiplog-app.apk
│   ├── nginx.conf
│   └── Dockerfile
├── helm/gossiplog/         # umbrella chart (gateway-service, chat-service, frontend)
├── k8s/infra/              # PostgreSQL·Valkey 등 클러스터 인프라 매니페스트
├── monitoring/             # Prometheus 설정 (로컬)
├── scripts/                # deploy-k3s.sh, status.sh, hooks/pre-push, start/stop-local.sh
├── docs/superpowers/       # 설계(specs)·계획(plans) 문서
└── docker-compose.local.yml
```

## 로컬 실행

필요한 것: JDK 17 이상(CI는 21), Flutter SDK 3.41 이상, Docker.

1. 인프라를 띄운다. Valkey와 PostgreSQL 외에 Prometheus·Grafana·Zipkin도 같이 뜬다.
   ```bash
   docker compose -f docker-compose.local.yml up -d
   ```
2. 로컬 설정 파일을 만든다. `application-local.yml`은 gitignored라 템플릿에서 만든다. 템플릿에 든 `spring.profiles.active: local`은 Spring Boot 3가 프로필 전용 파일 안에서 거부하므로(`InvalidConfigDataPropertyException`) 복사하면서 그 두 줄을 뺀다.
   ```bash
   for svc in gateway-service chat-service; do
     sed '/^  profiles:$/{N;/\n    active: local/d;}' \
       "$svc/src/main/resources/application-local.yml.example" \
       > "$svc/src/main/resources/application-local.yml"
   done
   ```
   gateway는 로컬 PostgreSQL(`gossiplog_local`)을, chat-service는 H2 메모리 DB를 쓴다. chat-service의 `firebase.service-account-path`는 FCM을 쓸 때만 자기 경로로 바꾼다.
3. 백엔드를 실행한다.
   ```bash
   SPRING_PROFILES_ACTIVE=local ./gradlew bootRun --parallel
   # 개별 실행: SPRING_PROFILES_ACTIVE=local ./gradlew :chat-service:bootRun
   ```
   `scripts/start-local.sh`는 1단계와 3단계(빌드 후 두 서비스 백그라운드 실행)를 한 번에 한다. 2단계와 `mkdir -p logs`는 먼저 해 둔다. 중지는 `scripts/stop-local.sh`.
4. 프론트엔드를 준비한다. `frontend/.env`는 pubspec asset이라 파일이 있어야 빌드된다. 아래 명령은 기존 `.env`를 덮어쓴다.
   ```bash
   cd frontend
   printf 'API_BASE_URL=http://10.0.2.2:8000\nWS_URL=ws://10.0.2.2:8000/ws-native\n' > .env
   flutter pub get
   flutter run          # Android 에뮬레이터 (10.0.2.2 = 호스트의 localhost)
   ```
   `.env`의 주소는 Android 같은 네이티브 빌드만 읽는다. 웹은 API·WebSocket 주소를 현재 origin에서 만든다. 그래서 `flutter run -d chrome`만으로는 요청이 Flutter 개발 서버로 가서 로그인·채팅이 되지 않는다. 웹으로 로컬 백엔드를 쓰려면 같은 origin에서 `/api`·`/ws-native`를 gateway(8000)로 넘기는 리버스 프록시를 앞에 둔다.

Android APK는 `flutter build apk --release`로 만든다. 배포본은 `frontend/web/gossiplog-app.apk`에 두고 웹의 `/gossiplog-app.apk`로 내려받는다. 현재 버전은 `frontend/pubspec.yaml`의 `version`(3.0.13)이다.

## 테스트

```bash
./gradlew build                 # 백엔드 컴파일 + 테스트 + Checkstyle
./gradlew test                  # 백엔드 테스트만
./gradlew :chat-service:test    # 서비스 하나
./gradlew jacocoTestReport      # 커버리지

cd frontend
flutter analyze
flutter test
```

`git config core.hooksPath scripts/hooks`로 pre-push 훅을 켜면 바뀐 영역에 따라 백엔드 테스트나 `flutter analyze`를 push 전에 돌린다. `scripts/status.sh`는 브랜치, develop 대비 차이, 마지막 develop 빌드 결과를 한 화면에 보여 준다.

## 배포 흐름

운영은 자체 K3s 단일 노드에서 돈다. 외부 트래픽은 Cloudflare Tunnel로 들어온다.

1. 피처 브랜치를 `develop`에 머지하면 `develop-build.yml`이 테스트를 다시 돌리고 서비스별 amd64 이미지를 GHCR(`ghcr.io/kwonseungwon/gossiplog/<service>`)로 push한다. 태그는 `sha-<commit>`과 `develop-latest`다.
2. `helm/gossiplog/values-k3s.yaml`에서 배포할 서비스의 `image.tag`를 그 sha로 고정하고 커밋한다. 태그는 서비스마다 따로 고정한다.
3. 노드에서 `helm upgrade`로 반영한다. 서비스 하나만 바꿀 때는 수동 워크플로 `deploy-k3s.yml`(Deploy to K3s)도 쓴다.
4. 프론트엔드를 배포한 뒤에는 Cloudflare 캐시를 비운다.

클러스터 인프라(PostgreSQL, Valkey)와 Secret은 `scripts/deploy-k3s.sh infra|secrets`로 처음 한 번 만든다. 필요한 환경 변수는 `scripts/.env.deploy.example`을 본다.

| 워크플로 | 트리거 | 내용 |
| --- | --- | --- |
| `ci.yml` | main·develop·release·hotfix push, main·develop PR | `./gradlew build`(테스트·Checkstyle), `flutter analyze`(실패해도 통과)·`flutter test`, Trivy 스캔 |
| `develop-build.yml` | develop push, 수동 | 이미지 빌드 후 GHCR push |
| `deploy-k3s.yml` | 수동 | 서비스·태그를 골라 K3s에 롤아웃 |
| `uptime-check.yml` | 10분마다 | app.gossiplog.com이 응답하지 않으면 실패해 알림 메일을 보낸다 |

운영 보안 설정은 다음과 같다.

- nginx(프론트엔드 차트의 ConfigMap): 문서(index.html) 응답에 보안 헤더(CSP `frame-ancestors`, X-Frame-Options, nosniff, Referrer-Policy, Permissions-Policy), `CF-Connecting-IP` 기준 IP당 rate limit(API·인증·업로드), 클라이언트가 보낸 IP 헤더 덮어쓰기
- gateway: 로그인 rate limit, JWT + Valkey 토큰 블랙리스트
- chat-service: STOMP SEND 세션당 제한

## 문서

- 설계: [`docs/superpowers/specs/`](docs/superpowers/specs/) — 예: [공동 장부](docs/superpowers/specs/2026-12-09-couple-ledger-design.md), [네컷 포토부스](docs/superpowers/specs/2026-12-21-xmas-photobooth-design.md), [위키 던전](docs/superpowers/specs/2026-10-16-wiki-dungeon-design.md)
- 계획·진행 메모: [`docs/superpowers/plans/`](docs/superpowers/plans/)
- 기여 규칙: [`CONTRIBUTING.md`](CONTRIBUTING.md), 에이전트용 가이드: [`AGENTS.md`](AGENTS.md), [`CLAUDE.md`](CLAUDE.md)

브랜치는 Git Flow(`main`, `develop`, `feature/*`, `hotfix/*`)를 쓰고 커밋 메시지는 Conventional Commits를 따른다.

변경 이력: 2026-03 React/Electron에서 Flutter로 옮겼다. 2026-04 EC2에서 K3s로 이관했다. 2026-10 검색·AI 요약 서비스와 Elasticsearch·Kafka를 걷어내고 이름을 ChatFlow에서 Gossiplog로 바꿨다.

## 내부 식별자

이름을 `gossiplog`로 바꾸지 않고 `chatflow`로 남긴 식별자와 이유.

| 식별자 | 이유 |
| --- | --- |
| Android `applicationId`/`namespace` `ai.chatflow.app`, Firebase(`google-services.json`) | 바꾸면 다른 앱이 되어 재설치와 Firebase 재등록이 필요하다 |
| 운영 PostgreSQL 데이터베이스·사용자 이름 `chatflow` | Secret 값이라 유지한다. Secret 이름만 `gossiplog-*`로 바꿨다 |
| GitHub 리포 이름 `chat_flow`, 로컬 디렉터리 | 리포 이전이 필요해 범위 밖이다 |
| `.claude/` 하네스 파일 | personal-harness-kit이 렌더하는 파일이다 |
| `docs/superpowers/**` | 과거 계획 기록이다 |
