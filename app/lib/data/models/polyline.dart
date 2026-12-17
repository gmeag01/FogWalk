/// Google Encoded Polyline(정밀도 5) 변환 (명세 4-2, 8-3 `route`).
String encodePolyline(List<({double lat, double lng})> points) {
  final StringBuffer out = StringBuffer();
  int prevLat = 0;
  int prevLng = 0;
  for (final pt in points) {
    final int lat = (pt.lat * 1e5).round();
    final int lng = (pt.lng * 1e5).round();
    _writeValue(out, lat - prevLat);
    _writeValue(out, lng - prevLng);
    prevLat = lat;
    prevLng = lng;
  }
  return out.toString();
}

void _writeValue(StringBuffer out, int value) {
  int v = value < 0 ? ~(value << 1) : value << 1;
  while (v >= 0x20) {
    out.writeCharCode((0x20 | (v & 0x1f)) + 63);
    v >>= 5;
  }
  out.writeCharCode(v + 63);
}

/// [encoded]가 올바른 Encoded Polyline이 아니면 [FormatException]을 던진다.
List<({double lat, double lng})> decodePolyline(String encoded) {
  final List<({double lat, double lng})> points = [];
  int index = 0;
  int lat = 0;
  int lng = 0;

  int readValue() {
    int result = 0;
    int shift = 0;
    int b;
    do {
      if (index >= encoded.length) {
        throw FormatException('잘린 polyline', encoded, index);
      }
      b = encoded.codeUnitAt(index++) - 63;
      if (b < 0 || b > 63) {
        throw FormatException('polyline 문자가 아님', encoded, index - 1);
      }
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (index < encoded.length) {
    lat += readValue();
    lng += readValue();
    points.add((lat: lat / 1e5, lng: lng / 1e5));
  }
  return points;
}
