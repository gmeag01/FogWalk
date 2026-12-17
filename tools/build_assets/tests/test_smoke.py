"""정복률 에셋 빌드 스크립트 기본 동작 테스트."""

import build


def test_build_module_has_main() -> None:
    """빌드 스크립트 진입점이 호출 가능한지 확인한다."""
    assert callable(build.main)


def test_parse_args_accepts_paths() -> None:
    """입력/출력 경로 인자를 파싱하는지 확인한다."""
    args = build.parse_args(["--osm", "in.osm.pbf", "--boundary", "dong.geojson", "--output", "out.db"])
    assert str(args.osm) == "in.osm.pbf"
    assert str(args.boundary) == "dong.geojson"
    assert str(args.output) == "out.db"
