# Android 백그라운드 패시브 감지기 기술 결정 (B파트 작업 4)

- 작성일: 2026-12-28
- 관련 규격: `docs/specs/spec/2026-12-16 안개 탐험 지도 명세서.md` (`EXP-1`), `docs/proposals/2026-12-23 평소-탐험 분리 및 로컬 동기 강화 기획안.md` (7장 1번)

---

## 1. 삼성 절전 상태에서 `ACTIVITY_RECOGNITION` + 저전력 위치 지연 특성

1. **삼성 One UI 절전(App Standby / 잠자기·초절전 앱) 영향**
   - 앱이 백그라운드에 머무는 동안 사용자가 화면을 끄고 이동하면 Android Doze 및 삼성 Freecess가 백그라운드 스레드·Dart Isolate·주기 워커 실행을 제한한다.
   - 앱이 "잠자기(Sleeping)" 상태로 분류되면 일반 포그라운드 콜백이나 `WorkManager` 주기 작업은 **15~30분 이상 지연**되거나 배치가 몰려 5분 체류·3분 도보 조건의 실시간 감지 정확도가 크게 떨어진다.
   - 반면 Google Play Services(GMS)가 관리하는 **`PendingIntent` 기반 위치/활동 업데이트**는 시스템 레벨에서 이벤트를 수신한 뒤 필요 시 브로드캐스트로 앱 프로세스를 깨워 전달하므로 지연 폭이 상대적으로 작다.
2. **배터리 최적화 예외(`ONB-3`)와의 연계**
   - 삼성 기기에서는 기존 `ONB-3`("배터리 사용량 최적화 제외") 안내를 통해 사용자가 예외를 허용하도록 유도하며, 예외 미적용 상태에서도 크래시 없이 저전력 동작만 유지하도록 설계한다.

---

## 2. 프로세스 사망 시 복구 방식 비교 (`WorkManager` vs `FusedLocation PendingIntent`)

| 비교 항목 | `WorkManager` (`PeriodicWorkRequest`) | `FusedLocation PendingIntent` + `ActivityRecognition PendingIntent` (**채택**) |
|---|---|---|
| **최소 주기 / 실시간성** | 최소 15분 주기(OS 제약). "미방문 동네 5분 체류" 및 "미해금 안개 위 3분 도보" 실시간 판정 불가 | `PRIORITY_BALANCED_POWER_ACCURACY` (60초 간격, 최소 30초, 최소 이동 30m)로 실시간에 근접한 감지 가능 |
| **프로세스 사망 시 복구** | 다음 주기(15분~수십 분)까지 깨어나지 못함 | GMS가 `PendingIntent`로 `PassiveUpdateReceiver`를 직접 깨워(Wake-up) 즉시 처리·알림 복구 |
| **배터리 소모** | 워커 기동마다 위치 1회 재요청 필요 | 이동 거리가 `30m` 미만이면 위치 콜백이 발생하지 않아 정지 시 배터리 소모 극소 |
| **상태 유지** | `SharedPreferences`에 상태 저장 필요 | 동일하게 `SharedPreferences`에 체류 시작 시각·도보 시작 시각·쿨다운 만료 시각·미전달 발견 스팟을 영속 저장 |

### 최종 선택: **`FusedLocation PendingIntent` + `ActivityRecognition PendingIntent` (`BroadcastReceiver`) + `SharedPreferences` 영속화**
1. 기존 고정밀 포그라운드 서비스(`LocationForegroundService`)는 `탐험 ON` 시에만 그대로 사용한다.
2. 패시브 모드(디폴트)에서는 `PassiveLocationMonitor`가 `PRIORITY_BALANCED_POWER_ACCURACY` 기반 `PendingIntent`와 `ActivityRecognition` `PendingIntent`를 등록한다.
3. 프로세스가 살아 있을 때는 `FogLocationChannelHandler`를 통해 Flutter `PassiveExplorationMonitor`가 `conquest.db`·`visited_cell` 기준으로 정확하게 5분 체류·3분 미해금 도보를 판정한다.
4. 프로세스가 죽었을 때는 `PassiveUpdateReceiver`가 깨어나 `SharedPreferences`에 저장된 방문 동네 목록·체류/도보 타이머·쿨다운(동네 첫 방문 1회 / 도보 유도 3시간)으로 폴백 판정하고, 조건 충족 시 즉시 알림을 띄우며 발견 스팟을 영속 큐에 저장해 다음 앱 실행 시 지도에 반영한다.
5. 사용자가 패시브 알림을 무시하더라도 **고정밀 `LocationForegroundService`로 자동 전환하지 않고 저전력 패시브 상태를 유지**한다.
