import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../theme/fold_constrained_layout.dart';
import '../api_client.dart';

/// 와이어프레임 `14 로그인 (#login)`, `15 회원가입 (#signup)`, `27 로그인 오류`.
///
/// 로그인에 성공하면 `true`를 돌려주며 닫힌다. 가입은 성공 뒤 같은 값으로 바로 로그인한다(명세 7-3).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.api, required this.signup});

  final ApiClient api;
  final bool signup;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _loginId = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  late bool _signup = widget.signup;
  bool _busy = false;
  String? _loginIdError;
  String? _passwordError;
  String? _confirmError;

  /// 버튼 위 안내. 입력창 하나에 붙일 수 없는 오류를 보여 준다.
  String? _notice;

  DateTime? _lockedUntil;
  Timer? _lockTimer;

  @override
  void dispose() {
    _lockTimer?.cancel();
    _loginId.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _clearErrors() {
    setState(() {
      _loginIdError = _passwordError = _confirmError = _notice = null;
    });
  }

  Future<void> _submit() async {
    if (_busy || _lockedUntil != null) return;
    final String loginId = _loginId.text.trim();
    final String password = _password.text;
    _clearErrors();
    if (loginId.isEmpty || password.isEmpty) {
      setState(() {
        if (loginId.isEmpty) _loginIdError = '아이디를 입력해 주세요.';
        if (password.isEmpty) _passwordError = '비밀번호를 입력해 주세요.';
      });
      return;
    }
    if (_signup && password != _confirm.text) {
      setState(() => _confirmError = '비밀번호가 서로 달라요.');
      return;
    }

    setState(() => _busy = true);
    try {
      if (_signup) {
        await widget.api.signup(loginId, password);
        // 여기서 로그인만 실패하면 다시 가입하지 않고 로그인하도록 화면을 바꾼다
        if (mounted) setState(() => _signup = false);
      }
      await widget.api.login(loginId, password);
      TextInput.finishAutofillContext();
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _showApiError(e));
    } on ServerUnreachableException {
      if (mounted) setState(() => _notice = '서버에 연결할 수 없어요. 잠시 뒤 다시 해 주세요.');
    } on PlatformException {
      if (mounted) setState(() => _notice = '로그인 정보를 기기에 저장하지 못했어요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showApiError(ApiException e) {
    switch (e.code) {
      case 'INVALID_CREDENTIALS':
        _passwordError = '아이디나 비밀번호가 맞지 않아요.';
        _notice = '5번 틀리면 10분 동안 로그인할 수 없어요.';
      case 'LOGIN_ID_TAKEN':
        _loginIdError = '이미 쓰고 있는 아이디예요.';
      case 'VALIDATION_FAILED' when e.fields.isNotEmpty:
        _loginIdError = e.fields['loginId'];
        _passwordError = e.fields['password'];
      case 'TOO_MANY_ATTEMPTS':
        _lockedUntil = DateTime.now().add(
          Duration(seconds: e.retryAfterSeconds ?? 600),
        );
        _lockTimer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
          if (DateTime.now().isBefore(_lockedUntil!)) {
            setState(() {});
          } else {
            timer.cancel();
            setState(() => _lockedUntil = null);
          }
        });
      default:
        _notice = e.message;
    }
  }

  String? get _caption {
    final DateTime? until = _lockedUntil;
    if (until == null) return _notice;
    final int seconds = until.difference(DateTime.now()).inSeconds;
    return '로그인을 너무 많이 시도했어요. ${math.max(1, (seconds / 60).ceil())}분 뒤에 다시 해 주세요.';
  }

  @override
  Widget build(BuildContext context) {
    final String title = _signup ? '회원가입' : '로그인';
    final String? caption = _caption;
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(title: Text(title), centerTitle: true),
      body: FoldConstrainedLayout.overlay(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              0,
              AppSpacing.page,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: AutofillGroup(
                    child: ListView(
                      children: [
                        const SizedBox(height: AppSpacing.xl),
                        const Text(
                          'FogWalk',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.lime,
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        _field(
                          label: '아이디',
                          helper: _signup ? '영문 소문자, 숫자, 밑줄로 4~20자' : null,
                          controller: _loginId,
                          error: _loginIdError,
                          autofillHint: _signup
                              ? AutofillHints.newUsername
                              : AutofillHints.username,
                        ),
                        _field(
                          label: '비밀번호',
                          helper: _signup ? '영문과 숫자를 모두 넣어 8자 이상' : null,
                          controller: _password,
                          error: _passwordError,
                          obscure: true,
                          last: !_signup,
                          autofillHint: _signup
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ),
                        if (_signup)
                          _field(
                            label: '비밀번호 확인',
                            controller: _confirm,
                            error: _confirmError,
                            obscure: true,
                            last: true,
                            autofillHint: AutofillHints.newPassword,
                          ),
                      ],
                    ),
                  ),
                ),
                if (caption != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        caption,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: _busy || _lockedUntil != null ? null : _submit,
                  child: _busy
                      ? SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            semanticsLabel: '$title하는 중',
                          ),
                        )
                      : Text(title),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required String? error,
    required String autofillHint,
    String? helper,
    bool obscure = false,
    bool last = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: TextField(
        controller: controller,
        enabled: !_busy,
        obscureText: obscure,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: obscure ? null : TextInputType.visiblePassword,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        autofillHints: [autofillHint],
        onChanged: (_) => _clearErrors(),
        onSubmitted: last ? (_) => _submit() : null,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          errorText: error,
          errorMaxLines: 2,
        ),
      ),
    );
  }
}
