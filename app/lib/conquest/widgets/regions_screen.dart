import 'package:material_ui/material_ui.dart';

import '../../data/models/data_source_mode.dart';
import '../../theme/app_tokens.dart';
import '../../theme/fold_constrained_layout.dart';
import '../conquest_models.dart';
import '../conquest_service.dart';
import 'conquest_summary_view.dart';

/// 와이어프레임 `05 지역 정복률 (#regions)` 독립 화면.
class RegionsScreen extends StatefulWidget {
  const RegionsScreen({
    super.key,
    required this.source,
    required this.conquestService,
  });

  final DataSourceMode source;
  final ConquestService conquestService;

  @override
  State<RegionsScreen> createState() => _RegionsScreenState();
}

class _RegionsScreenState extends State<RegionsScreen> {
  late Future<ConquestSummary> _summaryFuture;

  @override
  void initState() {
    super.initState();
    _summaryFuture = widget.conquestService.getConquestSummary(widget.source);
  }

  void _refresh() {
    setState(() {
      _summaryFuture = widget.conquestService.getConquestSummary(widget.source);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(title: const Text('지역 정복률'), centerTitle: true),
      body: FoldConstrainedLayout(
        child: FutureBuilder<ConquestSummary>(
          future: _summaryFuture,
          builder: (BuildContext context, AsyncSnapshot<ConquestSummary> snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final ConquestSummary? summary = snap.data;
            if (summary == null) {
              return const Center(child: Text('정복률 정보를 불러오지 못했습니다.'));
            }
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ConquestSummaryView(
                summary: summary,
                isDemoMode: widget.source == DataSourceMode.demo,
              ),
            );
          },
        ),
      ),
    );
  }
}
