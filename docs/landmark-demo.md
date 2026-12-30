# iPhone 잠실 현장 테스트

출발 전에 Debug 빌드를 iPhone에 설치하고 케이블을 분리한 뒤 홈 화면에서 실행한다. 지도 타일은 모바일 데이터가 필요할 수 있다. Apple Vision 사진 비교는 Mac과 서버 연결이 필요 없다.

1. 실시간 GPS 모드에서 탐험을 시작하고 지도 위 랜드마크를 누른다. 위치 제한은 기본으로 켜지며 마지막 설정을 기억한다. 가상 산책은 현장 GPS로 인정하지 않는다.
2. 롯데월드타워, 매직캐슬, 석촌호수 조형물, 잠실역 2번 출구 중 하나를 선택한다. 주황색 블록은 임시 촬영 위치다. 안전한 촬영 장소가 다른 블록이라면 초기 좌표에서 300m 이내일 때 현재 GPS 위치로 조정한다.
3. 롯데월드타워는 앱에 포함된 야경 사진과 첫 촬영부터 비교한다. 나머지 잠실 세 곳은 첫 사진을 기준으로 저장한 뒤 같은 구도로 새로 찍는다. 기준 사진 등록에는 보상이 없다. 전체와 중앙 영역의 특징 거리가 모두 기준 이하면 최초 1회 50 G를 지급한다. 한림대 분수는 내장 사진을 쓰고 하단 영역을 비교한다. 거리 값은 일치 확률이 아니며 판정 기준은 현장 보정 전이다.
4. 재촬영으로 오인식 여부를 확인한다. 보상 초기화는 한림대를 포함한 모든 인증 골드를 회수하고 수령 기록을 지운다. 잔액이 부족하면 취소한다. 촬영 지점과 기준 사진은 유지한다.

잠실 미션, 기준 사진 교체, 위치 제한 해제와 보상 초기화는 개발용이다. 임의의 사진을 기준으로 등록할 수 있으므로 실제 장소의 신원을 보증하지 않는다. 기기 내 기준 사진은 백업에서 제외한다.

# 분수 인증 시연용 API

정식 공통 API와 별개인 개발용 프로필이다. 같은 Wi-Fi의 신뢰하는 기기에서만 사용한다.
서버와 클라이언트 담당자가 인증과 보상 원장을 합의하기 전에는 공개 배포하지 않는다.

- Mac에서 server/.env.example을 server/.env로 복사하고 GEMINI_API_KEY를 넣는다. 이미 설정한 값이 있다면 덮어쓰지 않는다.
- server 폴더에서 ./configure-landmarks.sh 로 로컬 TLS 인증서와 시연용 토큰을 만들고 iOS 로컬 설정을 갱신한다.
- 같은 폴더에서 ./run-landmarks.sh 로 시작한다. JDK 21이 필요하다.
- iPhone은 같은 Wi-Fi에 연결하고 로컬 네트워크 접근을 허용한다. Mac 방화벽에서 Java의 수신 연결이 필요할 수 있다.
- Android는 server/.landmark-local/android.json을 안전하게 전달받아 flutter run --dart-define-from-file=/절대경로/android.json 으로 실행한다. 이 파일은 Git에 올리지 않는다. 앱에 포함된 시연용 토큰은 사용자 인증을 대체하지 못한다.

POST https://<LANDMARK_HOST>:8443/demo/landmarks/hallym.library.fountain/verify
Authorization 헤더에 Bearer <LANDMARK_ACCESS>를 사용하고 image/jpeg 본문으로 EXIF 없는 2 MiB 이하 사진을 보낸다.
성공 응답 예시는 `{"matched":true,"score":0.87}` 이다. 불일치도 200이며 401은 접근 토큰 오류, 400은 잘못된 사진, 429는 요청 제한, 502는 Gemini 처리 실패다.
사진은 서버 메모리에서 처리하고 Google Gemini에 전송한다. 무료 구간에서는 개인정보가 포함된 사진을 전송하지 않는다.
사전 안내와 확인을 거친 후에만 호출한다. 좌표, 계정, 원본 메타데이터는 보내지 않는다.

기준 사진은 서버 프로세스에서 최초 1회 임베딩하고 재사용한다. 유사도는 확률이 아니다.
0.82는 미보정 초기값이다. 다양한 각도와 다른 분수 사진을 비교해 landmark.threshold를 조정한다.
서버는 사진만 판정한다. 사진 위조 방지, GPS 검증 및 계정별 중복 보상 방지는 배포 전 서버에서 추가해야 한다.

Android 연동은 app/lib/landmarks/landmark_client.dart의 LandmarkClient().verifyFountain(jpeg, consent: true)를 호출한다.
사용자가 전송을 허용한 경우에만 true를 넘긴다. 가로 방향을 바로잡은 EXIF 없는 JPEG로 긴 변을 1024px로 맞춘다.
미동의, 네트워크 실패와 인증 실패 시 지급하지 않는다. 앱에서 도보 GPS 블록과 기지급 여부를 별도 확인한다.
iOS Debug 빌드는 랜드마크 화면에서 Gemini 비교를 끌 수 있다. 끄면 기존 Vision 판정을 사용한다.

## Gemini Vision 시연

기존 verify 대신 같은 경로의 verify-vision으로 POST하면 Gemini 3.1 Flash-Lite에 기준 사진과 현장 사진을 함께 보낸다. 인증, 동의, JPEG 규격은 기존과 같다.
응답은 `{"matched":true,"verdict":"MATCH"}` 형태다. DIFFERENT와 UNCERTAIN은 지급하지 않는다. 응답 누락이나 형식 오류는 502로 처리한다.
Android에서는 verifyFountain 호출 시 useVision 인자를 true로 지정한다. iOS는 Apple Vision이 기본이며 시연 서버가 설정된 Debug에서 한림대 분수와 롯데월드타워의 비교 방식을 Gemini Vision으로 변경할 수 있다.
서버 변경 후 터미널에서 기존 프로세스를 Control+C로 종료하고 StartLandmarks.command를 다시 실행한다.


## 롯데월드타워 시연

서버를 다시 시작한 뒤 iOS Debug의 롯데월드타워 화면 상단에서 Gemini Vision 또는 Gemini Embedding을 선택한다. 분수와 동일한 인증 및 입력 규격으로 /demo/landmarks/jamsil.tower/verify-vision 또는 /demo/landmarks/jamsil.tower/verify를 호출한다. 기준 사진은 서버의 landmarks/tower.png이며 앱에 내장한 야경 사진과 동일하다. 기기에서 직접 등록한 다른 세 장소는 Apple Vision만 지원한다.
