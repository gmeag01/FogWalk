# FogWalk 작업 규칙

FogWalk(안개 탐험 지도)는 걸은 곳의 안개가 걷히는 지도 앱이다. 5명이 2026. 12. 15.~2027. 1. 15.에 만들고 1. 18.에 시연한다.
이 파일은 사람과 AI 에이전트가 함께 지키는 핵심 규칙만 담는다. 자세한 내용은 아래 `docs/` 문서를 본다.

| 문서 | 내용 |
|---|---|
| [docs/overview.md](docs/overview.md) | 프로젝트 개요, 폴더 구조, 기준 문서 위치 |
| [docs/git-workflow.md](docs/git-workflow.md) | 브랜치·커밋·PR 규칙 자세히 |
| [docs/build-and-run.md](docs/build-and-run.md) | 실행·빌드 명령 |
| [docs/code-style.md](docs/code-style.md) | 코드 스타일, 의존성 추가 규칙 |
| [docs/contracts.md](docs/contracts.md) | 공통 계약(API·백업 형식·DB 스키마)과 바꾸는 절차 |
| [docs/testing.md](docs/testing.md) | 테스트 기준 |
| [docs/secrets.md](docs/secrets.md) | 비밀값 두는 곳 |
| [docs/notion-tasks.md](docs/notion-tasks.md) | 노션 작업 상태 갱신 |

## 저장소 구조와 담당

모노레포다. 폴더마다 담당 파트가 있고, 남의 폴더를 고칠 때는 PR에 그 담당자를 리뷰어로 넣는다.

| 폴더 | 내용 | 담당 |
|---|---|---|
| `app/` | Flutter 앱(Android). 골격과 통합 | B |
| `app/lib/unlock/`, `app/test/unlock/` | 해금 엔진, 골든 테스트 | B |
| `app/lib/location/`, `app/android/app/src/main/java/**/native/` | 위치·걸음 입력, 네이티브 플러그인(Java) | B |
| `app/lib/fog/` | 안개 렌더러 | A |
| `app/assets/demo/`, 데모 재생 코드 | 데모 모드 | A |
| `app/lib/data/`, `app/lib/pins/`, `app/lib/conquest/`, `app/lib/onboarding/` | 로컬 DB, 핀·다이어리, 정복률 표시, 권한 온보딩 | C |
| `app/lib/account/`, `app/lib/sessions/` | 로그인·백업 연동, 탐험 기록·공유 카드 | D |
| `app/assets/conquest/` | 정복률 에셋(`conquest.db`, 빌드 산출물) | D |
| `server/` | Spring Boot 서버(회원·백업) | D |
| `tools/build_assets/` | 정복률 에셋 빌드 스크립트(Python) | D |
| `ios/` | iOS 앱(Swift) | E |
| `spikes/` | 1주차 PoC. 버리는 코드이며 본 코드에서 참조하지 않는다 | 각 PoC 담당 |
| `docs/` | 팀 문서 | 전원 |

담당은 `docs/specs/plan/2026-12-16 구현 로드맵.md` 2장(역할 분담)을 따른다. 바뀌면 이 표와 `.github/CODEOWNERS`를 같이 고친다.

## 브랜치

- 기본 브랜치는 `main` 하나다. `develop`이나 `release` 브랜치는 두지 않는다.
- 작업은 항상 최신 `main`에서 브랜치를 따서 한다.
- 이름은 `<종류>/<파트>-<설명>` 형식이다. 설명은 영어 소문자와 하이픈으로 쓴다.
  - 예: `feat/d-backup-api`, `fix/a-fog-flicker`, `chore/b-s0-skeleton`
- 종류: `feat`(기능), `fix`(버그), `refactor`, `test`, `docs`, `chore`(설정·빌드·의존성)
- 파트: `a`~`e`. 여러 파트가 함께 하는 일은 `team`
- 브랜치는 2~3일 안에 PR로 합친다. 길어지면 작게 나눠 먼저 합친다.

## 커밋

- 형식: `<종류>(<파트>): <요약>`
  - 예: `feat(d): 백업 업로드 API 추가`, `fix(a): 확대 단계 바뀔 때 안개 깜빡임 수정`
- 요약은 한국어로, 무엇을 했는지 한 줄(50자 안팎)로 쓴다. 마침표는 찍지 않는다.
- 한 커밋에는 한 가지 변경만 담는다. 포맷 정리와 기능 변경을 섞지 않는다.

## PR

- `.github/pull_request_template.md` 양식을 채운다. 제목은 커밋 형식과 같다.
- 승인 1명이 있어야 머지된다. 자기 PR은 자기가 승인할 수 없다.
- 머지 방식은 Squash merge만 쓴다. 머지된 브랜치는 자동으로 지워진다.
- 머지 버튼은 사람이 누른다. 에이전트는 PR을 열고 고치기까지만 하고 머지하지 않는다.
- 리뷰 대화는 모두 해결(Resolve)해야 머지된다.
- 공통 계약 파일을 바꾸는 PR은 관련 담당자 모두를 리뷰어로 넣는다(아래 "공통 계약" 참고).

## 테스트 명령

바꾼 영역의 테스트를 PR 전에 돌리고, 결과를 PR 본문에 적는다. CI도 바뀐 영역만 돌린다. 테스트 명령은 이 표 한 곳에서 관리하고, 무엇을 테스트할지는 [docs/testing.md](docs/testing.md)를 본다.

| 영역 | 명령 |
|---|---|
| `app/` | `cd app && dart format --output=none --set-exit-if-changed . && flutter analyze && flutter test` |
| `app/` 빌드 확인 | `cd app && flutter build apk --flavor demo --debug` |
| `server/` | `cd server && ./gradlew test` |
| `tools/build_assets/` | `cd tools/build_assets && ruff format --check . && ruff check . && pytest` |
| `ios/` | Xcode에서 XCTest 실행 |

## 공통 계약

다른 파트나 iOS 앱과 주고받는 이름과 형식은 명세서가 기준이다. 코드가 명세와 다르면 코드를 고친다.
명세서·설계·로드맵은 `docs/specs/`에 있다. 노션에도 같은 내용이 있지만, 둘이 다르면 저장소 쪽이 기준이다.

- 서버 API(명세서 7장), 백업 파일 형식 v1(명세서 8장), 서버 테이블(6-1), 로컬 DB 테이블(4-2), `conquest.db` 스키마(4-3)
- `TraceEvent` JSONL, `UnlockEvent`, 플랫폼 채널 이름(로드맵 5장)
- 골든 테스트 기록 `app/test/unlock/traces/` (iOS와 공유)

계약을 바꿀 때는 명세서를 먼저 고치고, 담당자에게 알린 뒤 코드를 바꾼다. 절차는 [docs/contracts.md](docs/contracts.md)를 본다.

## 하지 말 것

- 비밀값(API 키, JWT 시크릿, DB 비밀번호, 네이버 지도 Client Secret)을 커밋하지 않는다. 이 저장소는 public이다. 값은 [docs/secrets.md](docs/secrets.md)의 위치에 둔다.
- 릴리스 keystore를 커밋하지 않는다. 팀 공용 디버그 keystore(`app/android/keystore/debug-team.jks`)만 올린다.
- `main`에 직접 push하지 않는다. `main`과 다른 사람 브랜치에는 force push하지 않는다. 자기 브랜치를 rebase한 뒤에는 `git push --force-with-lease`만 쓴다.
- 공통 계약 파일을 담당자와 합의 없이 바꾸지 않는다.
- 테스트를 건너뛰거나 지워서 CI를 통과시키지 않는다.
- 의존성 버전을 `^`나 `latest`로 두지 않는다. 추가 규칙은 [docs/code-style.md](docs/code-style.md)를 본다.
- `spikes/`의 코드를 본 코드에서 import하지 않는다.

## 작업을 마치면

노션 「안개 탐험 지도 앱 개발」의 작업 일정 데이터베이스에서 해당 작업의 상태를 바꾼다(시작 전 → 진행 중 → 리뷰 중 → 완료). 자세한 기준은 [docs/notion-tasks.md](docs/notion-tasks.md)에 있다.
