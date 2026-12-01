import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_action_link.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/ui/account_action_screen.dart';
import 'package:mirrorline/features/account/ui/account_screens.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';

class ForgotPasswordRoute extends ConsumerStatefulWidget {
  const ForgotPasswordRoute({super.key});

  @override
  ConsumerState<ForgotPasswordRoute> createState() =>
      ForgotPasswordRouteState();
}

class ForgotPasswordRouteState extends ConsumerState<ForgotPasswordRoute> {
  var _state = AccountRequestState.idle;

  Future<void> _submit(String email) async {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        _state == AccountRequestState.submitting ||
        _state == AccountRequestState.success) {
      return;
    }
    setState(() => _state = AccountRequestState.submitting);
    try {
      final result = await ref
          .read(accountControllerProvider)
          .requestPasswordReset(email);
      if (mounted) {
        setState(
          () => _state = switch (result) {
            AccountSuccess<void>() => AccountRequestState.success,
            AccountFailureResult<void>(
              failure: AccountFailure(code: AccountFailureCode.network),
            ) =>
              AccountRequestState.offline,
            _ => AccountRequestState.failed,
          },
        );
      }
    } catch (_) {
      if (mounted) setState(() => _state = AccountRequestState.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_state == AccountRequestState.success) {
      return ResetEmailSentScreen(
        onEnterCode: () => openManualAccountAction(
          context,
          AccountActionKind.resetPassword,
          onRequestNewResetLink: () {
            setState(() => _state = AccountRequestState.idle);
            Navigator.of(context).pop();
          },
        ),
        onDone: () {
          if (!mounted ||
              ModalRoute.of(context)?.isCurrent == false ||
              _state != AccountRequestState.success) {
            return;
          }
          Navigator.of(context).pop();
        },
      );
    }
    return ForgotPasswordScreen(
      state: _state,
      onSubmit: _submit,
      onEnterCode: () => openManualAccountAction(
        context,
        AccountActionKind.resetPassword,
        onRequestNewResetLink: () {
          setState(() => _state = AccountRequestState.idle);
          Navigator.of(context).pop();
        },
      ),
      onBack: () {
        if (!mounted ||
            ModalRoute.of(context)?.isCurrent == false ||
            _state == AccountRequestState.submitting ||
            _state == AccountRequestState.success) {
          return;
        }
        Navigator.of(context).pop();
      },
    );
  }
}

Future<bool> openManualAccountAction(
  BuildContext context,
  AccountActionKind kind, {
  VoidCallback? onRequestNewResetLink,
  bool popOnComplete = true,
}) async {
  if (ModalRoute.of(context)?.isCurrent == false) return false;
  final completed = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (actionContext) => AccountActionScreen(
        kind: kind,
        onRequestNewResetLink: onRequestNewResetLink,
        onComplete: () => Navigator.of(actionContext).pop(true),
      ),
    ),
  );
  if (popOnComplete &&
      context.mounted &&
      completed == true &&
      ModalRoute.of(context)?.isCurrent != false) {
    Navigator.of(context).pop(true);
  }
  return completed == true;
}
