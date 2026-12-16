# 프로젝트 개요

## 무엇을 만드나

FogWalk(안개 탐험 지도)는 지도 전체가 안개로 덮여 있고, 사용자가 실제로 걸은 곳만 안개가 걷히는 앱이다. 걸어서 해금한 칸으로 행정동·시군구별 정복률을 보여 주고, 마음에 든 장소에 보물 핀과 다이어리를 남긴다. 탐험이 끝나면 요약 화면과 공유 카드를 만든다.

- 기간: 2026. 12. 15.~2027. 1. 15. 발표는 1. 18.
- 시연 흐름: 걷기 → 해금 → 핀 → 정복률 → 탐험 기록 공유
- 앱의 핵심 흐름은 서버 없이 동작한다. 서버는 회원 관리와 수동 백업·복원만 맡는다.

## 기술 스택

| 영역 | 기술 |
|---|---|
| Android 앱 | Flutter(Dart), 위치·걸음은 Java 네이티브 플러그인, 지도는 `flutter_naver_map` |
| iOS 앱 | Swift |
| 서버 | Spring Boot, Java 21, Gradle. 개발은 H2, 시연 서버는 PostgreSQL |
| 정복률 에셋 | Python 빌드 스크립트(`h3`, `osmium`, `shapely`)가 `conquest.db`(SQLite)를 만든다 |
| 칸 단위 | H3 res 10(해금), res 9(지나친 칸) |

## 폴더 구조

```
app/                      Flutter 앱 (Dart)
  lib/unlock/             해금 엔진 (순수 Dart, 플랫폼 의존 없음)
  lib/location/           위치·걸음 입력 (네이티브 연결, 데모 재생)
  lib/data/               Drift DB와 저장소 계층
  lib/fog/                안개 렌더러
  lib/conquest/           정복률 계산, 에셋 로더
  lib/pins/               핀
  lib/sessions/           탐험 기록, 요약 화면, 공유 카드
  lib/account/            로그인, 백업·복원
  lib/onboarding/         권한 온보딩
  android/app/src/main/java/.../native/   위치·걸음 플러그인 (Java)
  assets/conquest/        빌드 스크립트 산출물
  assets/demo/            데모 경로 파일
  test/                   Dart 테스트 (test/unlock/traces/는 iOS와 공유)
ios/                      iOS 앱 (Swift)
server/                   Spring Boot (Java)
tools/build_assets/       정복률 에셋 빌드 스크립트 (Python)
spikes/                   1주차 PoC (버리는 코드)
docs/                     팀 문서
```

폴더 골격은 로드맵 S0(담당 B)에서 만든다. 폴더별 담당은 루트 `AGENTS.md`의 표를 본다.

## 기준 문서

설계·로드맵·명세서는 `docs/specs/`에 있고, 노션에도 같은 내용을 둔다. 기능과 형식의 기준은 아래 문서다.

| 문서 | 다루는 것 | 우선순위 |
|---|---|---|
| 설계 `docs/specs/design/2026-12-16 안개 탐험 지도 메인 설계.md` | 왜 이렇게 만드는가 | 1 |
| 명세서 `docs/specs/spec/2026-12-16 안개 탐험 지도 명세서.md` | 무엇을 어떤 값으로 만드는가(API, 백업 형식, DB) | 2 |
| 로드맵 `docs/specs/plan/2026-12-16 구현 로드맵.md` | 순서, 담당, 공통 계약 | 2 |
| 해금 엔진 계획 `docs/specs/plan/2026-12-16 해금 엔진 구현 계획.md` | S2 작업 단계 | 3 |

설계와 명세가 다르면 설계가 우선하고, 발견한 사람이 명세를 고친다.

**노션과 맞추는 규칙:** 저장소의 `docs/specs/`를 PR로 먼저 고치고, 머지한 날 노션에 같은 내용을 옮긴다. 둘이 다르면 저장소가 기준이다.

문서 안의 `design/…`, `plan/…`, `spec/…` 경로는 `docs/specs/` 아래를 가리킨다.

- 노션 「안개 탐험 지도 앱 개발」: https://app.notion.com/p/4389b56b984681f5bf18ede29e4a8de8
- 노션 명세서: https://app.notion.com/p/4389b56b98468137a158c1cb46455fe5
- 서브 계획 문서는 착수 직전에 쓰고 `docs/superpowers/plans/`에 둔다.

## 파트

| 파트 | 맡는 일 |
|---|---|
| A | 안개 렌더링(확대 단계, 지역 밝기), 데모 모드, 예비 시연 영상 |
| B | 저장소 골격, 해금 엔진, 네이티브 플러그인, 앱 통합·전체 흐름 점검, 해금 수치 조정, 발표 자료 |
| C | Flutter 테마, 로컬 DB, 정복률 계산·표시(앱), 핀·다이어리, 권한 온보딩, 최종 회귀 테스트 |
| D | 정복률 빌드 스크립트, 서버(회원·백업), Flutter 백업 연동, 탐험 기록·공유 카드, 시연용 서버 |
| E | 화면 설계·디자인 토큰(공통), iOS 앱 전체 |
