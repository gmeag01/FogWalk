"""작은 테스트 영역(행정동 두 개)으로 conquest.db를 만들어 표와 개수를 확인한다."""

import json
import sqlite3
from pathlib import Path

import h3.api.basic_int as h3
import osmium
import pytest
from shapely.geometry import box, mapping

import build

# 서울 성수동 근처의 가로 약 880m 사각형 두 개. 서쪽은 A동(구 11200), 동쪽은 B동(구 11215)
WEST = box(127.040, 37.540, 127.050, 37.548)
EAST = box(127.050, 37.540, 127.060, 37.548)


def write_geojson(path: Path) -> None:
    feats = [
        {
            "type": "Feature",
            "properties": {
                "adm_nm": f"서울특별시 {sggnm} {name}",
                "adm_cd2": code,
                "sgg": sgg,
                "sggnm": sggnm,
                "sido": "11",
                "sidonm": "서울특별시",
            },
            "geometry": mapping(geom),
        }
        for code, name, sgg, sggnm, geom in [
            ("1120000100", "A동", "11200", "성동구", WEST),
            ("1121500100", "B동", "11215", "광진구", EAST),
        ]
    ]
    path.write_text(json.dumps({"type": "FeatureCollection", "features": feats}))


def write_pbf(path: Path) -> None:
    """A동을 가로지르는 인도 하나, B동 안의 군사 구역 하나, 군사 구역 안의 인도 하나."""
    header = osmium.io.Header()
    header.set("osmosis_replication_timestamp", "2026-12-16T20:21:00Z")
    nodes = {
        1: (127.041, 37.544),
        2: (127.049, 37.544),
        # 군사 구역 꼭짓점
        3: (127.052, 37.541),
        4: (127.058, 37.541),
        5: (127.058, 37.547),
        6: (127.052, 37.547),
        # 군사 구역 안의 인도
        7: (127.053, 37.544),
        8: (127.057, 37.544),
    }
    with osmium.SimpleWriter(str(path), 4096 * 1024, header) as w:
        for nid, (lon, lat) in nodes.items():
            w.add_node(osmium.osm.mutable.Node(id=nid, location=(lon, lat)))
        w.add_way(
            osmium.osm.mutable.Way(id=10, nodes=[1, 2], tags={"highway": "footway"})
        )
        w.add_way(
            osmium.osm.mutable.Way(
                id=11, nodes=[3, 4, 5, 6, 3], tags={"landuse": "military"}
            )
        )
        w.add_way(
            osmium.osm.mutable.Way(id=12, nodes=[7, 8], tags={"highway": "footway"})
        )


@pytest.fixture
def built(tmp_path: Path):
    data = tmp_path / "data"
    data.mkdir()
    write_geojson(data / "HangJeongDong_ver20261001.geojson")
    write_pbf(data / "test.osm.pbf")
    out = tmp_path / "assets" / "conquest.db"
    stats = build.build_conquest_db(data, out)
    db = sqlite3.connect(out)
    yield out, stats, db
    db.close()


def test_meta_and_version_file(built) -> None:
    out, stats, db = built
    meta = dict(db.execute("SELECT key, value FROM meta"))
    assert meta["version"] == "20261001+2026-12-16"
    assert meta["schema"] == "1" and meta["h3_version"] == "4"
    assert "OpenStreetMap" in meta["attribution"]
    assert (out.parent / "conquest.version").read_text() == meta["version"]
    assert stats["version"] == meta["version"]


def test_dongs_and_regions(built) -> None:
    _, stats, db = built
    dongs = {r[0]: r[1:] for r in db.execute("SELECT * FROM dong")}
    assert set(dongs) == {"1120000100", "1121500100"}
    name, sgg, sido, reach_a, _ = dongs["1120000100"]
    assert (name, sgg, sido) == ("A동", "11200", "11")
    # 인도가 지나가는 칸만 갈 수 있다. 880m 직선이면 칸 10~25개
    assert 10 <= reach_a <= 25
    # B동의 인도는 군사 구역 안이라 빠진다
    assert dongs["1121500100"][3] == 0
    assert stats["reachable"] == reach_a

    regions = {r[0]: r[1:4] for r in db.execute("SELECT * FROM region")}
    assert regions == {
        "11": ("sido", "서울특별시", reach_a),
        "11200": ("sigungu", "성동구", reach_a),
        "11215": ("sigungu", "광진구", 0),
    }


def test_cells_match_app_lookup(built) -> None:
    """앱 판정 순서(명세 4-3)로 읽어도 빌드 때 계산한 값과 같아야 한다."""
    _, _, db = built
    on_road = h3.latlng_to_cell(37.544, 127.045, 10)
    off_road = h3.latlng_to_cell(37.547, 127.045, 10)
    assert not build.is_excluded(db, on_road)
    assert build.is_excluded(db, off_road)

    parent = h3.cell_to_parent(on_road, 7)
    codes = {r[0] for r in db.execute(
        "SELECT dong_code FROM dong_candidate WHERE cell_res7 = ?", (parent,)
    )}  # fmt: skip
    assert "1120000100" in codes


def test_compact_expands_coarse_cells_to_res5() -> None:
    res4 = h3.latlng_to_cell(37.5, 127.0, 4)
    cells = set(h3.cell_to_children(res4, 10))
    out = build.compact_excluded(cells)
    assert len(out) == 7 and all(h3.get_resolution(c) == 5 for c in out)


def test_missing_inputs_fails(tmp_path: Path) -> None:
    with pytest.raises(SystemExit):
        build.build_conquest_db(tmp_path, tmp_path / "conquest.db")
