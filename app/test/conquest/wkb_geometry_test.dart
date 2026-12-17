import 'dart:typed_data';

import 'package:app/conquest/wkb_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WKB Polygon 인코딩/디코딩 및 내부·외부 판정', () {
    final Uint8List wkb = WkbCodec.encodePolygon(const <GeoPoint>[
      (lat: 37.50, lng: 127.00),
      (lat: 37.50, lng: 127.10),
      (lat: 37.60, lng: 127.10),
      (lat: 37.60, lng: 127.00),
      (lat: 37.50, lng: 127.00),
    ]);

    final WkbBoundary boundary = WkbCodec.decode(wkb);
    expect(boundary.polygons.length, 1);
    expect(boundary.containsPoint(37.55, 127.05), isTrue);
    expect(boundary.containsPoint(37.65, 127.05), isFalse);
    expect(boundary.containsPoint(37.55, 126.95), isFalse);
  });

  test('구멍(hole)이 있는 Polygon은 구멍 내부 좌표를 제외한다', () {
    final Uint8List wkb = WkbCodec.encodePolygon(
      const <GeoPoint>[
        (lat: 37.0, lng: 127.0),
        (lat: 37.0, lng: 128.0),
        (lat: 38.0, lng: 128.0),
        (lat: 38.0, lng: 127.0),
        (lat: 37.0, lng: 127.0),
      ],
      holes: const <List<GeoPoint>>[
        <GeoPoint>[
          (lat: 37.4, lng: 127.4),
          (lat: 37.4, lng: 127.6),
          (lat: 37.6, lng: 127.6),
          (lat: 37.6, lng: 127.4),
          (lat: 37.4, lng: 127.4),
        ],
      ],
    );

    final WkbBoundary boundary = WkbCodec.decode(wkb);
    expect(boundary.containsPoint(37.2, 127.2), isTrue); // 외곽 고리 내부
    expect(boundary.containsPoint(37.5, 127.5), isFalse); // 구멍 내부
  });

  test('MultiPolygon 디코딩 및 두 섬 중 어느 하나라도 포함하면 true', () {
    final Uint8List islandA = WkbCodec.encodePolygon(const <GeoPoint>[
      (lat: 37.0, lng: 127.0),
      (lat: 37.0, lng: 127.1),
      (lat: 37.1, lng: 127.1),
      (lat: 37.1, lng: 127.0),
      (lat: 37.0, lng: 127.0),
    ]);
    final Uint8List islandB = WkbCodec.encodePolygon(const <GeoPoint>[
      (lat: 37.5, lng: 127.5),
      (lat: 37.5, lng: 127.6),
      (lat: 37.6, lng: 127.6),
      (lat: 37.6, lng: 127.5),
      (lat: 37.5, lng: 127.5),
    ]);

    final WkbBoundary multi = WkbCodec.decode(
      WkbCodec.encodeMultiPolygon([islandA, islandB]),
    );
    expect(multi.polygons.length, 2);
    expect(multi.containsPoint(37.05, 127.05), isTrue);
    expect(multi.containsPoint(37.55, 127.55), isTrue);
    expect(multi.containsPoint(37.30, 127.30), isFalse);
  });
}
