import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';

/// 확인 시트를 띄운다. 취소하면 null, 작업이 끝나면 true, 실패하면 던져진 오류를 돌려준다.
Future<Object?> showConfirmSheet(BuildContext context, ConfirmSheet sheet) =>
    showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      enableDrag: false, // 작업 중에 끌어 내려 닫지 못하게 한다
      builder: (_) => sheet,
    );

/// 와이어프레임 `17~20 확인 바텀시트`와 상태 `25 백업하는 중`.
class ConfirmSheet extends StatefulWidget {
  const ConfirmSheet({
    super.key,
    required this.title,
    required this.body,
    required this.action,
    required this.busyLabel,
    required this.onConfirm,
    this.danger = false,
  });

  final String title;
  final String body;
  final String action;
  final String busyLabel;
  final Future<void> Function() onConfirm;
  final bool danger;

  @override
  State<ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<ConfirmSheet> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    Object result = true;
    try {
      await widget.onConfirm();
    } catch (e) {
      result = e;
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              Text(
                widget.body,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                // 작업 중에도 버튼 색을 유지하고 누름만 막는다(DESIGN.md 4-1)
                onPressed: _busy ? () {} : _run,
                style: widget.danger
                    ? FilledButton.styleFrom(backgroundColor: AppColors.red)
                    : null,
                child: _busy
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onAccent,
                          semanticsLabel: widget.busyLabel,
                        ),
                      )
                    : Text(widget.action),
              ),
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: const Text('취소'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
