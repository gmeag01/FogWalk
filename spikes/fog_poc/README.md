# A파트 1주차 PoC: 네이버 지도 역안개 렌더링 (`spikes/fog_poc`)

설계 5-11의 **1·2·3·8·9·10번** 항목을 Galaxy S25 Edge 실기기에서 검증하기 위한 독립 PoC 앱입니다. (`app/` 본 코드에서는 이 폴더를 import하지 않습니다.)

## S25 Edge 실기기 실행 방법

1. 네이버 클라우드 플랫폼 콘솔(Maps Application)에 아래 패키지명을 등록하고 **Client ID**를 발급받습니다.
   - `kr.fogexplorer.app.demo` (PoC & demo 빌드용)
   - `kr.fogexplorer.app` (prod 빌드용)
2. `app/android/local.properties` (또는 `spikes/fog_poc/android/local.properties`)에 아래 한 줄을 추가합니다. *(git에 커밋되지 않음)*
   ```properties
   NAVER_MAP_CLIENT_ID=발급받은_클라이언트_ID
   ```
3. Galaxy S25 Edge를 USB 디버깅으로 연결한 뒤 아래 명령으로 실행합니다.
   ```bash
   cd spikes/fog_poc
   flutter run
   ```

## Go/No-Go 검증 체크리스트 (설계 5-11, Galaxy S25 Edge SM_S937N 실측)

| # | 항목 | 앱 내 확인 방법 | 통과 여부 | 메모 |
|---|---|---|---|---|
| 1 | 네이버 + ③ 렌더링 | `[1,000칸 (#1)]` 누르고 Z11~17 확대/축소·이동 시 안개 어긋나지 않음·끊김·병합 ms 확인 | `[x]` 통과 (Go) | 1,000칸 병합 약 `42.8ms`(Isolate `compute()`). `NPolygonOverlay.setHoles` 인플레이스 갱신 + `ValueNotifier` 리빌드 격리로 이동 및 빠른 연타 해금 플리커링 제거(300ms 카메라 정지 디바운스 정상 동작). Fold 7 펼친 화면은 C파트 PoC 4와 합동 확인 예정 |
| 2 | 구멍 방향 | 구멍이 제대로 뚫리는지 확인 (`[구멍반전(#2)]` 토글로 방향 검증) | `[x]` 통과 (Go) | 한반도 외곽 CW + 구멍 CCW 정상 뚫림. 지나친 칸(`해금 ∪ 지나친` 합집합 구멍 + 반투명 덮개 + `1.2px` 민트 테두리) 3단계 구분 확인 |
| 3 | 네이버 커스텀 스타일 | `[스타일(#3)]`에서 Style ID 또는 `Navi 야간 토글` 테스트 | `[ ]` 미적용 (기본 지도 + 안개 색 대안 확인) | 별도 커스텀 Style ID 없이 기본 지도 + 반투명 안개(실시간 슬라이더 `30~98%`)만으로 실사용 가능 확인. 필요 시 콘솔 Style ID 추가 검증 |
| 8 | 안개 `globalZIndex` | `z(#8): 0/1/5/10/20` 바꿔가며 안개 속 지명·아이콘 가림 및 핀(`z=50`) 노출 확인 | `[x]` 통과 (Go, 농도 합의 필요) | `z=5`에서 안개가 지도 지명/아이콘 위에 그려지고 핀(`z=50`)은 안개 위에 노출됨. 단, 가독성 선호 농도(`40~45%`)에서는 아래 지명이 비치므로 회의에서 "반투명 가독성(`40~45%`) vs 지명 완전 가림(`85~93%`)" 컨셉 확정 필요 |
| 9 | 안개 위 탭 동작 | 안개 위 길게 누르기(`onMapLongTapped`) + 구멍 안 심볼 탭(`onSymbolTapped`) 로그 확인 | `[x]` 통과 (Go) | `onMapLongTapped`(롱탭 핀) 및 `onSymbolTapped`(네이버 지도 POI 심볼 탭) 정상 인식 확인 |
| 10 | 도넛 모양 렌더링 | `[도넛+섬 (#10)]` 눌러 외곽 구멍·미방문 빈틈·내부 해금 섬 렌더링 확인 | `[x]` 통과 (Go) | 외곽 구멍 + 내부 미방문 빈틈(`voidPolygons`) + 내부 해금 섬(`islandHoles`) 깨짐 없이 렌더링 확인 |

## 핵심 기술 검증 결과 (S5 본 개발 반영 사항)

1. **`flutter_naver_map: 1.4.4` 인플레이스 갱신 필수**: `deleteOverlay` → `addOverlayAll`(또는 같은 ID 재등록) 시 네이티브 `OverlayController.kt`가 `overlay.map = null`을 호출해 플리커링이 발생한다. 본 구현(`app/lib/fog/`)에서는 기존 `NPolygonOverlay` 인스턴스에 **`setHoles` / `setCoords` / `setColor` 인플레이스 갱신**과 **동일 시그니처 스킵**을 필수로 적용한다.
2. **고빈도 상태 위젯 격리**: `nowCameraPositionStream` 등 고빈도 스트림은 `ValueNotifier`로 격리해 `NaverMap` 위젯 리빌드를 차단한다.
3. **지나친 칸 구멍 분리**: 지나친 칸(`passed_cell`)은 `해금 ∪ 지나친` 합집합으로 검은 안개 구멍을 먼저 뚫은 뒤 반투명 폴리곤을 올려야 미탐험·지나친·해금 3단계가 구분된다.
