/// 빌드 flavor가 demo인지 여부 (`--dart-define=FLAVOR=demo`).
bool get isDemoBuild => const String.fromEnvironment('FLAVOR') == 'demo';
