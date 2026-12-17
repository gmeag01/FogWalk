"""PoC 6: 행정동 판정 에셋 용량과 칸 1개 판정 시간을 잰다.

정답: 원본 경계 안에 중심이 있는 res 10 칸(h3 polygon_to_cells).
앱 방식: res 7 부모 → dong_candidate 후보, 후보가 여럿이면 단순화 경계로 점 포함 판정.
"""

from __future__ import annotations

import argparse
import gzip
import json
import random
import sqlite3
import struct
import time
from collections import defaultdict
from pathlib import Path

import h3
import numpy as np
import shapely
from shapely.geometry import shape

TOLERANCES_DEG = [0.0, 0.00005, 0.0001, 0.0002]  # 0, 약 5m, 10m, 20m


def load_dongs(path: Path):
    feats = json.loads(path.read_text(encoding="utf-8"))["features"]
    return [(f["properties"]["adm_cd2"], f["geometry"]) for f in feats]


def truth_cells(dongs):
    """칸 → 행정동 정답. 경계가 겹치면 먼저 나온 동을 쓴다."""
    cell_dong: dict[int, int] = {}
    for i, (_, geom) in enumerate(dongs):
        for c in h3.geo_to_cells(geom, 10):
            cell_dong.setdefault(h3.str_to_int(c), i)
    return cell_dong


def write_db(path: Path, dongs, geoms, cand):
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    db.execute(
        "CREATE TABLE dong (dong_code TEXT PRIMARY KEY, boundary BLOB) WITHOUT ROWID"
    )
    db.execute("CREATE TABLE dong_candidate (cell_res7 INTEGER, dong_code TEXT)")
    db.executemany(
        "INSERT INTO dong VALUES (?, ?)",
        [(code, shapely.to_wkb(g)) for (code, _), g in zip(dongs, geoms)],
    )
    db.executemany(
        "INSERT INTO dong_candidate VALUES (?, ?)",
        [(p, dongs[i][0]) for p, ids in cand.items() for i in sorted(ids)],
    )
    db.execute("CREATE INDEX dong_candidate_cell ON dong_candidate(cell_res7)")
    db.commit()
    db.execute("VACUUM")
    db.close()
    raw = path.read_bytes()
    return len(raw), len(gzip.compress(raw, 6))


# --- 앱 판정 흉내(순수 Python). Dart도 WKB를 직접 읽고 광선 교차로 판정한다고 보고 잰다 ---


def parse_wkb_rings(b: bytes):
    """(Multi)Polygon WKB → 폴리곤마다 고리 목록. 리틀 엔디언만."""

    def polygon(off):
        (n_rings,) = struct.unpack_from("<I", b, off)
        off += 4
        rings = []
        for _ in range(n_rings):
            (n,) = struct.unpack_from("<I", b, off)
            off += 4
            rings.append(struct.unpack_from(f"<{2 * n}d", b, off))
            off += 16 * n
        return rings, off

    assert b[0] == 1, "little endian only"
    (kind,) = struct.unpack_from("<I", b, 1)
    if kind == 3:
        return [polygon(5)[0]]
    assert kind == 6, kind
    (n_polys,) = struct.unpack_from("<I", b, 5)
    off, polys = 9, []
    for _ in range(n_polys):
        rings, off = polygon(off + 5)  # 각 폴리곤 앞의 엔디언 1 + 형식 4바이트
        polys.append(rings)
    return polys


def ring_contains(ring, x, y):
    inside = False
    n = len(ring) // 2
    j = n - 1
    for i in range(n):
        xi, yi, xj, yj = ring[2 * i], ring[2 * i + 1], ring[2 * j], ring[2 * j + 1]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def polys_contain(polys, x, y):
    # 바깥 고리 안이고 구멍 안이 아니면 포함
    return any(
        ring_contains(rings[0], x, y)
        and not any(ring_contains(h, x, y) for h in rings[1:])
        for rings in polys
    )


def app_lookup(db, cell: int):
    lat, lng = h3.cell_to_latlng(h3.int_to_str(cell))
    parent = h3.str_to_int(h3.cell_to_parent(h3.int_to_str(cell), 7))
    codes = [
        r[0]
        for r in db.execute(
            "SELECT dong_code FROM dong_candidate WHERE cell_res7 = ?", (parent,)
        )
    ]
    if len(codes) <= 1:
        return codes[0] if codes else None
    for code in codes:
        (blob,) = db.execute(
            "SELECT boundary FROM dong WHERE dong_code = ?", (code,)
        ).fetchone()
        if polys_contain(parse_wkb_rings(blob), lng, lat):
            return code
    return None


def self_check():
    sq = shapely.Polygon(
        [(0, 0), (4, 0), (4, 4), (0, 4)], [[(1, 1), (2, 1), (2, 2), (1, 2)]]
    )
    polys = parse_wkb_rings(shapely.to_wkb(shapely.MultiPolygon([sq])))
    assert polys_contain(polys, 3, 3)
    assert not polys_contain(polys, 1.5, 1.5)  # 구멍
    assert not polys_contain(polys, 5, 5)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--geojson", type=Path, required=True)
    ap.add_argument("--out-dir", type=Path, default=Path("out"))
    ap.add_argument("--samples", type=int, default=20000)
    args = ap.parse_args()
    self_check()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    t = time.time()
    dongs = load_dongs(args.geojson)
    cell_dong = truth_cells(dongs)
    print(
        f"행정동 {len(dongs)}개, res 10 칸 {len(cell_dong):,}개 ({time.time() - t:.0f}s)"
    )

    cells = np.fromiter(cell_dong.keys(), dtype=np.uint64, count=len(cell_dong))
    truth = np.fromiter(cell_dong.values(), dtype=np.int32, count=len(cell_dong))
    parents = np.array(
        [h3.str_to_int(h3.cell_to_parent(h3.int_to_str(int(c)), 7)) for c in cells],
        dtype=np.uint64,
    )
    latlng = np.array([h3.cell_to_latlng(h3.int_to_str(int(c))) for c in cells])
    cand: dict[int, set[int]] = defaultdict(set)
    for p, d in zip(parents.tolist(), truth.tolist()):
        cand[p].add(d)
    multi = {p for p, ids in cand.items() if len(ids) > 1}
    in_multi = np.array([p in multi for p in parents.tolist()])
    print(
        f"res 7 칸 {len(cand):,}개 중 후보 여럿 {len(multi):,}개, "
        f"후보 행 {sum(map(len, cand.values())):,}개, "
        f"경계 판정이 필요한 res 10 칸 {in_multi.mean():.1%}"
    )

    # 후보 여럿인 칸만 단순화 경계로 판정해 정답과 비교
    by_dong: dict[int, list[int]] = defaultdict(list)
    for idx in np.flatnonzero(in_multi).tolist():
        for d in sorted(cand[int(parents[idx])]):
            by_dong[d].append(idx)

    preds = {}
    for tol in TOLERANCES_DEG:
        geoms = [shape(g) for _, g in dongs]
        if tol:
            geoms = [g.simplify(tol, preserve_topology=True) for g in geoms]
        pred = np.full(len(cells), -1, dtype=np.int32)
        for d, idxs in by_dong.items():
            idxs = np.array(idxs)
            idxs = idxs[pred[idxs] == -1]
            hit = shapely.contains_xy(geoms[d], latlng[idxs, 1], latlng[idxs, 0])
            pred[idxs[hit]] = d
        pred[~in_multi] = truth[~in_multi]
        wrong = int((pred != truth).sum())
        size, gz = write_db(args.out_dir / f"poc6_tol{tol}.db", dongs, geoms, cand)
        verts = sum(shapely.get_num_coordinates(g) for g in geoms)
        preds[tol] = pred
        print(
            f"허용오차 {tol}°: 꼭짓점 {verts:,}, db {size / 1e6:.1f}MB "
            f"(gzip {gz / 1e6:.1f}MB), 틀린 칸 {wrong:,} ({wrong / len(cells):.4%})"
        )

    # 판정 시간: 후보 여럿인 칸(최악 경로)과 무작위 칸, 캐시 없이 매번 WKB를 읽는다
    db = sqlite3.connect(args.out_dir / "poc6_tol0.0001.db")
    rnd = random.Random(1)
    multi_idx = np.flatnonzero(in_multi).tolist()
    for name, pool in [("무작위 칸", range(len(cells))), ("경계 판정 칸", multi_idx)]:
        sample = [int(cells[i]) for i in rnd.sample(list(pool), args.samples)]
        times = []
        for c in sample:
            t0 = time.perf_counter()
            app_lookup(db, c)
            times.append(time.perf_counter() - t0)
        times.sort()
        print(
            f"{name} {len(sample):,}개: 평균 {np.mean(times) * 1e3:.2f}ms, "
            f"p99 {times[int(len(times) * 0.99)] * 1e3:.2f}ms, 최대 {times[-1] * 1e3:.1f}ms"
        )
    # 순수 Python 판정이 shapely 판정과 같은 답을 내는지 확인
    pred = preds[0.0001]
    for i in rnd.sample(multi_idx, 2000):
        want = dongs[pred[i]][0] if pred[i] >= 0 else None
        assert app_lookup(db, int(cells[i])) == want, int(cells[i])


if __name__ == "__main__":
    main()
