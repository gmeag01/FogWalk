import 'dart:typed_data';

import 'package:app/account/api_client.dart';
import 'package:app/account/backup_service.dart';
import 'package:app/account/widgets/account_screen.dart';
import 'package:app/app_dependencies.dart';
import 'package:app/data/models/data_source_mode.dart';
import 'package:app/main.dart';
import 'package:app/onboarding/onboarding_models.dart';
import 'package:app/onboarding/permission_channel.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../explore_actions.dart';

/// 네트워크와 토큰 저장 없이 화면 흐름만 확인하기 위한 API.
class _FakeApi extends ApiClient {
  AccountSession? session;
  Object? nextError;
  final List<BackupInfo> backups = <BackupInfo>[];
  final List<String> signups = <String>[];

  void _throwIfNeeded() {
    final Object? e = nextError;
    nextError = null;
    if (e != null) throw e;
  }

  @override
  Future<AccountSession?> currentSession() async => session;

  @override
  Future<void> signup(String loginId, String password) async {
    _throwIfNeeded();
    signups.add(loginId);
  }

  @override
  Future<void> login(String loginId, String password) async {
    _throwIfNeeded();
    session = (accessToken: 'a', refreshToken: 'r', loginId: loginId);
  }

  @override
  Future<void> logout() async => session = null;

  @override
  Future<BackupInfo> uploadBackup(List<int> gzip) async {
    _throwIfNeeded();
    backups.insert(0, (
      id: '${backups.length}',
      createdAt: DateTime.utc(2026, 12, 30, 5, 20),
      sizeBytes: gzip.length,
      platform: 'android',
      visitedCells: 12,
      pins: 3,
    ));
    return backups.first;
  }

  @override
  Future<List<BackupInfo>> listBackups() async {
    _throwIfNeeded();
    return List<BackupInfo>.of(backups);
  }

  @override
  Future<Uint8List> downloadBackup(String id) async =>
      Uint8List.fromList(<int>[1, 2, 3]); // gzip이 아닌 깨진 파일
}

void main() {
  late _FakeApi api;
  late AppDependencies deps;
  late BackupService service;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    api = _FakeApi();
    deps = AppDependencies.inMemory(
      apiClient: api,
      permissionBridge: FakePermissionBridge(
        initialStates: {
          for (final AppPermissionKind kind in AppPermissionKind.values)
            kind: PermissionGrantState.granted,
        },
        ignoringBatteryOptimizations: true,
      ),
    );
    addTearDown(deps.dispose);
    service = deps.backupService;
  }

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AccountScreen(
          backupService: service,
          source: DataSourceMode.real,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('가입하면 바로 로그인되고, 자동 백업 동의와 지금 백업이 이어진다', (tester) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('회원가입'));
    await tester.pumpAndSettle();

    final Finder submit = find.widgetWithText(FilledButton, '회원가입');
    await tester.enterText(find.byType(TextField).at(0), ' fogwalker ');
    await tester.enterText(find.byType(TextField).at(1), 'walk2027!');
    await tester.enterText(find.byType(TextField).at(2), 'walk2027?');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('비밀번호가 서로 달라요.'), findsOneWidget);
    expect(api.signups, isEmpty);

    await tester.enterText(find.byType(TextField).at(2), 'walk2027!');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(api.signups, ['fogwalker']);
    expect(find.text('아직 백업이 없어요.'), findsOneWidget);

    // 동의 시트에서 취소하면 켜지지 않는다
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.textContaining('탐험 경로와 연 칸이 서버에 저장됩니다'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(await service.isAutoBackupOn(), isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 켜기'));
    await tester.pumpAndSettle();
    expect(await service.isAutoBackupOn(), isTrue);

    await tester.tap(find.text('지금 백업'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('백업하기'));
    await tester.pumpAndSettle();
    expect(find.text('백업했어요.'), findsOneWidget);
    expect(find.text('Android · 12칸 · 핀 3개'), findsOneWidget);

    // 깨진 파일은 기기 기록을 건드리지 않고 안내만 한다
    await tester.pumpAndSettle(const Duration(seconds: 5));
    await tester.tap(find.text('Android · 12칸 · 핀 3개'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('복원하기'));
    await tester.pumpAndSettle();
    expect(find.text('처리하지 못했어요. 기록은 기기에 그대로 있어요.'), findsOneWidget);
  });

  testWidgets('로그인 오류는 비밀번호 아래에, 잠금은 남은 시간으로 알린다', (tester) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('로그인'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'fogwalker');
    await tester.enterText(find.byType(TextField).at(1), 'wrong1234');

    final Finder submit = find.widgetWithText(FilledButton, '로그인');
    api.nextError = const ApiException(
      status: 401,
      code: 'INVALID_CREDENTIALS',
      message: '',
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('아이디나 비밀번호가 맞지 않아요.'), findsOneWidget);

    api.nextError = const ApiException(
      status: 429,
      code: 'TOO_MANY_ATTEMPTS',
      message: '',
      retryAfterSeconds: 540,
    );
    await tester.tap(submit);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('9분 뒤에 다시 해 주세요.'), findsOneWidget);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
  });

  testWidgets('서버에 연결할 수 없으면 배너를 띄우고 지금 백업을 막는다', (tester) async {
    await pump(tester);
    api
      ..session = (accessToken: 'a', refreshToken: 'r', loginId: 'fogwalker')
      ..nextError = const ServerUnreachableException();
    await open(tester);
    expect(find.text('서버에 연결할 수 없어요.'), findsOneWidget);
    final Finder backupNow = find.widgetWithText(FilledButton, '지금 백업');
    expect(tester.widget<FilledButton>(backupNow).onPressed, isNull);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('서버에 연결할 수 없어요.'), findsNothing);
    expect(tester.widget<FilledButton>(backupNow).onPressed, isNotNull);
  });

  testWidgets('자동 백업을 켜 두면 탐험이 끝난 뒤에 올리고, 실패하면 표시를 남긴다', (tester) async {
    await pump(tester);
    api.session = (accessToken: 'a', refreshToken: 'r', loginId: 'fogwalker');
    await service.setAutoBackup(true);
    await tester.pumpWidget(FogExplorerApp(dependencies: deps));
    await tester.pumpAndSettle();

    Future<void> explore() async {
      await tester.tap(find.text('탐험 시작'));
      await tester.pumpAndSettle();
      await tester.holdToEnd();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    }

    await explore();
    expect(api.backups, hasLength(1));
    expect(service.needsBackup.value, isFalse);

    api.nextError = const ServerUnreachableException();
    await explore();
    expect(api.backups, hasLength(1));
    expect(
      tester.widgetList<Badge>(find.byType(Badge)).any((b) => b.isLabelVisible),
      isTrue,
    );

    // 표시를 따라 설정에서 백업 설정까지 들어간다
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(find.text('백업 필요'), findsOneWidget);
    await tester.tap(find.text('계정과 백업'));
    await tester.pumpAndSettle();
    expect(find.text('자동 백업'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
