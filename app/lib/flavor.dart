/// 현재 빌드가 데모 모드(`--dart-define=FLAVOR=demo`)인지 반환한다.
bool get isDemoBuild => const String.fromEnvironment('FLAVOR') == 'demo';
