import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../pin_service.dart';

/// 핀 사진. 사진이 없으면 회색 바탕에 핀 아이콘을 보여 준다.
class PinPhoto extends StatefulWidget {
  const PinPhoto({
    super.key,
    required this.item,
    required this.pinService,
    required this.width,
    required this.height,
    required this.radius,
  });

  final PinViewItem item;
  final PinService pinService;
  final double width;
  final double height;
  final double radius;

  @override
  State<PinPhoto> createState() => _PinPhotoState();
}

class _PinPhotoState extends State<PinPhoto> {
  late Future<File?> _file = _resolve();

  Future<File?> _resolve() =>
      widget.pinService.resolvePhotoFile(widget.item.pin.photoPath);

  @override
  void didUpdateWidget(covariant PinPhoto old) {
    super.didUpdateWidget(old);
    if (old.item.pin.photoPath != widget.item.pin.photoPath) {
      _file = _resolve();
    }
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(widget.radius),
    child: SizedBox(
      width: widget.width,
      height: widget.height,
      child: FutureBuilder<File?>(
        future: _file,
        builder: (_, AsyncSnapshot<File?> snap) {
          final File? file = snap.data;
          return file == null
              ? ColoredBox(
                  color: AppColors.raised,
                  child: Icon(
                    AppIcons.pin,
                    size: widget.height * 0.3,
                    color: AppColors.muted,
                  ),
                )
              : Image.file(
                  file,
                  fit: BoxFit.cover,
                  // 원본 사진을 그대로 풀지 않고 보이는 크기만큼만 읽는다
                  cacheWidth: widget.width.isFinite
                      ? (widget.width * MediaQuery.devicePixelRatioOf(context))
                            .round()
                      : null,
                );
        },
      ),
    ),
  );
}
