import 'dart:typed_data';

/// 위도/경도 좌표 쌍 (WKB에서는 X=lng, Y=lat 순서).
typedef GeoPoint = ({double lat, double lng});

/// 하나의 닫힌 고리(외곽선 또는 내부 구멍).
final class LinearRing {
  LinearRing(List<GeoPoint> points)
    : points = List<GeoPoint>.unmodifiable(points),
      minLat = _minLat(points),
      maxLat = _maxLat(points),
      minLng = _minLng(points),
      maxLng = _maxLng(points);

  final List<GeoPoint> points;
  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;

  static double _minLat(List<GeoPoint> pts) {
    double v = double.infinity;
    for (final pt in pts) {
      if (pt.lat < v) v = pt.lat;
    }
    return v;
  }

  static double _maxLat(List<GeoPoint> pts) {
    double v = double.negativeInfinity;
    for (final pt in pts) {
      if (pt.lat > v) v = pt.lat;
    }
    return v;
  }

  static double _minLng(List<GeoPoint> pts) {
    double v = double.infinity;
    for (final pt in pts) {
      if (pt.lng < v) v = pt.lng;
    }
    return v;
  }

  static double _maxLng(List<GeoPoint> pts) {
    double v = double.negativeInfinity;
    for (final pt in pts) {
      if (pt.lng > v) v = pt.lng;
    }
    return v;
  }

  /// Ray-casting 알고리즘으로 점이 고리 내부(또는 경계 위)에 있는지 판정한다.
  bool containsPoint(double lat, double lng) {
    if (points.length < 3) {
      return false;
    }
    if (lat < minLat || lat > maxLat || lng < minLng || lng > maxLng) {
      return false;
    }

    bool inside = false;
    final int n = points.length;
    for (int i = 0, j = n - 1; i < n; j = i++) {
      final double yi = points[i].lat;
      final double xi = points[i].lng;
      final double yj = points[j].lat;
      final double xj = points[j].lng;

      if (_isPointOnSegment(lat, lng, yi, xi, yj, xj)) {
        return true;
      }

      final bool intersects =
          ((yi > lat) != (yj > lat)) &&
          (lng < (xj - xi) * (lat - yi) / (yj - yi) + xi);
      if (intersects) {
        inside = !inside;
      }
    }
    return inside;
  }

  static bool _isPointOnSegment(
    double py,
    double px,
    double y1,
    double x1,
    double y2,
    double x2,
  ) {
    const double eps = 1e-10;
    final double cross = (py - y1) * (x2 - x1) - (px - x1) * (y2 - y1);
    if (cross.abs() > eps) {
      return false;
    }
    final double dot = (px - x1) * (px - x2) + (py - y1) * (py - y2);
    return dot <= eps;
  }
}

/// 외곽 고리 1개와 0개 이상의 구멍(hole) 고리로 구성된 폴리곤.
final class GeoPolygon {
  GeoPolygon({
    required this.exterior,
    List<LinearRing> holes = const <LinearRing>[],
  }) : holes = List<LinearRing>.unmodifiable(holes);

  final LinearRing exterior;
  final List<LinearRing> holes;

  bool containsPoint(double lat, double lng) {
    if (!exterior.containsPoint(lat, lng)) {
      return false;
    }
    for (final LinearRing hole in holes) {
      if (hole.containsPoint(lat, lng)) {
        return false;
      }
    }
    return true;
  }
}

/// WKB Polygon 또는 MultiPolygon을 표현하는 불변 지오메트리.
final class WkbBoundary {
  WkbBoundary(List<GeoPolygon> polygons)
    : polygons = List<GeoPolygon>.unmodifiable(polygons),
      minLat = _computeMinLat(polygons),
      maxLat = _computeMaxLat(polygons),
      minLng = _computeMinLng(polygons),
      maxLng = _computeMaxLng(polygons);

  final List<GeoPolygon> polygons;
  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;

  static double _computeMinLat(List<GeoPolygon> polys) {
    double v = double.infinity;
    for (final p in polys) {
      if (p.exterior.minLat < v) v = p.exterior.minLat;
    }
    return v;
  }

  static double _computeMaxLat(List<GeoPolygon> polys) {
    double v = double.negativeInfinity;
    for (final p in polys) {
      if (p.exterior.maxLat > v) v = p.exterior.maxLat;
    }
    return v;
  }

  static double _computeMinLng(List<GeoPolygon> polys) {
    double v = double.infinity;
    for (final p in polys) {
      if (p.exterior.minLng < v) v = p.exterior.minLng;
    }
    return v;
  }

  static double _computeMaxLng(List<GeoPolygon> polys) {
    double v = double.negativeInfinity;
    for (final p in polys) {
      if (p.exterior.maxLng > v) v = p.exterior.maxLng;
    }
    return v;
  }

  bool containsPoint(double lat, double lng) {
    if (polygons.isEmpty) {
      return false;
    }
    if (lat < minLat || lat > maxLat || lng < minLng || lng > maxLng) {
      return false;
    }
    for (final GeoPolygon polygon in polygons) {
      if (polygon.containsPoint(lat, lng)) {
        return true;
      }
    }
    return false;
  }
}

/// 로드맵 5-5 `conquest.db`의 `boundary BLOB` (OGC Well-Known Binary) 파서 및 인코더.
abstract final class WkbCodec {
  static const int _typePolygon = 3;
  static const int _typeMultiPolygon = 6;
  static const int _ewkbSridFlag = 0x20000000;

  /// WKB 바이너리를 [WkbBoundary]로 파싱한다 (`Polygon`, `MultiPolygon` 및 EWKB SRID 지원).
  static WkbBoundary decode(Uint8List bytes) {
    final _WkbCursor cursor = _WkbCursor(bytes);
    final List<GeoPolygon> polygons = _readGeometry(cursor);
    return WkbBoundary(polygons);
  }

  static List<GeoPolygon> _readGeometry(_WkbCursor cursor) {
    final Endian endian = cursor.readByteOrder();
    int rawType = cursor.readUint32(endian);
    final bool hasSrid = (rawType & _ewkbSridFlag) != 0;
    rawType &= 0x0FFFFFFF;
    if (hasSrid) {
      cursor.readUint32(endian); // SRID 건너뜀
    }

    // ISO WKB Z/M 플래그 제거 (1000/2000/3000)
    final int baseType = rawType % 1000;
    final int dimensions = switch (rawType ~/ 1000) {
      1 || 2 => 3,
      3 => 4,
      _ => 2,
    };

    if (baseType == _typePolygon) {
      return <GeoPolygon>[_readPolygonBody(cursor, endian, dimensions)];
    }
    if (baseType == _typeMultiPolygon) {
      final int numPolys = cursor.readUint32(endian);
      final List<GeoPolygon> result = <GeoPolygon>[];
      for (int i = 0; i < numPolys; i++) {
        result.addAll(_readGeometry(cursor));
      }
      return result;
    }
    throw FormatException('지원하지 않는 WKB 지오메트리 타입입니다: $rawType');
  }

  static GeoPolygon _readPolygonBody(
    _WkbCursor cursor,
    Endian endian,
    int dimensions,
  ) {
    final int ringCount = cursor.readUint32(endian);
    if (ringCount == 0) {
      return GeoPolygon(exterior: LinearRing(const <GeoPoint>[]));
    }
    final LinearRing exterior = _readRing(cursor, endian, dimensions);
    final List<LinearRing> holes = <LinearRing>[];
    for (int i = 1; i < ringCount; i++) {
      holes.add(_readRing(cursor, endian, dimensions));
    }
    return GeoPolygon(exterior: exterior, holes: holes);
  }

  static LinearRing _readRing(
    _WkbCursor cursor,
    Endian endian,
    int dimensions,
  ) {
    final int numPoints = cursor.readUint32(endian);
    final List<GeoPoint> points = <GeoPoint>[];
    for (int i = 0; i < numPoints; i++) {
      final double lng = cursor.readFloat64(endian);
      final double lat = cursor.readFloat64(endian);
      for (int d = 2; d < dimensions; d++) {
        cursor.readFloat64(endian); // Z/M 좌표 무시
      }
      points.add((lat: lat, lng: lng));
    }
    return LinearRing(points);
  }

  /// 테스트 및 샘플 `conquest.db` 생성을 위한 WKB Polygon 인코더 (Little Endian).
  static Uint8List encodePolygon(
    List<GeoPoint> exterior, {
    List<List<GeoPoint>> holes = const <List<GeoPoint>>[],
  }) {
    final List<List<GeoPoint>> rings = <List<GeoPoint>>[exterior, ...holes];
    int totalBytes = 1 + 4 + 4; // byteOrder + type + ringCount
    for (final ring in rings) {
      totalBytes += 4 + ring.length * 16;
    }

    final ByteData data = ByteData(totalBytes);
    int offset = 0;
    data.setUint8(offset, 1); // NDR (Little Endian)
    offset += 1;
    data.setUint32(offset, _typePolygon, Endian.little);
    offset += 4;
    data.setUint32(offset, rings.length, Endian.little);
    offset += 4;

    for (final ring in rings) {
      data.setUint32(offset, ring.length, Endian.little);
      offset += 4;
      for (final pt in ring) {
        data.setFloat64(offset, pt.lng, Endian.little);
        offset += 8;
        data.setFloat64(offset, pt.lat, Endian.little);
        offset += 8;
      }
    }
    return data.buffer.asUint8List();
  }

  /// 테스트 및 샘플 `conquest.db` 생성을 위한 WKB MultiPolygon 인코더.
  static Uint8List encodeMultiPolygon(List<Uint8List> encodedPolygons) {
    int totalBytes = 1 + 4 + 4;
    for (final poly in encodedPolygons) {
      totalBytes += poly.length;
    }
    final Uint8List out = Uint8List(totalBytes);
    final ByteData header = ByteData.sublistView(out, 0, 9);
    header.setUint8(0, 1); // NDR
    header.setUint32(1, _typeMultiPolygon, Endian.little);
    header.setUint32(5, encodedPolygons.length, Endian.little);

    int offset = 9;
    for (final poly in encodedPolygons) {
      out.setRange(offset, offset + poly.length, poly);
      offset += poly.length;
    }
    return out;
  }
}

final class _WkbCursor {
  _WkbCursor(Uint8List bytes)
    : _view = ByteData.sublistView(bytes),
      _length = bytes.length;

  final ByteData _view;
  final int _length;
  int _offset = 0;

  void _ensure(int count) {
    if (_offset + count > _length) {
      throw const FormatException('WKB 바이트 스트림이 예상보다 일찍 끝났습니다.');
    }
  }

  Endian readByteOrder() {
    _ensure(1);
    final int flag = _view.getUint8(_offset++);
    return switch (flag) {
      0 => Endian.big,
      1 => Endian.little,
      _ => throw FormatException('알 수 없는 WKB byte order: $flag'),
    };
  }

  int readUint32(Endian endian) {
    _ensure(4);
    final int val = _view.getUint32(_offset, endian);
    _offset += 4;
    return val;
  }

  double readFloat64(Endian endian) {
    _ensure(8);
    final double val = _view.getFloat64(_offset, endian);
    _offset += 8;
    return val;
  }
}
