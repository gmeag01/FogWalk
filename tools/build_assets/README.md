# 정복률 에셋 빌드 (`tools/build_assets`)

`app/assets/conquest/conquest.db`를 생성하는 Python 스크립트입니다. 상세 구현은 로드맵 S6에서 진행합니다.

## 입력 데이터

- OSM 추출 파일 (`*.osm.pbf`): 다운로드 출처 및 추출 날짜는 S6에서 확정해 기록합니다.
- 행정동 경계 (`admdongkor`): 버전 및 출처는 S6에서 확정해 기록합니다.
