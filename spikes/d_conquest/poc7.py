"""PoC 7: 갈 수 있는 칸 데이터를 만들고 제외 칸 에셋 용량을 잰다.

기준은 설계 5-6. 걸을 수 있는 길이 지나가거나 칸 중심이 주거·상업·공원 구역 안이면 갈 수 있는 칸,
군사 구역·물 안이면 제외. 비교할 동은 --show로 골라 지도(HTML)로 확인한다.
"""

from __future__ import annotations

import argparse
import csv
import gzip
import itertools
import json
import math
import sqlite3
import time
from pathlib import Path

import h3.api.basic_int as h3
import osmium
import shapely

RES = 10
WALKABLE = {
    "footway", "path", "pedestrian", "residential", "living_street", "service",
    "track", "steps", "unclassified", "tertiary", "secondary", "primary",
    "cycleway", "corridor", "tertiary_link", "secondary_link", "primary_link",
}  # fmt: skip
INCLUDE_LANDUSE = {"residential", "commercial", "retail"}
STEP_M = 20  # 칸 변(한국 위도에서 약 63m)보다 충분히 짧게


def line_cells(coords, out: set[int]):
    for (x0, y0), (x1, y1) in itertools.pairwise(coords):
        dx = (x1 - x0) * 111_320 * math.cos(math.radians(y0))
        dy = (y1 - y0) * 110_540
        n = max(1, int(math.hypot(dx, dy) / STEP_M))
        for k in range(n + 1):
            t = k / n
            out.add(h3.latlng_to_cell(y0 + (y1 - y0) * t, x0 + (x1 - x0) * t, RES))


def area_cells(geom, out: set[int]):
    out.update(h3.geo_to_cells(geom, RES))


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


def read_osm(pbf: Path):
    way, include, block, bldg = set(), set(), set(), set()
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
                # 건물은 꼭짓점 평균 위치 칸 하나로 본다(빠진 단지·골목을 찾는 잣대)
                pts = [(n.lat, n.lon) for n in obj.nodes]
                bldg.add(
                    h3.latlng_to_cell(
                        sum(p[0] for p in pts) / len(pts),
                        sum(p[1] for p in pts) / len(pts),
                        RES,
                    )
                )
            elif obj.is_way() and walkable_way(obj.tags):
                line_cells([(n.lon, n.lat) for n in obj.nodes], way)
            elif obj.is_area():
                target = (
                    block
                    if is_block_area(obj.tags)
                    else include
                    if is_include_area(obj.tags)
                    else None
                )
                if target is not None:
                    area_cells(shapely.from_wkb(wkb.create_multipolygon(obj)), target)
        except (osmium.InvalidLocationError, RuntimeError):
            pass  # 추출 경계에서 잘린 길·면, 고장 난 멀티폴리곤은 건너뜀
    return way, include, block, bldg


def dong_cells(geojson: Path):
    feats = json.loads(geojson.read_text(encoding="utf-8"))["features"]
    names = [f["properties"]["adm_nm"] for f in feats]
    codes = [f["properties"]["adm_cd2"] for f in feats]
    cell_dong: dict[int, int] = {}
    for i, f in enumerate(feats):
        for c in h3.geo_to_cells(f["geometry"], RES):
            cell_dong.setdefault(c, i)
    return codes, names, cell_dong


def write_excluded(path: Path, excluded: set[int]):
    # compact_cells는 res 0까지 올라가므로, 명세 4-3대로 res 5보다 굵은 칸은 res 5로 푼다
    compact = [
        x
        for c in h3.compact_cells(list(excluded))
        for x in (h3.cell_to_children(c, 5) if h3.get_resolution(c) < 5 else [c])
    ]
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    db.execute("CREATE TABLE excluded_cell (cell INTEGER PRIMARY KEY)")
    db.executemany("INSERT INTO excluded_cell VALUES (?)", ((c,) for c in compact))
    db.commit()
    db.execute("VACUUM")
    db.close()
    raw = path.read_bytes()
    return len(compact), len(raw), len(gzip.compress(raw, 6))


def write_mask(path: Path, excluded: set[int]):
    """대안: res 7 칸마다 자식 res 10 칸 343개의 제외 여부를 비트로 저장."""
    masks: dict[int, int] = {}
    for c in excluded:
        p = h3.cell_to_parent(c, 7)
        masks[p] = masks.get(p, 0) | (1 << h3.cell_to_child_pos(c, 7))
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    db.execute("CREATE TABLE excluded_mask (cell_res7 INTEGER PRIMARY KEY, mask BLOB)")
    db.executemany(
        "INSERT INTO excluded_mask VALUES (?, ?)",
        ((p, m.to_bytes(43, "little")) for p, m in masks.items()),
    )
    db.commit()
    db.execute("VACUUM")
    db.close()
    raw = path.read_bytes()
    return len(masks), len(raw), len(gzip.compress(raw, 6))


def is_excluded(db, cell: int) -> bool:
    """앱 판정 순서(명세 4-3): res 10부터 5까지 부모를 찾는다."""
    return any(
        db.execute(
            "SELECT 1 FROM excluded_cell WHERE cell = ?", (h3.cell_to_parent(cell, r),)
        ).fetchone()
        for r in range(RES, 4, -1)
    )


COLORS = {
    "way": "#2b8a3e",
    "area": "#74c0fc",
    "missed": "#f76707",
    "block": "#e03131",
    "none": "#868e96",
}
LABELS = {
    "way": "갈 수 있음(길)",
    "area": "갈 수 있음(주거·상업·공원 구역만)",
    "missed": "제외됐지만 건물 있음",
    "block": "제외(군사·물)",
    "none": "제외(해당 없음)",
}


def write_map(path: Path, title: str, cells_by_kind: dict[str, list[int]]):
    feats = [
        {
            "type": "Feature",
            "properties": {"k": kind},
            "geometry": {
                "type": "Polygon",
                "coordinates": [[[lng, lat] for lat, lng in h3.cell_to_boundary(c)]],
            },
        }
        for kind, cells in cells_by_kind.items()
        for c in cells
    ]
    legend = "".join(
        f'<div><span style="background:{COLORS[k]}"></span>{LABELS[k]} '
        f"{len(cells_by_kind[k]):,}</div>"
        for k in COLORS
    )
    path.write_text(
        f"""<!doctype html><meta charset="utf-8"><title>{title}</title>
<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css">
<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
<style>html,body,#m{{height:100%;margin:0}}#l{{position:absolute;z-index:999;top:8px;right:8px;
background:#fff;padding:8px;font:13px sans-serif}}#l span{{display:inline-block;width:12px;
height:12px;margin-right:6px}}</style>
<div id="m"></div><div id="l"><b>{title}</b>{legend}</div><script>
const m=L.map('m');L.tileLayer('https://tile.openstreetmap.org/{{z}}/{{x}}/{{y}}.png',
{{maxZoom:19,attribution:'&copy; OpenStreetMap contributors'}}).addTo(m);
const C={json.dumps(COLORS)};
const g=L.geoJSON({json.dumps({"type": "FeatureCollection", "features": feats})},
{{style:f=>({{color:C[f.properties.k],weight:0.5,fillOpacity:0.35}})}}).addTo(m);
m.fitBounds(g.getBounds());</script>""",
        encoding="utf-8",
    )


def self_check():
    s: set[int] = set()
    line_cells([(127.0, 37.5), (127.01, 37.5)], s)  # 약 880m 직선
    assert 10 <= len(s) <= 25, len(s)
    assert walkable_way({"highway": "footway"})
    assert not walkable_way({"highway": "motorway"})
    assert not walkable_way({"highway": "service", "access": "private"})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", type=Path, required=True)
    ap.add_argument("--geojson", type=Path, required=True)
    ap.add_argument("--out-dir", type=Path, default=Path("out"))
    ap.add_argument(
        "--show", default="", help="지도로 볼 행정동 이름(adm_nm 끝부분), 쉼표로 구분"
    )
    args = ap.parse_args()
    self_check()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    t = time.time()
    codes, names, cell_dong = dong_cells(args.geojson)
    print(f"행정동 칸 {len(cell_dong):,}개 ({time.time() - t:.0f}s)")
    t = time.time()
    way, include, block, bldg = read_osm(args.pbf)
    print(
        f"OSM 읽기 {time.time() - t:.0f}s: 길 칸 {len(way):,}, "
        f"구역 칸 {len(include):,}, 군사·물 칸 {len(block):,}, 건물 칸 {len(bldg):,}"
    )

    universe = cell_dong.keys()
    reachable = ((way | include) - block) & universe
    excluded = universe - reachable
    print(
        f"갈 수 있는 칸 {len(reachable):,} ({len(reachable) / len(universe):.1%}), "
        f"제외 칸 {len(excluded):,}"
    )
    n_compact, size, gz = write_excluded(args.out_dir / "excluded.db", excluded)
    print(
        f"제외 칸 압축 {n_compact:,}행, excluded.db {size / 1e6:.1f}MB "
        f"(gzip {gz / 1e6:.1f}MB)"
    )

    bldg &= universe
    missed = (bldg & excluded) - block  # 군사·물은 설계상 제외라 뺀다
    print(
        f"건물 있는 칸 {len(bldg):,} 중 제외된 칸 {len(missed):,} "
        f"({len(missed) / len(bldg):.1%})"
    )
    n_mask, size, gz = write_mask(args.out_dir / "excluded_mask.db", excluded)
    print(
        f"대안(res 7 비트맵) {n_mask:,}행, {size / 1e6:.1f}MB (gzip {gz / 1e6:.1f}MB)"
    )
    excluded_b = excluded - (bldg - block)
    n_compact, size, gz = write_excluded(args.out_dir / "excluded_b.db", excluded_b)
    print(
        f"조건 확대(건물 있는 칸 포함): 갈 수 있는 칸 "
        f"{1 - len(excluded_b) / len(universe):.1%}, 압축 {n_compact:,}행, "
        f"{size / 1e6:.1f}MB (gzip {gz / 1e6:.1f}MB)"
    )

    db = sqlite3.connect(args.out_dir / "excluded.db")
    for c in list(reachable)[:2000] + list(excluded)[:2000]:
        assert is_excluded(db, c) == (c in excluded)

    per_dong = [[0, 0, 0, 0] for _ in codes]
    for c, d in cell_dong.items():
        per_dong[d][0] += 1
        per_dong[d][1] += c in reachable
        per_dong[d][2] += c in bldg
        per_dong[d][3] += c in missed
    with open(
        args.out_dir / "dong_reachable.csv", "w", newline="", encoding="utf-8-sig"
    ) as f:
        w = csv.writer(f)
        w.writerow(
            [
                "dong_code",
                "name",
                "cells",
                "reachable_cells",
                "ratio",
                "building_cells",
                "building_cells_excluded",
            ]
        )
        for code, name, (n, r, b, m) in zip(codes, names, per_dong):
            w.writerow([code, name, n, r, f"{r / n:.3f}" if n else "", b, m])

    for want in filter(None, (s.strip() for s in args.show.split(","))):
        hits = [i for i, nm in enumerate(names) if nm.endswith(want)]
        if len(hits) != 1:
            print(f"'{want}': 일치하는 행정동 {[names[i] for i in hits]}")
            continue
        d = hits[0]
        kinds: dict[str, list[int]] = {k: [] for k in COLORS}
        for c, dd in cell_dong.items():
            if dd != d:
                continue
            kind = (
                "missed"
                if c in missed
                else "block"
                if c in block
                else "way"
                if c in way
                else "area"
                if c in include
                else "none"
            )
            kinds[kind].append(c)
        n, r, b, m = per_dong[d]
        print(
            f"{names[d]}: 칸 {n:,}, 갈 수 있는 칸 {r:,} ({r / n:.1%}), "
            f"건물 있는 칸 {b:,} 중 제외 {m:,}"
        )
        write_map(args.out_dir / f"map_{codes[d]}.html", names[d], kinds)


if __name__ == "__main__":
    main()
