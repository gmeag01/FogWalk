import 'package:material_ui/material_ui.dart';

import '../../data/models/data_source_mode.dart';
import '../../data/repositories/session_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import '../../theme/fold_constrained_layout.dart';
import '../conquest_service.dart';
import 'conquest_summary_view.dart';

/// 와이어프레임 `05 지역 정복률 (#regions)` 독립 화면. 목록에서 고른 동의 가운데 좌표를 돌려준다.
class RegionsScreen extends StatelessWidget {
  const RegionsScreen({
    super.key,
    required this.source,
    required this.conquestService,
    required this.sessionRepository,
    this.currentDongCode,
  });

  final DataSourceMode source;
  final ConquestService conquestService;
  final SessionRepository sessionRepository;
  final String? currentDongCode;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.ink,
    appBar: largeTitleAppBar('지역 정복률'),
    body: FoldConstrainedLayout(
      child: ConquestSummaryView(
        source: source,
        conquestService: conquestService,
        sessionRepository: sessionRepository,
        currentDongCode: currentDongCode,
      ),
    ),
  );
}
