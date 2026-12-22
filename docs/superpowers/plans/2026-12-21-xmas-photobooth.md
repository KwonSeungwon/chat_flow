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

## v2 (2026-12-21 추가 요청): 필터·눈송이·얼굴 스티커·태블릿

브랜치 `feature/photobooth-v2`. 기능마다 실패 테스트 먼저, 기능마다 커밋.

### Task 5: 필터
- [x] `photo_filter.dart`: `PhotoFilter` 4종(원본/흑백/촛불/겨울), 5x4 색행렬, SVG feColorMatrix 값(웹 미리보기용, 오프셋 /255).
- [x] 합성: 칸 사진을 그릴 때 `ColorFilter.matrix`. 합성 옵션을 `StripStyle`(프레임·문구·필터·눈·스티커)로 묶는다.
- [x] 미리보기: Android는 `ColorFiltered`, 웹은 video 요소에 같은 행렬의 CSS SVG 필터(플랫폼 뷰라 ColorFiltered가 안 먹는다). 정지 화면·썸네일도 같은 필터.
- [x] 결과 화면에서 바꾸면 다시 합성(기존 세대 번호 경쟁 처리).
- → 확인: 합성 픽셀 테스트(흑백 r=g=b, 촛불 r>b, 겨울 b>r), 페이지 테스트로 미리보기 필터·재합성.

### Task 6: 눈송이
- [x] `snowfall.dart`: 시드 고정 입자, 미리보기 오버레이(기본 켬, disableAnimations면 정지), 합성용 칸 눈.
- [x] 결과 화면 "사진에 눈" 켜기/끄기, 시드는 결과마다 하나로 고정해 재합성해도 같다.
- → 확인: 같은 시드 같은 바이트, 다른 시드 다른 바이트, 애니메이션 끄기 테스트.

### Task 7: 얼굴 스티커
- [x] `stickers.dart`: 스티커 5종 벡터 페인터, `PlacedSticker`(칸 번호·칸 정규 좌표·칸 폭 비율 크기·회전).
- [x] 합성: 칸 안에 스티커를 그린다(필터·눈 위). 화면은 스티커 없는 바탕 PNG + 같은 페인터 오버레이, 저장용 PNG는 스티커 포함.
- [x] 편집: 끌기, 두 손가락 확대/회전, 모서리 손잡이(마우스), 삭제. 폰은 칸 하나를 크게 보여 주는 편집 화면.
- [x] 얼굴 자동 배치: `FaceFinder` 인터페이스. 웹 MediaPipe FaceDetector(0.10.35, 처음 쓸 때 로드), Android ML Kit(google_mlkit_face_detection 0.14.0). 실패·미지원이면 칸 가운데.
- → 확인: 재합성 뒤 같은 칸 위치 픽셀, 가짜 FaceFinder로 자동 배치/실패 경로.

### Task 8: 태블릿
- [x] 넓은 화면(짧은 변 ≥ 600 또는 폭 ≥ 900)에서 촬영·결과를 좌우 배치. 미리보기는 늘 4:3(저장 칸과 같은 구도).
- → 확인: 1024x1366, 1366x1024, 800x1280, 1280x800, 390x664, 390x844에서 넘침 없음·좌우 배치 테스트.

### Task 9: 마무리
- [x] 설계 문서 범위·외부 의존 갱신, 전체 테스트·analyze·web/apk 빌드, 화면 캡처, reviewer 검토.

## 진행 메모

- Task 1~3 완료(483cbd0, 3e05b53, c457f5e). camera 0.12.0+2(camera_web 0.3.6, camerax 0.7.2) — 0.12.1+는 Flutter 3.44 필요.
- 칸은 4:3 가로(둘이 나란히). 웹은 camera_web이 미리보기·사진을 모두 뒤집어 주고, Android는 사진을 원래 방향으로 줘서 합성 때 뒤집는다(`capturesMirrored`).
- 다음: Task 4. 실기기 확인 필요 — iPhone Safari 카메라·저장, Android 전면 미리보기 반전 여부.
- v2(2026-12-21, `feature/photobooth-v2`): Task 5~9 완료. 필터 da7a3dc, 눈 148ca84, 스티커 a3154d6, 얼굴 자동 배치 039a623, 태블릿 09ec2c8, 문서·넓은 결과 246c134, 리뷰 반영 2850461, 문턱 크기 테스트 1c80fc7. 테스트 161개(포토부스) / 전체 858개 통과, web·apk release 빌드 성공.
- APK 73.6MB → 101.7MB(ML Kit 번들 모델 3개 ABI, +28MB). 줄이려면 Play 서비스 비번들 모델(`play-services-mlkit-face-detection`)로 바꾸는 방법이 있다(미적용).
- Chrome(가짜 웹캠 + 실제 인물 사진)에서 MediaPipe 인식·CSS 필터·스티커 자동 배치·저장 PNG까지 확인. 실기기 확인 필요: iPad/iPhone Safari에서 video에 건 SVG 필터가 보이는지와 MediaPipe wasm 속도, 갤럭시탭 가로(자연 방향 가로)에서 미리보기·저장 구도, Android ML Kit 인식 좌표(EXIF 회전).
- 다음: push·develop 머지·배포는 이번 범위 밖(사용자 지시: push하지 않음).
- v3(2026-12-22, `feature/photobooth-frame-after`): 흐름 2289928, 배경지 4종 1653fc9, 스티커 2cdb15f, 폰 타이머·썸네일 크기 000aaef, 문서 de47d63, 리뷰 반영 0e9fefc·12918e0(썸네일 Picture 캐시와 정리, 타이머 터치 44, 테스트 보강). 전체 flutter test 871개 통과, web release·apk(arm64, 57.7MB) 빌드 성공. 캡처는 Chrome 가짜 웹캠으로 폰(390x844·390x664)·iPad 세로/가로에서 촬영·결과 화면과 배경지 7종 저장 PNG.
- 헤드리스 Chrome은 `navigator.canShare`가 참이라 저장이 공유 시트로 가서 캡처 스크립트에서는 꺼야 내려받기가 된다. 미리보기 빌드 시작 시 콘솔 `Error` 3건은 google_fonts 쪽으로 보이며 이번 변경과 무관(촬영 화면 전에 난다).
- 실기기 확인 필요: 폰 결과 화면에서 배경지 썸네일 가로 넘기기(스트립 옆 좁은 칸), 썸네일 7장 래스터 비용(Impeller·CanvasKit은 Picture를 매 합성마다 재생한다. 느리면 썸네일 크기 `ui.Image`로 캐시).
- 썸네일 글꼴은 테마 `titleLarge.fontFamily`(이전 프레임 고르기와 같음)이고 저장본은 `GoogleFonts.notoSansKr(w700)`라 패밀리 이름이 다를 수 있다. 44px 썸네일이라 눈에 띄지 않아 두었다.

- v4(2026-12-22, 같은 브랜치): 내 이미지 스티커 e818d66, 내 이미지 배경지 ca9a1e2, 얼굴 바깥쪽 배치 8d39d48, 리뷰 반영(얼굴 찾는 동안 붙이는 이미지 보호, 읽는 동안 배경지 잠금, clone 실패 시 정리). 캡처 `scratchpad/v4/`(Chrome 가짜 웹캠은 도형으로 그린 장면 `drawn.y4m`, 고른 이미지도 도형·그라데이션). 테스트용 실존 인물 사진(`face.y4m`)은 이번부터 쓰지 않는다.
- 실기기 확인 필요: Android에서 file_picker 단일 선택 스트림 읽기와 큰 PNG 디코드 속도, iPhone Safari에서 HEIC 대신 JPEG로 넘겨 주는지(사진 앱 선택 시).

- v5(2026-12-22, `feature/photobooth-knit`): 패턴×색 56eb6b6, 종이 스트립·형식 3종·메모·결과 패널 6288253, 8장→4장 고르기 193f761, 화면 다듬기·화면 읽기 누르기 동작 8fc9a41. 전체 flutter test 974개 통과, web release·apk(arm64, 57.7MB) 빌드 성공. 캡처 `scratchpad/v5/`(Chrome 가짜 웹캠 `drawn.y4m`, 폰 390x844·390x664, iPad 세로/가로): 촬영·카운트다운·고르기·크게 보기·결과(스토리, 타탄×네이비 한 줄), 저장 PNG 3종(`save-story/strip/twin.png`), 패턴 견본(`patterns.png`), 합성 견본(`format-*.png`, `story-*.png`).
- 캡처용 임시 진입점 `lib/zz_booth_preview_main.dart`는 커밋하지 않는다(scratchpad에 보관).
- 실기기 확인 필요: 폰에서 8장 원본(각 1~3MB JPEG)을 들고 고르기 썸네일 8장 디코드할 때 메모리·속도, 2400x3600 노르딕 니트 합성 시간(코 약 1.3만 개를 Path 몇 개로 그린다).
- 카메라 없음 경로는 파일당 30MB 상한만 있고 8장 합계 상한은 없다(최악 240MB를 메모리에 읽는다). 필요하면 합계 상한을 둔다(미적용).

## v3 (2026-12-22 추가 요청): 찍은 뒤 배경지 고르기 · 배경지 7종

브랜치 `feature/photobooth-frame-after`. 기능마다 실패 테스트 먼저, 기능마다 커밋.

### Task 10: 흐름 바꾸기(먼저 찍고 결과에서 배경지)
- [x] 진입하면 바로 촬영 화면. 프레임 고르기 단계(`_Stage.frame`, `_FrameOption`)를 없앤다. 타이머는 촬영 화면(폰은 셔터 위, 태블릿은 패널)으로, 문구는 결과 화면에만.
- [x] 촬영 화면 색은 배경지와 상관없는 기본 톤(눈 오는 밤)으로 고정. 미리보기 4:3·cover 그대로.
- [x] 결과 화면 맨 위 도구가 배경지: 가로 스크롤 1:3 썸네일(실제 배경지 그림), 고른 것 테두리 강조와 이름. 고르면 기존 `_recompose`.
- → 확인: 진입 시 셔터·타이머가 보이고 '촬영 시작'이 없다. 결과에서 배경지를 바꾸면 카메라 재시작 없이 같은 원본·스티커·필터·문구로 재합성. 사진 4장 고르기도 같은 결과 화면. 폰·태블릿 크기 넘침 없음.

### Task 11: 배경지 4종 추가
- [x] `XmasFrame`에 눈사람·하트·몽글 친구들·크레용 낙서. 장식은 `frame_themes.dart`에 캔버스로(`frame_decor.dart`가 배경지별로 부른다).
- [x] 치이카와·짱구는 그리지 않는다(남의 캐릭터). 오리지널 동물·손그림 낙서로 대체.
- → 확인: 7종 모두 1200x3600, 문구 띠 바탕과 문구(4.5:1)·날짜(3:1) 대비 검사, 견본 PNG 눈으로 확인.

### Task 12: 스티커 3종 추가
- [x] 눈사람·하트·선물상자 벡터 스티커와 얼굴 자동 배치 규칙.
- → 확인: 라벨 테스트, 합성 픽셀 테스트, 팔레트 넘침 없음.

### Task 13: 마무리
- [x] 설계 문서·진행 메모, 전체 테스트·analyze·web/apk 빌드, 캡처(`scratchpad/v3/`), reviewer 검토 반영.

## v4 (2026-12-22 추가 요청): 내 이미지 스티커·배경지

브랜치 `feature/photobooth-frame-after`에서 이어서. 기능마다 실패 테스트 먼저, 기능마다 커밋. 앱에는 남의 캐릭터를 넣지 않고 사용자가 기기에서 고른 이미지를 그 화면에서만 쓴다(업로드 없음).

### Task 14: 내 이미지 스티커
- [x] `user_images.dart`: `decodeUserImage`(기존 `checkPhoto` 검증 + 긴 변 1024 디코드, GIF 첫 프레임), `UserImageShelf`(최근 8장, 넘치면 쓰지 않는 오래된 것부터 dispose).
- [x] `StickerKind.myImage` + `PlacedSticker.image`. 합성은 이미지를 칸 좌표 상자에 그린다(알파 유지). 실제 합성기는 시작할 때 이미지를 clone해 도중에 원본이 dispose돼도 안전하게.
- [x] 스티커 목록에 "내 이미지"(고르기)와 세션 썸네일. 얼굴 자동 배치는 얼굴 옆(넓은 쪽).
- → 확인: 추가·재합성 후 위치·PNG 픽셀, 투명 알파, 거대 화소·HEIC·비이미지 안내, 취소 무시, 썸네일 상한, 화면 이탈 시 dispose.

### Task 15: 내 이미지 배경지
- [x] `StripStyle.backdrop`: 스트립 전체 cover, 흰 칸 테두리, 하단 반투명 남색 판 위 흰 문구. 장식 없음.
- [x] 배경지 목록 끝 "내 이미지". 이미 고른 이미지가 있으면 누를 때 다시 쓰고, 고른 상태에서 누르면 바꾼다. 다시 찍어도 유지.
- → 확인: 1200x3600, cover 비율, 밝은·어두운 이미지에서 문구 4.5:1·날짜 3:1, 재합성 유지, dispose.

### Task 16: 마무리
- [x] 설계 문서 결정·범위, 진행 메모, 전체 테스트·analyze·web/apk 빌드, 캡처(`scratchpad/v4/`), reviewer 검토 반영.

## v5 (2026-12-22 추가 요청): 니트 디자인 · 8장 중 4장 고르기 · 배경지 패턴×색 · 출력 형식 3종

브랜치 `feature/photobooth-knit`(develop 기준). 기능마다 실패 테스트 먼저, 기능마다 커밋, push하지 않는다. 레퍼런스(남의 제품 화면)는 구성만 참고하고 화면·로고·문구는 베끼지 않는다. 패턴·장식은 모두 캔버스로 그린다.

### Task 17: 배경지 패턴 7종 × 색 5종
- [x] `knit_patterns.dart`: `BoothPattern`(노르딕 니트·도트·캔디 스트라이프·타탄 체크·눈꽃·트리·하트), `BoothPalette`(레드·아이보리·포레스트 그린·네이비·버건디, 바탕/무늬/보조색). 노르딕 니트는 코(V자 두 가닥)를 색별 Path 하나로 모아 그린다. `snowflake`는 여기로 옮긴다.
- → 확인: 패턴×색 35가지가 모두 그려지고 서로 다르다(픽셀), 같은 입력이면 같은 그림.

### Task 18: 종이 스트립 합성 + 출력 형식 3종 + 한 줄 메모
- [x] `StripLayout`은 종이(1080x3480, 4:3 칸 4개 + 문구 띠) 좌표. `StripFormat`: 스토리 1080x1920(가운데 한 장), 한 줄 1200x3600, 두 줄 2400x3600(나란히 두 장, 가운데 자르는 표시). 배경 패턴(또는 내 이미지) 위에 그림자 진 흰 종이.
- [x] `StripStyle`: pattern·palette·format·caption·memo·filter·snowSeed·stickers·backdrop. 메모 기본값은 촬영 날짜. 문구는 기울인 글씨 + 손글씨 밑줄.
- [x] 배경지 7종(XmasFrame)과 `frame_themes.dart`·`frame_decor.dart`를 지운다. 눈 오는 밤→눈꽃×네이비, 산타 레드→레드, 스노우 화이트→아이보리, 하트→하트 패턴으로 흡수. 눈사람·몽글 친구들·크레용 낙서 일러스트는 없앤다.
- [x] `StickerCanvas`는 출력 좌표로 일반화(두 줄이면 두 장 모두 그리고 손은 왼쪽 장에서).
- [x] 결과 화면 도구: 배경지 패턴 → 색 → 출력 형식 → 문구·메모 → 필터·스티커·눈 → 저장/다시 찍기.
- → 확인: 형식별 PNG 크기, 미리보기 비율 = 저장본 비율, 패턴·색·형식·메모 변경 시 재합성(스티커·필터 유지), 문구·메모 4.5:1, gossiplog 3:1 대비.

### Task 19: 8장 촬영 → 4장 고르기
- [x] 셔터 한 번에 8장(n/8). 끝나면 고르기 단계: 탭 순서 = 칸 순서(배지 1~4), 다시 탭하면 해제, 4장 넘게는 안 됨, 4장이면 "완성". 길게 누르거나 확대 버튼으로 크게 보기.
- [x] 결과에서 "사진 다시 고르기" → 편집 유지한 채 원본만 바꿔 재합성(실패하면 되돌림). 스티커는 칸 기준이라 칸 자리에 남는다.
- [x] 카메라 없음: 4~8장 고르기. 4장이면 바로 결과, 5~8장이면 고르기 단계.
- [x] 고르기 썸네일은 줄여서 디코드하고 다시 찍기·화면 이탈 시 이미지 캐시에서 뺀다.
- → 확인: 8장 흐름, 고르기 순서·해제·제한·크게 보기, 다시 고르기 후 편집 유지, 대체 경로 4/5~8/범위 밖.

### Task 20: 니트 톤 화면 (니트 바탕·셔터·결과 패널은 Task 18에서 같이 했고, 여기서는 캡처 보고 다듬기)
- [x] 화면 바탕 아이보리 니트(한 번 녹화한 타일 Picture를 반복), 레드 주 버튼·셔터, 바느질 점선 칩. 결과 화면은 폰 위(미리보기)/아래(패널), 태블릿 좌/우.
- → 확인: 폰 2종·태블릿 6종 넘침 없음, 저장 버튼이 보임.

### Task 21: 마무리
- [x] 설계 문서·진행 메모, 전체 테스트·analyze·web/apk 빌드, 캡처(`scratchpad/v5/`), reviewer 검토 반영.
