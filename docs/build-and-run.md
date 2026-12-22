# 실행·빌드 명령

폴더 골격(로드맵 S0)이 들어온 뒤에 쓰는 명령이다. 버전이나 명령이 바뀌면 이 문서를 같이 고친다.

## 준비

| 도구 | 버전 |
|---|---|
| Flutter | 팀 전원이 같은 버전. `app/pubspec.yaml`의 `environment`에 고정한 값을 따른다 |
| Java | 21 (Temurin 권장) |
| Python | 3.12 |
| Xcode | iOS 담당(E)의 버전을 따른다 |

## Flutter 앱 (`app/`)

```bash
cd app
flutter pub get
flutter run --flavor demo --dart-define=FLAVOR=demo   # 데모 빌드
flutter run --flavor prod                              # 실제 위치 빌드
flutter test
flutter build apk --flavor demo --debug
```

- flavor는 `prod`, `demo` 두 가지다. Dart 코드에서는 `isDemoBuild`(`app/lib/flavor.dart`)로 구분한다.
- 디버그 빌드는 팀 공용 디버그 keystore(`app/android/keystore/debug-team.jks`)로 서명한다. 팀원 기기마다 서명이 달라 재설치해야 하는 문제를 막기 위해서다.
- 네이버 지도 Client ID는 [secrets.md](secrets.md)의 위치에 넣어야 지도가 뜬다.
- 로그인·백업이 붙을 서버 주소는 빌드할 때 `API_BASE_URL`로 넣는다. 아래 "앱에서 서버에 붙기"를 본다.
- Drift 코드 생성이 필요하면 `dart run build_runner build --delete-conflicting-outputs`를 돌린다.

## 서버 (`server/`)

```bash
cd server
./gradlew bootRun --args='--spring.profiles.active=local'
./gradlew test
curl http://localhost:8080/api/health   # {"status":"ok"}
```

- 개발(`local`)은 H2 메모리 DB를 쓴다. 시연 서버는 PostgreSQL을 쓰고 프로필은 `demo`로 둔다.
- 비밀값은 `src/main/resources/application-local.yml`에 둔다(커밋 금지). 형식은 `application-local.yml.example`을 복사해서 쓴다.

### 앱에서 서버에 붙기

| 앱을 돌리는 곳 | 서버 주소를 넣는 방법 |
|---|---|
| 에뮬레이터 | 넣지 않아도 된다. 기본값 `http://10.0.2.2:8080`이 개발 PC의 8080 포트다 |
| USB로 연결한 기기 | `adb reverse tcp:8080 tcp:8080`을 돌리고 `--dart-define=API_BASE_URL=http://localhost:8080` |
| 밖에서 쓰는 기기 | `--dart-define=API_BASE_URL=https://<서버 주소>` |

`http` 주소는 디버그 빌드에서만 된다. 릴리스·프로필 빌드는 `https`가 아니면 요청을 보내지 않고 연결 실패로 처리한다(명세 NF-6).

## 정복률 에셋 빌드 (`tools/build_assets/`)

```bash
cd tools/build_assets
python -m venv .venv && source .venv/bin/activate
pip install -e .
pip install pytest
pytest
python build.py   # 결과: app/assets/conquest/conquest.db, conquest.version
```

- 입력 데이터(OSM 추출 파일, admdongkor 경계)는 용량이 커서 커밋하지 않는다. 받는 곳과 날짜는 `tools/build_assets/README.md`에 적는다.
- 산출물 `conquest.db`는 커밋한다. 두 앱이 같은 파일을 넣어야 하기 때문이다. `meta` 표의 `version`으로 어떤 입력으로 만들었는지 확인한다.

## iOS 앱 (`ios/`)

Xcode로 연다. 빌드·테스트 방법은 E가 `ios/README.md`에 적는다.
