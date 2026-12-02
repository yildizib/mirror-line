import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';
import 'package:mirrorline/features/account/ui_service/authenticated_session_controller.dart';

enum SourceSelfUnpairError { denied, uncertain, unavailable, cleanup }

class SourceSelfUnpairState {
  const SourceSelfUnpairState({
    this.busy = false,
    this.success = false,
    this.invalidated = false,
    this.error,
  });
  final bool busy, success, invalidated;
  final SourceSelfUnpairError? error;
}

final sourceSelfUnpairControllerProvider =
    ChangeNotifierProvider.autoDispose<SourceSelfUnpairController>((ref) {
      final account = ref.read(accountControllerProvider);
      return SourceSelfUnpairController(
        ref.read(accountSessionFacadeProvider),
        account.accountTransitions,
        onSuccess: () => ref
            .read(authenticatedSessionControllerProvider)
            .afterConfirmedSelfUnpair(),
      );
    });

class SourceSelfUnpairController extends ChangeNotifier {
  SourceSelfUnpairController(
    this._account,
    Stream<int> transitions, {
    void Function()? onSuccess,
    String Function()? nextKey,
  }) : _onSuccess = onSuccess ?? _noop,
       _key = (nextKey ?? _newKey)() {
    _transitions = transitions.listen((_) {
      _generation++;
      _set(const SourceSelfUnpairState(invalidated: true));
    });
  }
  final AccountSessionFacade _account;
  final void Function() _onSuccess;
  final String _key;
  late final StreamSubscription<int> _transitions;
  SourceSelfUnpairState state = const SourceSelfUnpairState();
  int _generation = 0;
  bool _disposed = false;
  static void _noop() {}
  static String _newKey() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  void _set(SourceSelfUnpairState value) {
    if (_disposed) return;
    state = value;
    notifyListeners();
  }

  void cancel() {
    if (_disposed || state.busy || state.invalidated) return;
    _generation++;
    _set(const SourceSelfUnpairState());
  }

  Future<bool> remove(String password) async {
    if (_disposed ||
        state.busy ||
        state.invalidated ||
        state.success ||
        state.error == SourceSelfUnpairError.cleanup ||
        password.isEmpty) {
      return false;
    }
    final generation = _generation;
    _set(const SourceSelfUnpairState(busy: true));
    final outcome = await _account.removeCurrentSource(password, _key);
    if (_disposed || generation != _generation) return false;
    return _finish(outcome);
  }

  Future<bool> retryCleanup() async {
    if (_disposed ||
        state.busy ||
        state.invalidated ||
        state.error != SourceSelfUnpairError.cleanup) {
      return false;
    }
    final generation = _generation;
    _set(const SourceSelfUnpairState(busy: true));
    final outcome = await _account.finishConfirmedSelfUnpairCleanup();
    if (_disposed || generation != _generation) return false;
    return _finish(outcome);
  }

  bool _finish(SourceSelfUnpairOutcome outcome) {
    switch (outcome) {
      case SourceSelfUnpairOutcome.success:
        _set(const SourceSelfUnpairState(success: true));
        _onSuccess();
        return true;
      case SourceSelfUnpairOutcome.superseded:
        _set(const SourceSelfUnpairState(invalidated: true));
      case SourceSelfUnpairOutcome.denied:
        _set(const SourceSelfUnpairState(error: SourceSelfUnpairError.denied));
      case SourceSelfUnpairOutcome.uncertain:
        _set(
          const SourceSelfUnpairState(error: SourceSelfUnpairError.uncertain),
        );
      case SourceSelfUnpairOutcome.unavailable:
        _set(
          const SourceSelfUnpairState(error: SourceSelfUnpairError.unavailable),
        );
      case SourceSelfUnpairOutcome.cleanup:
        _set(const SourceSelfUnpairState(error: SourceSelfUnpairError.cleanup));
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _transitions.cancel();
    super.dispose();
  }
}
