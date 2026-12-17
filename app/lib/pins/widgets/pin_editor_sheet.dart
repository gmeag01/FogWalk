import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/data_source_mode.dart';
import '../../onboarding/onboarding_models.dart';
import '../../onboarding/onboarding_service.dart';
import '../../onboarding/widgets/permission_rationale_sheet.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../pin_service.dart';

/// 와이어프레임 `09 핀 추가 (#pin)` 준수 보물 핀 추가/편집 화면.
///
/// - 상단 `< 핀 추가` 중앙 헤더
/// - 사진 프리뷰(`190pt`, `rx 20`) + 우하단 `[사진 변경]` 알약 버튼(`ink`)
/// - 장소 이름(선택), `행정동 · 날짜` 메타, `메모` 멀티라인 박스(`134pt panel`)
/// - 안내 `사진과 메모는 선택 사항이에요.` + 하단 `[핀 저장]` (`56pt lime`)
class PinEditorSheet extends StatefulWidget {
  const PinEditorSheet({
    super.key,
    required this.pinService,
    required this.source,
    required this.pickMethod,
    required this.lat,
    required this.lng,
    this.dongName,
    this.initialPlaceName,
    this.initialMemo = '',
    this.accuracyM,
    this.fixedAtMs,
    this.adjusted,
    this.editingPinId,
    this.onboardingService,
  });

  final PinService pinService;
  final DataSourceMode source;
  final PinPickMethod pickMethod;
  final double lat;
  final double lng;
  final String? dongName;
  final String? initialPlaceName;
  final String initialMemo;
  final double? accuracyM;
  final int? fixedAtMs;
  final bool? adjusted;
  final String? editingPinId;
  final OnboardingService? onboardingService;

  @override
  State<PinEditorSheet> createState() => _PinEditorSheetState();
}

class _PinEditorSheetState extends State<PinEditorSheet> {
  late final TextEditingController _placeNameController;
  late final TextEditingController _memoController;
  final ImagePicker _imagePicker = ImagePicker();

  String? _selectedPhotoPath;
  bool _saving = false;
  String? _errorText;

  bool get _isEditing => widget.editingPinId != null;

  @override
  void initState() {
    super.initState();
    _placeNameController = TextEditingController(
      text: widget.initialPlaceName ?? '',
    );
    _memoController = TextEditingController(text: widget.initialMemo);
  }

  @override
  void dispose() {
    _placeNameController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  Future<void> _showPhotoSourcePicker() async {
    final ImageSource? chosen = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.panel,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.page),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '사진 추가 방법',
                  style: TextStyle(
                    color: AppColors.paper,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed: () =>
                      Navigator.of(sheetContext).pop(ImageSource.camera),
                  icon: const Icon(AppIcons.camera, size: 18),
                  label: const Text('카메라로 촬영'),
                ),
                const SizedBox(height: AppSpacing.xs),
                OutlinedButton.icon(
                  onPressed: () =>
                      Navigator.of(sheetContext).pop(ImageSource.gallery),
                  icon: const Icon(AppIcons.gallery, size: 18),
                  label: const Text('갤러리에서 선택'),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null) {
      await _pickPhoto(chosen);
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (source == ImageSource.camera && widget.onboardingService != null) {
      final PermissionGrantState cameraState = await widget.onboardingService!
          .ensureCameraPermission(
            onRationale: (spec, currentState) {
              return showPermissionRationaleSheet(
                context,
                spec: spec,
                currentState: currentState,
              );
            },
          );
      if (!mounted) return;
      if (!cameraState.isGranted) {
        setState(
          () => _errorText = '카메라 권한이 없어 촬영할 수 없습니다. 갤러리에서 사진을 선택해 주세요.',
        );
        return;
      }
    }

    try {
      final XFile? file = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (!mounted || file == null) return;
      setState(() {
        _selectedPhotoPath = file.path;
        _errorText = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = '사진을 불러오지 못했습니다: $e');
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      if (_isEditing) {
        await widget.pinService.updatePin(
          pinId: widget.editingPinId!,
          placeName: _placeNameController.text,
          memo: _memoController.text,
          newSourcePhotoFilePath: _selectedPhotoPath,
        );
      } else {
        await widget.pinService.createPin(
          source: widget.source,
          pickMethod: widget.pickMethod,
          lat: widget.lat,
          lng: widget.lng,
          accuracyM: widget.accuracyM,
          fixedAtMs: widget.fixedAtMs,
          adjusted: widget.adjusted,
          placeName: _placeNameController.text,
          memo: _memoController.text,
          sourcePhotoFilePath: _selectedPhotoPath,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = '저장 중 오류가 발생했습니다: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    final String dateLabel = '${now.month}월 ${now.day}일';
    final String metaLine =
        '${widget.dongName ?? widget.pickMethod.label}   ·   $dateLabel';
    final EdgeInsets viewInsets = MediaQuery.of(context).viewInsets;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        AppSpacing.lg + viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(
                    Icons.chevron_left_rounded,
                    color: AppColors.paper,
                    size: 28,
                  ),
                ),
                Expanded(
                  child: Text(
                    _isEditing ? '핀 수정' : '핀 추가',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.paper,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            // 와이어프레임 09: 사진 프리뷰(190pt, rx 20) + 우하단 [사진 변경]
            SizedBox(
              height: 190,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: _selectedPhotoPath != null
                        ? Image.file(
                            File(_selectedPhotoPath!),
                            fit: BoxFit.cover,
                          )
                        : Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: <Color>[
                                  Color(0xFF254952),
                                  Color(0xFF152E40),
                                ],
                              ),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  AppIcons.camera,
                                  size: 36,
                                  color: AppColors.muted,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  '사진을 추가해 보세요 (선택)',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Material(
                      color: AppColors.ink,
                      borderRadius: BorderRadius.circular(15),
                      child: InkWell(
                        onTap: _saving ? null : _showPhotoSourcePicker,
                        borderRadius: BorderRadius.circular(15),
                        child: const SizedBox(
                          width: 116,
                          height: 38,
                          child: Center(
                            child: Text(
                              '사진 변경',
                              style: TextStyle(
                                color: AppColors.paper,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _placeNameController,
              style: const TextStyle(
                color: AppColors.paper,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                hintText: '장소 이름 (비워두면 행정동 + 날짜)',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 14,
                ),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              metaLine,
              style: const TextStyle(color: AppColors.muted, fontSize: 15),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Text(
              '메모',
              style: TextStyle(
                color: AppColors.paper,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Container(
              constraints: const BoxConstraints(minHeight: 134),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: TextField(
                controller: _memoController,
                maxLines: 5,
                style: const TextStyle(
                  color: AppColors.paper,
                  fontSize: 16,
                  height: 1.5,
                ),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: '이곳에서 발견한 풍경이나 기억을 남겨보세요.',
                  contentPadding: EdgeInsets.all(16),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const Text(
              '사진과 메모는 선택 사항이에요.',
              style: TextStyle(color: AppColors.muted, fontSize: 14),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _errorText!,
                style: const TextStyle(color: AppColors.red, fontSize: 13),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(
                _saving ? '저장 중...' : (_isEditing ? '수정 완료' : '핀 저장'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
