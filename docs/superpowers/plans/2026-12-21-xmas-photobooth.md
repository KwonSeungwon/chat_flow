# 크리스마스 네컷 Implementation Plan

> **For agentic workers:** Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** 폰 하나로 네 장을 연속 촬영해 크리스마스 프레임 스트립(1200×3600 PNG)으로 저장하는 `/photobooth`를 추가한다.

**Architecture:** Flutter `features/photobooth`. 촬영은 `camera` 패키지(웹은 camera_web, getUserMedia), 합성은 `dart:ui` `PictureRecorder`로 직접 그린다. 서버 변경 없음.

**Spec:** `docs/superpowers/specs/2026-12-21-xmas-photobooth-design.md`

## Global Constraints

- 특정 브랜드(인생네컷 등) 이름·로고·프레임 사용 금지. UI 이름은 "크리스마스 네컷".
- 출력 1200×3600px PNG, 세로 1×4.
- 외부 이미지 에셋·새 폰트 없이 캔버스로 그린다. 새 의존성은 `camera`만.
- iOS Safari(https) 동작. 텍스트 입력이 있으면 16px 이상.
- 디자인은 `frontend-design:frontend-design` 스킬을 따른다.

## Review Focus

1. 카메라 권한 거부·카메라 없음 → 안내 + 사진 4장 고르기로 같은 결과.
2. 촬영 중 화면을 떠남 → 타이머·카메라 컨트롤러 정리(카메라 불이 꺼짐).
3. 4장 중 한 장 촬영 실패 → 빠진 칸으로 합성하지 않고 그 컷 다시 찍기.
4. 세로가 아닌 원본(웹캠 16:9 등) → 칸 비율(3:4 등)로 가운데 잘라 채움, 찌그러짐 없음.
5. 미리보기와 저장본의 좌우 방향 일치.

## Tasks

### Task 1: 합성기
- [x] `lib/features/photobooth/strip_composer.dart`: `Future<Uint8List> composeStrip(List<ui.Image> shots, XmasFrame frame, DateTime date)` → PNG 바이트. `XmasFrame` enum 3종, 칸 cover-crop, 좌우 반전 옵션.
- [x] 테스트: 4장 → 1200×3600 PNG 디코드 확인, 4장 아니면 ArgumentError, 가로 원본도 찌그러지지 않음(칸 비율 유지).

### Task 2: 촬영 흐름
- [x] `photobooth_page.dart`: 프레임 고르기 → 촬영(카운트다운 3초 × 4, 플래시, 진행 점) → 결과(다시 찍기/저장). 카메라는 주입 가능한 인터페이스 뒤에 두어 테스트에서 가짜로 바꾼다.
- [x] 권한 거부·카메라 없음 → file_picker로 4장 고르기.
- [x] 저장: 웹 다운로드(조건부 import), Android `FilePicker.platform.saveFile`.
- [x] 테스트: 가짜 카메라로 4장 자동 촬영 후 결과 화면, 실패 컷 재촬영, dispose 시 정리, 권한 거부 대체 경로.

### Task 3: 진입점·플랫폼
- [x] 라우트 `/photobooth`, 로비 네 번째 타일.
- [x] Android `CAMERA` 권한, 웹 동작 확인.
- [x] `flutter test`, `flutter analyze`(바꾼 파일 새 경고 0).

### Task 4: 리뷰·배포
- [ ] reviewer 검토 반영 → APK 3.0.10 → develop 머지 → CI → helm 태그 → 배포 → prod 모바일 화면 확인.

## 진행 메모

- Task 1~3 완료(483cbd0, 3e05b53, c457f5e). camera 0.12.0+2(camera_web 0.3.6, camerax 0.7.2) — 0.12.1+는 Flutter 3.44 필요.
- 칸은 4:3 가로(둘이 나란히). 웹은 camera_web이 미리보기·사진을 모두 뒤집어 주고, Android는 사진을 원래 방향으로 줘서 합성 때 뒤집는다(`capturesMirrored`).
- 다음: Task 4. 실기기 확인 필요 — iPhone Safari 카메라·저장, Android 전면 미리보기 반전 여부.
