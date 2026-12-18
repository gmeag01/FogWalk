# 정복률 에셋 빌드 스크립트

행정동 경계와 OpenStreetMap 한국 추출본으로 읽기 전용 `conquest.db`를 만든다. 표 구조는 명세서 4-3을 따르고, 같은 폴더에 `meta.version`과 같은 값을 담은 `conquest.version`도 만든다. 앱은 이 파일로 새 에셋인지 확인한다.

## 입력 데이터

`tools/build_assets/data/`에 두 파일을 하나씩 둔다. 용량이 커서 커밋하지 않는다.

| 파일 | 받는 곳 | 비고 |
|---|---|---|
| `HangJeongDong_ver<날짜>.geojson` | [vuski/admdongkor](https://github.com/vuski/admdongkor)의 `ver<날짜>/` 폴더 | 파일 이름의 날짜가 `meta.version` 앞부분이 된다 |
| `south-korea-latest.osm.pbf` | [Geofabrik 한국 추출본](https://download.geofabrik.de/asia/south-korea.html) | 헤더의 추출 날짜가 `meta.version` 뒷부분이 된다 |

클라우드 환경에서는 Geofabrik 연결이 끊긴다. 개인 PC에서 받아 `data/`에 둔다.

## 실행

```bash
cd tools/build_assets
python -m venv .venv
# Windows: .venv\Scripts\activate / macOS·Linux: source .venv/bin/activate
pip install -e . pytest ruff
pytest
python build.py   # 기본값: --input-dir data --output ../../app/assets/conquest/conquest.db
```

pbf 헤더에 추출 날짜가 없으면 `--osm-date 2026-12-16`처럼 직접 준다. 전국 빌드는 4코어 PC에서 몇 분 걸린다.

## 판정 기준

PoC 6·7(`spikes/d_conquest/README.md`) 결과를 그대로 옮겼다.

| 항목 | 값 |
|---|---|
| 칸 | H3 res 10. 중심이 행정동 경계 안에 있는 칸만 센다. 경계가 겹치면 파일에서 먼저 나온 동에 넣는다 |
| 갈 수 있는 칸 | 걸을 수 있는 길이 지나가는 칸, 주거·상업·공원 구역 안의 칸, 건물이 있는 칸 |
| 제외 칸 | 군사 구역·물 안의 칸과 위 조건에 하나도 해당하지 않는 칸 |
| 경계 단순화 | 0.0001°(약 10m). 동과 시·군·구, 시·도 경계에 똑같이 쓴다 |
| `dong_candidate` | 경계 도형이 아니라 실제 칸의 res 7 부모로 만든다 |
| `excluded_cell` | 제외 칸을 압축하고, res 5보다 굵은 칸은 res 5로 풀어 넣는다 |

건물이 있는 칸을 갈 수 있는 칸에 넣은 것은 PoC 7의 제안이다. 큰길에서 집으로 들어가는 진입로가 OSM에 없어도 그 집 칸이 분모에서 빠지지 않는다.

## 지금 들어 있는 에셋

`app/assets/conquest/conquest.db`는 2026. 12. 18.에 아래 입력으로 만들었다. 4코어 클라우드에서 3분 걸렸다.

| 항목 | 값 |
|---|---|
| `meta.version` | `20261001+2026-12-16` (admdongkor ver20261001, Geofabrik 2026-12-16 추출본) |
| 행정동 | 3,559개 |
| 행정동 안 res 10 칸 | 9,374,492개 |
| 갈 수 있는 칸 | 3,234,320개 (34.5%) |
| `dong_candidate` | 53,917행 |
| `excluded_cell` | 2,837,460행 |
| `region` | 272행 (시·군·구 256, 시·도 16. 이 판에서는 광주와 전남이 전남광주통합특별시 하나다) |
| 파일 크기 | 53.1MB (gzip 14.5MB) |

크기의 대부분(40.0MB)은 `excluded_cell`이다. PoC 7에서 제안한 res 7 비트맵 형식으로 바꾸면 이 부분이 1.8MB로 준다. 명세서 4-3을 바꾸는 일이라 C·E와 합의한 뒤 바꾼다.
