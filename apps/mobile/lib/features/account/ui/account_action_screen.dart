import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_action_link.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/account/ui_service/account_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class AccountActionScreen extends ConsumerStatefulWidget {
  const AccountActionScreen({
    required this.kind,
    required this.onComplete,
    this.onRequestNewResetLink,
    this.initialToken,
    super.key,
  });

  final AccountActionKind kind;
  final String? initialToken;
  final VoidCallback onComplete;
  final VoidCallback? onRequestNewResetLink;

  @override
  ConsumerState<AccountActionScreen> createState() =>
      _AccountActionScreenState();
}

class _AccountActionScreenState extends ConsumerState<AccountActionScreen> {
  late final TextEditingController _token = TextEditingController(
    text: widget.initialToken ?? '',
  );
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  late bool _manualToken;
  bool _working = false;
  bool _success = false;
  bool _recovering = false;
  bool _validated = false;
  AccountFailureCode? _failure;
  int _generation = 0;

  bool get _reset => widget.kind == AccountActionKind.resetPassword;
  bool get _validPassword =>
      _password.text.length >= 12 &&
      _password.text.length <= 256 &&
      _password.text.contains(RegExp(r'[A-Z]')) &&
      _password.text.contains(RegExp(r'[a-z]')) &&
      _password.text.contains(RegExp(r'[0-9]'));

  StreamSubscription<int>? _accountTransitions;
  ProviderSubscription<AccountController>? _accountSubscription;

  @override
  void initState() {
    super.initState();
    _manualToken = widget.initialToken?.trim().isEmpty ?? true;
    _bindAccount(ref.read(accountControllerProvider));
    _accountSubscription = ref.listenManual(accountControllerProvider, (
      old,
      next,
    ) {
      if (!identical(old, next)) {
        _invalidateAccountFields();
        _bindAccount(next);
      }
    });
  }

  void _bindAccount(AccountController controller) {
    _accountTransitions?.cancel();
    _accountTransitions = controller.accountTransitions.listen((_) {
      _invalidateAccountFields();
    });
  }

  void _invalidateAccountFields() {
    if (!mounted) return;
    _generation++;
    _clearSensitiveFields();
    setState(() {
      _manualToken = true;
      _working = false;
      _success = false;
      _validated = false;
      _failure = null;
    });
  }

  Animation<double>? _routeCoverage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.secondaryAnimation;
    if (!identical(animation, _routeCoverage)) {
      _routeCoverage?.removeStatusListener(_routeStatusChanged);
      _routeCoverage = animation;
      _routeCoverage?.addStatusListener(_routeStatusChanged);
    }
  }

  void _routeStatusChanged(AnimationStatus status) {
    if ((status == AnimationStatus.forward ||
            status == AnimationStatus.completed) &&
        _working &&
        mounted) {
      _generation++;
      setState(() => _working = false);
    }
  }

  void _clearSensitiveFields() {
    _token.clear();
    _password.clear();
    _confirmation.clear();
  }

  @override
  void didUpdateWidget(AccountActionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind ||
        oldWidget.initialToken != widget.initialToken) {
      _generation++;
      _token.text = widget.initialToken ?? '';
      _manualToken = widget.initialToken?.trim().isEmpty ?? true;
      _password.clear();
      _confirmation.clear();
      _working = false;
      _success = false;
      _recovering = false;
      _validated = false;
      _failure = null;
    }
  }

  @override
  void dispose() {
    _routeCoverage?.removeStatusListener(_routeStatusChanged);
    _accountSubscription?.close();
    _accountTransitions?.cancel();
    _generation++;
    _token.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_working || _success) return;
    setState(() {
      _validated = true;
      _failure = null;
    });
    final token = _token.text.trim();
    if (token.isEmpty ||
        token.length > 512 ||
        (_reset && (!_validPassword || _password.text != _confirmation.text))) {
      return;
    }
    final generation = ++_generation;
    final controller = ref.read(accountControllerProvider);
    final accountGeneration = controller.accountGeneration;
    setState(() => _working = true);
    try {
      final result = _reset
          ? await controller.resetPassword(
              token: token,
              password: _password.text,
            )
          : await controller.verifyEmail(token);
      if (!mounted || generation != _generation) return;
      final accountChanged =
          !identical(ref.read(accountControllerProvider), controller) ||
          controller.accountGeneration != accountGeneration;
      if (accountChanged || ModalRoute.of(context)?.isCurrent == false) {
        if (accountChanged) _clearSensitiveFields();
        setState(() {
          if (accountChanged) _manualToken = true;
          _working = false;
        });
        return;
      }
      if (result is AccountSuccess<void>) _clearSensitiveFields();
      setState(() {
        _working = false;
        if (result is AccountSuccess<void>) {
          _success = true;
        } else if (result is AccountFailureResult<void>) {
          _failure = result.failure.code;
        }
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      final accountChanged =
          !identical(ref.read(accountControllerProvider), controller) ||
          controller.accountGeneration != accountGeneration;
      final current =
          !accountChanged && ModalRoute.of(context)?.isCurrent != false;
      if (accountChanged) _clearSensitiveFields();
      setState(() {
        _working = false;
        if (accountChanged) _manualToken = true;
        if (current) _failure = AccountFailureCode.unavailable;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final title = _success
        ? l.accountActionCongratulations
        : _reset
        ? l.resetTitle
        : l.verifyTitle;
    return PopScope(
      canPop: !_working,
      child: Scaffold(
        appBar: AppBar(title: const Text('MirrorLine')),
        body: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_success) ...[
                      Text(_reset ? l.resetSuccess : l.accountActionVerified),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: widget.onComplete,
                        child: Text(l.accountActionOk),
                      ),
                    ] else ...[
                      Text(
                        _reset
                            ? l.accountActionResetBody
                            : l.accountActionVerifyBody,
                      ),
                      if (_failure != null) ...[
                        const SizedBox(height: 16),
                        InlineMessage(
                          message: switch (_failure) {
                            AccountFailureCode.network =>
                              l.authConnectionFailed,
                            AccountFailureCode.validation =>
                              _reset
                                  ? l.accountActionResetValidationFailed
                                  : l.accountActionFailed,
                            _ => l.accountActionUnavailable,
                          },
                        ),
                      ],
                      if (_reset &&
                          _failure == AccountFailureCode.validation &&
                          widget.onRequestNewResetLink != null)
                        TextButton(
                          onPressed: _recovering
                              ? null
                              : () {
                                  setState(() => _recovering = true);
                                  widget.onRequestNewResetLink?.call();
                                },
                          child: Text(l.accountActionRequestNewLink),
                        ),
                      const SizedBox(height: 20),
                      if (_manualToken) ...[
                        AuthTextField(
                          controller: _token,
                          label: l.accountActionCode,
                          enabled: !_working,
                          password: true,
                          keyboardType: TextInputType.visiblePassword,
                          errorText: _validated
                              ? _token.text.trim().isEmpty
                                    ? l.authRequired
                                    : _token.text.trim().length > 512
                                    ? l.accountActionFailed
                                    : null
                              : null,
                          onChanged: (_) => setState(() => _failure = null),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_reset) ...[
                        AuthTextField(
                          controller: _password,
                          label: l.resetNewPassword,
                          password: true,
                          enabled: !_working,
                          autofillHints: const [AutofillHints.newPassword],
                          errorText: _validated && !_validPassword
                              ? l.accountActionPasswordInvalid
                              : null,
                          onChanged: (_) => setState(() => _failure = null),
                        ),
                        const SizedBox(height: 8),
                        PasswordRequirements(password: _password.text),
                        const SizedBox(height: 16),
                        AuthTextField(
                          controller: _confirmation,
                          label: l.authConfirmPassword,
                          password: true,
                          enabled: !_working,
                          errorText:
                              _validated && _password.text != _confirmation.text
                              ? l.authPasswordMismatch
                              : null,
                          onChanged: (_) => setState(() => _failure = null),
                        ),
                        const SizedBox(height: 24),
                      ],
                      FilledButton(
                        onPressed: _working ? null : _submit,
                        child: Text(
                          _working
                              ? l.accountActionWorking
                              : _reset
                              ? l.accountActionConfirmReset
                              : l.accountActionConfirmVerify,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
