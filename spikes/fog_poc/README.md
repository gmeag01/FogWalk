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

## Go/No-Go 검증 체크리스트 (설계 5-11)

| # | 항목 | 앱 내 확인 방법 | 통과 여부 | 메모 |
|---|---|---|---|---|
| 1 | 네이버 + ③ 렌더링 | `[1,000칸 (#1)]` 누르고 Z11~17 확대/축소·이동 시 안개 어긋남·끊김·병합 ms 확인 | [ ] | |
| 2 | 구멍 방향 | 구멍이 제대로 뚫리는지 확인 (안 뚫리면 `[구멍반전(#2)]` 토글로 방향 검증) | [ ] | |
| 3 | 네이버 커스텀 스타일 | `[스타일(#3)]`에서 Style ID 또는 `Navi 야간 토글` 테스트 | [ ] | |
| 8 | 안개 `globalZIndex` | `z(#8): 0/1/5/10/20` 바꿔가며 안개 속 지명·아이콘 가림 및 핀(`z=50`) 노출 확인 | [ ] | |
| 9 | 안개 위 탭 동작 | 안개 위 길게 누르기(`onMapLongTapped`) + 구멍 안 심볼 탭(`onSymbolTapped`) 로그 확인 | [ ] | |
| 10 | 도넛 모양 렌더링 | `[도넛+섬 (#10)]` 눌러 외곽 구멍·미방문 빈틈·내부 해금 섬 렌더링 확인 | [ ] | |
