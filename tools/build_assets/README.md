# 정복률 에셋 빌드 스크립트

OpenStreetMap 한국 추출본(`south-korea-latest.osm.pbf`)과 행정동 경계(`vuski/admdongkor`)로 읽기 전용 `conquest.db`를 생성한다.

## 입력 데이터

- 대용량 원본 파일은 `tools/build_assets/data/`에 두며 저장소에 커밋하지 않는다.
- 출처와 추출 날짜는 S6 구현 시 이 문서에 함께 기록한다.

## 실행 방법

```bash
cd tools/build_assets
python -m venv .venv
# Windows: .venv\Scripts\activate / macOS·Linux: source .venv/bin/activate
pip install -e . pytest
pytest
python build.py --input-dir data --output ../../app/assets/conquest/conquest.db
```

산출물은 `conquest.db`와 `conquest.version` 두 개다. `conquest.version`에는 `meta.version` 값 한 줄만 적는다. 앱은 이 파일로 새 에셋인지 판단한다(명세 4-3).
