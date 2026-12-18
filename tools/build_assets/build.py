"""정복률 에셋(conquest.db) 빌드 스크립트.

명세서 4-3 형식의 읽기 전용 SQLite를 만든다. 입력은 admdongkor 행정동 경계(GeoJSON)와
OSM 한국 추출본(.osm.pbf)이고, 판정 기준과 수치는 PoC 6·7(spikes/d_conquest/) 결과를 따른다.
"""

from __future__ import annotations

import argparse
import itertools
import json
import math
import re
import sqlite3
from collections import defaultdict
from pathlib import Path

import h3.api.basic_int as h3
import osmium
import shapely
from shapely.geometry import shape

RES = 10
CANDIDATE_RES = 7
MIN_EXCLUDED_RES = 5
SIMPLIFY_DEG = 0.0001  # 약 10m. PoC 6에서 용량 60%, 원본과 답이 다른 칸 0.05%
STEP_M = 20  # 길을 칸으로 바꿀 때 점 간격. 칸 변(한국 위도에서 약 63m)보다 충분히 짧게
SCHEMA_VERSION = "1"
ATTRIBUTION = "© OpenStreetMap contributors (ODbL), admdongkor (CC BY 4.0)"

# 설계 5-6 목록에 국내 큰길(대부분 인도가 있음)을 더했다. PoC 7 참고
WALKABLE = {
    "footway", "path", "pedestrian", "residential", "living_street", "service",
    "track", "steps", "unclassified", "tertiary", "secondary", "primary",
    "cycleway", "corridor", "tertiary_link", "secondary_link", "primary_link",
}  # fmt: skip
INCLUDE_LANDUSE = {"residential", "commercial", "retail"}


def walkable_way(tags) -> bool:
    return (
        tags.get("highway") in WALKABLE
        and tags.get("access") not in ("private", "no")
        and tags.get("foot") != "no"
    )


def is_include_area(tags) -> bool:
    return tags.get("landuse") in INCLUDE_LANDUSE or tags.get("leisure") == "park"


def is_block_area(tags) -> bool:
    return (
        tags.get("landuse") == "military"
        or "military" in tags
        or tags.get("natural") == "water"
        or tags.get("waterway") == "riverbank"
    )


def line_cells(coords, out: set[int]) -> None:
    for (x0, y0), (x1, y1) in itertools.pairwise(coords):
        dx = (x1 - x0) * 111_320 * math.cos(math.radians(y0))
        dy = (y1 - y0) * 110_540
        n = max(1, int(math.hypot(dx, dy) / STEP_M))
        for k in range(n + 1):
            t = k / n
            out.add(h3.latlng_to_cell(y0 + (y1 - y0) * t, x0 + (x1 - x0) * t, RES))


def read_osm(pbf: Path) -> tuple[set[int], set[int]]:
    """OSM에서 (갈 수 있는 칸 후보, 군사·물 칸)을 res 10 칸 집합으로 읽는다."""
    reach, block = set(), set()
    wkb = osmium.geom.WKBFactory()
    fp = (
        osmium.FileProcessor(pbf)
        .with_locations()
        .with_areas()
        .with_filter(
            osmium.filter.KeyFilter(
                "highway",
                "landuse",
                "leisure",
                "military",
                "natural",
                "waterway",
                "building",
            )
        )
    )
    for obj in fp:
        try:
            if obj.is_way() and "building" in obj.tags:
                # 진입로가 OSM에 없는 집도 분모에 넣으려고 건물 칸을 더한다(PoC 7 제안)
                pts = [(n.lat, n.lon) for n in obj.nodes]
                reach.add(
                    h3.latlng_to_cell(
                        sum(p[0] for p in pts) / len(pts),
                        sum(p[1] for p in pts) / len(pts),
                        RES,
                    )
                )
            elif obj.is_way() and walkable_way(obj.tags):
                line_cells([(n.lon, n.lat) for n in obj.nodes], reach)
            elif obj.is_area() and (
                is_block_area(obj.tags) or is_include_area(obj.tags)
            ):
                geom = shapely.from_wkb(wkb.create_multipolygon(obj))
                target = block if is_block_area(obj.tags) else reach
                target.update(h3.geo_to_cells(geom, RES))
        except (osmium.InvalidLocationError, RuntimeError):
            pass  # 추출 경계에서 잘린 길·면, 고장 난 멀티폴리곤은 건너뜀
    return reach, block


def osm_date(pbf: Path) -> str:
    """추출본 헤더의 복제 시각에서 날짜(YYYY-MM-DD)를 꺼낸다."""
    ts = osmium.io.Reader(str(pbf)).header().get("osmosis_replication_timestamp")
    if not ts:
        raise SystemExit(f"{pbf}: 헤더에 추출 날짜가 없습니다. --osm-date로 주세요.")
    return ts[:10]


def find_inputs(input_dir: Path) -> tuple[Path, Path, str]:
    geojsons = sorted(input_dir.glob("HangJeongDong_ver*.geojson"))
    pbfs = sorted(input_dir.glob("*.osm.pbf"))
    if len(geojsons) != 1 or len(pbfs) != 1:
        raise SystemExit(
            f"{input_dir}에 HangJeongDong_ver*.geojson과 *.osm.pbf가 하나씩 있어야 합니다."
        )
    adm_version = re.search(r"ver(\d+)", geojsons[0].name).group(1)
    return geojsons[0], pbfs[0], adm_version


def load_dongs(geojson: Path) -> list[dict]:
    feats = json.loads(geojson.read_text(encoding="utf-8"))["features"]
    return [
        {
            "code": f["properties"]["adm_cd2"],
            "name": f["properties"]["adm_nm"].split()[-1],
            "sgg": f["properties"]["sgg"],
            "sggnm": f["properties"]["sggnm"],
            "sido": f["properties"]["sido"],
            "sidonm": f["properties"]["sidonm"],
            "geometry": f["geometry"],
        }
        for f in feats
    ]


def dong_cells(dongs: list[dict]) -> dict[int, int]:
    """중심이 행정동 안에 있는 res 10 칸 → 행정동 순번. 경계가 겹치면 먼저 나온 동."""
    cell_dong: dict[int, int] = {}
    for i, d in enumerate(dongs):
        for c in h3.geo_to_cells(d["geometry"], RES):
            cell_dong.setdefault(c, i)
    return cell_dong


def compact_excluded(excluded: set[int]) -> list[int]:
    # compact_cells는 res 0까지 올라가므로, 명세 4-3대로 res 5보다 굵은 칸은 res 5로 푼다
    return [
        x
        for c in h3.compact_cells(list(excluded))
        for x in (
            h3.cell_to_children(c, MIN_EXCLUDED_RES)
            if h3.get_resolution(c) < MIN_EXCLUDED_RES
            else [c]
        )
    ]


def is_excluded(db: sqlite3.Connection, cell: int) -> bool:
    """앱 판정 순서(명세 4-3): res 10부터 5까지 부모를 excluded_cell에서 찾는다."""
    return any(
        db.execute(
            "SELECT 1 FROM excluded_cell WHERE cell = ?", (h3.cell_to_parent(cell, r),)
        ).fetchone()
        for r in range(RES, MIN_EXCLUDED_RES - 1, -1)
    )


def to_wkb(geom) -> bytes:
    return shapely.to_wkb(geom, byte_order=1)  # 앱 디코더 기준인 리틀 엔디언으로 고정


def simplify(geom):
    return geom.simplify(SIMPLIFY_DEG, preserve_topology=True)


SCHEMA = """
CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE dong (
  dong_code TEXT PRIMARY KEY, name TEXT NOT NULL, sigungu_code TEXT NOT NULL,
  sido_code TEXT NOT NULL, reachable_cells INTEGER NOT NULL, boundary BLOB NOT NULL
);
CREATE INDEX idx_dong_sigungu ON dong(sigungu_code);
CREATE TABLE dong_candidate (cell_res7 INTEGER NOT NULL, dong_code TEXT NOT NULL);
CREATE INDEX idx_dong_candidate_res7 ON dong_candidate(cell_res7);
CREATE TABLE excluded_cell (cell INTEGER PRIMARY KEY);
CREATE TABLE region (
  code TEXT PRIMARY KEY, level TEXT NOT NULL, name TEXT NOT NULL,
  reachable_cells INTEGER NOT NULL, boundary BLOB NOT NULL
);
CREATE INDEX idx_region_level ON region(level);
"""


def write_db(
    path: Path,
    version: str,
    dongs: list[dict],
    cell_dong: dict[int, int],
    reachable: set[int],
) -> dict:
    excluded = cell_dong.keys() - reachable
    per_dong = [0] * len(dongs)
    candidates: dict[int, set[int]] = defaultdict(set)
    for c, i in cell_dong.items():
        per_dong[i] += c in reachable
        # 경계 도형 대신 실제 칸의 res 7 부모로 만든다. 자식 칸이 부모 육각형 밖으로 나가는 경우 때문(PoC 6)
        candidates[h3.cell_to_parent(c, CANDIDATE_RES)].add(i)

    geoms = [shape(d["geometry"]) for d in dongs]
    regions: dict[tuple[str, str], list[int]] = defaultdict(list)
    names: dict[str, str] = {}
    for i, d in enumerate(dongs):
        regions[("sigungu", d["sgg"])].append(i)
        regions[("sido", d["sido"])].append(i)
        names[d["sgg"]], names[d["sido"]] = d["sggnm"], d["sidonm"]

    path.parent.mkdir(parents=True, exist_ok=True)
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    db.executescript(SCHEMA)
    db.executemany(
        "INSERT INTO meta VALUES (?, ?)",
        [
            ("version", version),
            ("schema", SCHEMA_VERSION),
            ("h3_version", h3.versions()["c"].split(".")[0]),
            ("attribution", ATTRIBUTION),
        ],
    )
    db.executemany(
        "INSERT INTO dong VALUES (?, ?, ?, ?, ?, ?)",
        [
            (d["code"], d["name"], d["sgg"], d["sido"], n, to_wkb(simplify(g)))
            for d, n, g in zip(dongs, per_dong, geoms)
        ],
    )
    db.executemany(
        "INSERT INTO dong_candidate VALUES (?, ?)",
        [(p, dongs[i]["code"]) for p, ids in candidates.items() for i in sorted(ids)],
    )
    compact = compact_excluded(excluded)
    db.executemany("INSERT INTO excluded_cell VALUES (?)", ((c,) for c in compact))
    db.executemany(
        "INSERT INTO region VALUES (?, ?, ?, ?, ?)",
        [
            (
                code,
                level,
                names[code],
                sum(per_dong[i] for i in ids),
                to_wkb(simplify(shapely.union_all([geoms[i] for i in ids]))),
            )
            for (level, code), ids in sorted(regions.items())
        ],
    )
    db.commit()
    db.execute("VACUUM")
    db.close()
    return {
        "cells": len(cell_dong),
        "reachable": sum(per_dong),
        "excluded_rows": len(compact),
        "size_bytes": path.stat().st_size,
    }


def build_conquest_db(
    input_dir: Path, output_path: Path, osm_date_override: str | None = None
) -> dict:
    """입력 폴더에서 conquest.db와 옆의 conquest.version을 만든다. 통계를 돌려준다."""
    geojson, pbf, adm_version = find_inputs(input_dir)
    version = f"{adm_version}+{osm_date_override or osm_date(pbf)}"
    dongs = load_dongs(geojson)
    cell_dong = dong_cells(dongs)
    reach, block = read_osm(pbf)
    stats = write_db(output_path, version, dongs, cell_dong, reach - block)
    # 앱이 DB를 열지 않고 새 에셋인지 알 수 있게 버전을 따로 둔다(복사본의 meta.version과 비교)
    output_path.with_name("conquest.version").write_text(version, encoding="utf-8")
    return {"version": version, "dongs": len(dongs), **stats}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="OSM과 행정동 경계로부터 conquest.db를 생성한다."
    )
    parser.add_argument(
        "--input-dir",
        type=Path,
        default=Path("data"),
        help="HangJeongDong_ver*.geojson과 *.osm.pbf가 있는 폴더",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("../../app/assets/conquest/conquest.db"),
        help="출력 SQLite 파일 경로. 같은 폴더에 conquest.version도 만든다",
    )
    parser.add_argument(
        "--osm-date", help="OSM 추출 날짜(YYYY-MM-DD). 없으면 pbf 헤더에서 읽는다"
    )
    args = parser.parse_args(argv)
    s = build_conquest_db(args.input_dir, args.output, args.osm_date)
    print(
        f"version {s['version']}: 행정동 {s['dongs']:,}개, 칸 {s['cells']:,}개 중 "
        f"갈 수 있는 칸 {s['reachable']:,}개({s['reachable'] / s['cells']:.1%}), "
        f"excluded_cell {s['excluded_rows']:,}행, {s['size_bytes'] / 1e6:.1f}MB"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
