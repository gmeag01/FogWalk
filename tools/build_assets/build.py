"""FogWalk 정복률 에셋(conquest.db) 빌드 스크립트 골격."""

from __future__ import annotations

import argparse
from pathlib import Path


def build_conquest_db(input_dir: Path, output_path: Path) -> Path:
    """입력 데이터에서 conquest.db를 생성하는 진입점 (S6에서 구현)."""
    output_path.parent.mkdir(parents=True, exist_ok=True)
    return output_path


def main(argv: list[str] | None = None) -> int:
    """CLI 인자를 파싱해 빌드를 실행한다."""
    parser = argparse.ArgumentParser(
        description="OSM과 행정동 경계로부터 conquest.db를 생성한다."
    )
    parser.add_argument(
        "--input-dir",
        type=Path,
        default=Path("data"),
        help="OSM 및 행정동 입력 데이터 디렉터리",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("../../app/assets/conquest/conquest.db"),
        help="출력 SQLite 파일 경로",
    )
    args = parser.parse_args(argv)
    build_conquest_db(args.input_dir, args.output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
