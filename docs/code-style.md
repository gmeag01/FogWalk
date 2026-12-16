# 코드 스타일과 의존성

## 공통

- 들여쓰기, 줄바꿈은 각 언어의 기본 포맷터 결과를 따른다. 포맷터를 돌린 결과만 커밋한다.
- 이름은 영어로 짓고, 주석과 문서는 한국어로 쓴다.
- 해금 수치처럼 조정할 값은 코드에 흩뿌리지 않는다. 해금 수치는 `UnlockRules` 한 곳에 모은다.
- 명세서의 이름(테이블, 열, API 경로, JSON 필드)은 그대로 쓴다. 다른 이름으로 바꾸고 싶으면 명세서부터 고친다.

## Dart (`app/`)

- `dart format .`과 `flutter analyze`가 경고 없이 통과해야 한다. 린트 규칙은 `app/analysis_options.yaml`(`flutter_lints` 기본)을 따른다.
- `lib/unlock/`은 순수 Dart로 둔다. Flutter나 플랫폼 패키지를 import하지 않는다. iOS로 포팅할 때와 테스트할 때 이 경계가 필요하다.
- 기능 폴더(`lib/fog/`, `lib/pins/` 등)끼리는 공개한 클래스만 쓴다. 다른 폴더의 내부 구현을 직접 고치지 않는다.

## Java

- 서버(`server/`)와 Android 네이티브 플러그인 모두 Google Java Style을 기준으로 한다.
- 서버 패키지는 기능별로 나눈다: `auth`, `user`, `backup`, `common`
- 서버 오류 응답은 명세서 7-2의 `{ "code", "message" }` 모양을 따른다. 컨트롤러에서 예외를 직접 잡지 말고 공통 예외 처리기로 보낸다.

## Python (`tools/build_assets/`)

- `ruff format`과 `ruff check`를 통과해야 한다.
- 입력 경로와 출력 경로는 인자로 받는다. 개인 PC 경로를 코드에 넣지 않는다.

## Swift (`ios/`)

- Xcode 기본 들여쓰기와 Swift API Design Guidelines를 따른다. 자세한 규칙은 E가 정한다.

## 의존성 추가 규칙

1. 추가하기 전에 이미 있는 패키지로 해결할 수 없는지 본다.
2. 버전은 정확히 고정한다. `^1.2.0`, `latest`, `+`는 쓰지 않는다.
   - Dart: `flutter_naver_map: 1.4.4`
   - Gradle: `implementation 'io.jsonwebtoken:jjwt-api:0.12.6'`처럼 버전을 적는다.
   - Python: `pyproject.toml`에 `h3>=4`처럼 하한을 두되, 빌드 결과가 바뀌면 정확한 버전으로 고정한다.
3. 라이선스를 확인한다. 무료로 쓸 수 있고 배포 조건이 문제없어야 한다.
4. 의존성만 바꾸는 PR을 따로 연다. 제목은 `chore(<파트>): <패키지> <버전> 추가`
5. `app/pubspec.yaml`을 바꾸면 B(앱 통합 담당)를 리뷰어로 넣는다. 여러 사람이 동시에 고치면 충돌이 잦은 파일이다.
6. `pubspec.lock`, `gradle` wrapper 파일은 커밋한다.

drift, share_plus, flutter_secure_storage, H3 패키지는 1주차 PoC에서 빌드 호환을 확인한 뒤 고정한다(로드맵 S0 2단계).
