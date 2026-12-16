"""S0 빌드 스크립트 골격 스모크 테스트."""

from pathlib import Path

import build


def test_build_module_imports(tmp_path: Path) -> None:
    """build 모듈의 진입점이 예외 없이 호출되는지 확인한다."""
    out = build.build_conquest_db(tmp_path / "in", tmp_path / "out" / "conquest.db")
    assert out.parent.exists()
