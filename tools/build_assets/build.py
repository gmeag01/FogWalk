"""정복률 에셋(conquest.db) 빌드 스크립트 뼈대."""

from __future__ import annotations

import argparse
from pathlib import Path


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    """명령줄 인자를 파싱한다."""
    parser = argparse.ArgumentParser(description="conquest.db 정복률 에셋 빌드")
    parser.add_argument("--osm", type=Path, help="OSM 추출 파일 경로(.osm.pbf)")
    parser.add_argument("--boundary", type=Path, help="admdongkor 경계 파일 경로")
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("../../app/assets/conquest/conquest.db"),
        help="출력 SQLite 파일 경로",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    """빌드 스크립트 진입점."""
    _args = parse_args(argv)
    # shortcut: S6에서 행정동 경계 및 갈 수 있는 칸 생성 로직을 구현한다
    print("build_assets skeleton: S6에서 구현 예정")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
