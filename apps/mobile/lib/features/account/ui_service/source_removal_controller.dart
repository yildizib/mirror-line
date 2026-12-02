import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';

final sourceRemovalControllerProvider =
    ChangeNotifierProvider.autoDispose<SourceRemovalController>((ref) {
      final account = ref.read(accountControllerProvider);
      final controller = SourceRemovalController(
        ref.read(accountSessionFacadeProvider),
        account.accountTransitions,
      );
      return controller;
    });

class SourceRemovalState {
  const SourceRemovalState({
    this.devices,
    this.selected,
    this.loading = false,
    this.busy = false,
    this.failed = false,
    this.failure,
    this.success = false,
    this.invalidated = false,
  });
  final List<RegisteredDeviceView>? devices;
  final RegisteredDeviceView? selected;
  final bool loading, busy, failed, success, invalidated;
  final AccountFailure? failure;
}

class SourceRemovalController extends ChangeNotifier {
  SourceRemovalController(
    this._account,
    Stream<int> transitions, {
    void Function()? onRemoved,
    String Function()? nextKey,
  }) : _onRemoved = onRemoved ?? _noop,
       _nextKey = nextKey ?? _newKey {
    _transitions = transitions.listen((_) {
      _generation++;
      _key = null;
      state = const SourceRemovalState(invalidated: true);
      notifyListeners();
    });
  }
  final AccountSessionFacade _account;
  final void Function() _onRemoved;
  final String Function() _nextKey;
  late final StreamSubscription<int> _transitions;
  SourceRemovalState state = const SourceRemovalState();
  int _generation = 0;
  bool _disposed = false;
  String? _key;
  static void _noop() {}
  static String _newKey() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  void _set(SourceRemovalState next) {
    if (_disposed) return;
    state = next;
    notifyListeners();
  }

  Future<void> load() async {
    if (_disposed || state.invalidated || state.busy) return;
    final generation = ++_generation;
    _key = null;
    _set(SourceRemovalState(devices: state.devices, loading: true));
    final result = await _account.registeredDevices();
    if (_disposed || generation != _generation) return;
    if (result is AccountSuccess<List<RegisteredDeviceView>>) {
      _set(
        SourceRemovalState(
          devices: List.unmodifiable(
            result.value.where(
              (d) =>
                  d.role == RegisteredDeviceRole.source &&
                  d.status == RegisteredDeviceStatus.active &&
                  !d.isCurrentDevice,
            ),
          ),
        ),
      );
    } else {
      _set(SourceRemovalState(devices: state.devices, failed: true));
    }
  }

  void select(RegisteredDeviceView view) {
    if (_disposed ||
        state.invalidated ||
        state.loading ||
        state.busy ||
        !(state.devices?.any((item) => identical(item, view)) ?? false)) {
      return;
    }
    _key = _nextKey();
    _set(SourceRemovalState(devices: state.devices, selected: view));
  }

  void cancel() {
    if (_disposed || state.busy || state.invalidated) return;
    _key = null;
    _set(SourceRemovalState(devices: state.devices));
  }

  Future<bool> remove(String password) async {
    final selected = state.selected;
    final key = _key;
    if (_disposed ||
        state.invalidated ||
        state.busy ||
        selected == null ||
        key == null ||
        password.isEmpty) {
      return false;
    }
    final generation = _generation;
    _set(
      SourceRemovalState(
        devices: state.devices,
        selected: selected,
        busy: true,
      ),
    );
    final result = await _account.removeSelectedSource(selected, password, key);
    if (_disposed || generation != _generation) return false;
    if (result is! AccountSuccess<void>) {
      _set(
        SourceRemovalState(
          devices: state.devices,
          selected: selected,
          failed: true,
          failure: (result as AccountFailureResult<void>).failure,
        ),
      );
      return false;
    }
    _key = null;
    _onRemoved();
    final refreshed = await _account.registeredDevices();
    if (_disposed || generation != _generation) return false;
    final devices = refreshed is AccountSuccess<List<RegisteredDeviceView>>
        ? List<RegisteredDeviceView>.unmodifiable(
            refreshed.value.where(
              (d) =>
                  d.role == RegisteredDeviceRole.source &&
                  d.status == RegisteredDeviceStatus.active &&
                  !d.isCurrentDevice,
            ),
          )
        : state.devices?.where((d) => !identical(d, selected)).toList();
    _set(
      SourceRemovalState(
        devices: devices,
        success: true,
        failed: refreshed is! AccountSuccess<List<RegisteredDeviceView>>,
      ),
    );
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _transitions.cancel();
    super.dispose();
  }
}
