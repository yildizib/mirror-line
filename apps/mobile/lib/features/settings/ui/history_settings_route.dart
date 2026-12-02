import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class HistorySettingsRoute extends ConsumerStatefulWidget {
  const HistorySettingsRoute({super.key});

  @override
  ConsumerState<HistorySettingsRoute> createState() =>
      _HistorySettingsRouteState();
}

enum _HistoryMutation { retention, clear }

class _HistorySettingsRouteState extends ConsumerState<HistorySettingsRoute> {
  late final SettingsController _controller;
  late final HistorySessionGuard _session;
  late final StreamSubscription<int> _transitions;
  bool _stale = false;
  int? _days;
  bool _busy = false;
  final _failedMutations = <_HistoryMutation>{};
  bool _clearCompleted = false;
  int? _recordCount;
  bool _countLoading = false;
  bool _countFailed = false;
  int _readGeneration = 0;
  int? _databaseBytes;
  bool _sizeLoading = false;
  bool _sizeFailed = false;
  int _sizeGeneration = 0;

  bool get _canAct =>
      mounted &&
      !_stale &&
      _session.current &&
      !_busy &&
      ModalRoute.of(context)?.isCurrent != false;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(settingsControllerProvider);
    _session = _controller.captureHistorySession();
    _transitions = _session.transitions.listen((_) {
      _stale = true;
      _readGeneration++;
      _sizeGeneration++;
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _transitions.cancel();
    super.dispose();
  }

  bool get _current => mounted && !_stale && _session.current;

  Future<void> _load() => _apply();

  Future<void> _apply({
    Future<void> Function(SettingsController)? action,
    _HistoryMutation? mutation,
  }) async {
    if (!_current || _busy) return;
    final generation = ++_readGeneration;
    final sizeGeneration = ++_sizeGeneration;
    setState(() {
      _busy = true;
      _databaseBytes = null;
      _sizeLoading = true;
      _sizeFailed = false;
      _recordCount = null;
      _countLoading = true;
      _countFailed = false;
      if (action != null) _clearCompleted = false;
    });
    final controller = _controller;
    final failedMutations = {..._failedMutations};
    var clearCompleted = _clearCompleted;
    if (action != null && mutation != null) {
      try {
        await action(controller);
        failedMutations.remove(mutation);
        clearCompleted = mutation == _HistoryMutation.clear;
      } catch (_) {
        failedMutations.add(mutation);
      }
    }
    if (!_current) return;

    _readCount(controller, generation);
    _readSize(controller, sizeGeneration);
    // Read the authoritative selection even when a mutation reports an
    // error: the write may have completed before its follow-up failed.
    int? days;
    try {
      days = await controller.historyDays();
    } catch (_) {
      // Do not present a stale selection or repeat a mutation on Retry.
    }
    if (!_current) return;
    setState(() {
      _days = days;
      _failedMutations
        ..clear()
        ..addAll(failedMutations);
      _clearCompleted = clearCompleted;
      _busy = false;
    });
  }

  Future<void> _readCount(SettingsController controller, int generation) async {
    int? count;
    try {
      count = await controller.historyRecordCount();
    } catch (_) {
      // The count is independent of the retention setting and mutations.
    }
    if (!_current || generation != _readGeneration) return;
    setState(() {
      _recordCount = count;
      _countFailed = count == null;
      _countLoading = false;
    });
  }

  Future<void> _readSize(SettingsController controller, int generation) async {
    int? bytes;
    try {
      bytes = await controller.getLocalDatabaseStorageBytes();
    } catch (_) {
      // File size is independent of the record count and retention setting.
    }
    if (!_current || generation != _sizeGeneration) return;
    setState(() {
      _databaseBytes = bytes;
      _sizeFailed = bytes == null;
      _sizeLoading = false;
    });
  }

  void _refreshSize() {
    if (!_current ||
        _sizeLoading ||
        _busy ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final generation = ++_sizeGeneration;
    setState(() {
      _databaseBytes = null;
      _sizeLoading = true;
      _sizeFailed = false;
    });
    _readSize(_controller, generation);
  }

  void _refreshSummary() {
    if (!_current ||
        _countLoading ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final generation = ++_readGeneration;
    setState(() {
      _recordCount = null;
      _countLoading = true;
      _countFailed = false;
    });
    _readCount(_controller, generation);
  }

  String _failureMessage(
    BuildContext context,
    _HistoryMutation mutation,
  ) => switch (mutation) {
    _HistoryMutation.retention => approvedText(
      context,
      'Bu hesap ve cihazın alınan bildirim saklama süresi doğrulanamadı.',
      'Couldn’t confirm the retention change for this account and device.',
    ),
    _HistoryMutation.clear => approvedText(
      context,
      'Bu hesap ve cihazın alınan bildirimlerinin temizlendiği doğrulanamadı.',
      'Couldn’t confirm received notifications were cleared for this account and device.',
    ),
  };

  void _back() {
    if (mounted && ModalRoute.of(context)?.isCurrent != false) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_current) {
      return ApprovedPage(
        title: SettingsDestination.history.title(context),
        onBack: _back,
        children: [
          Text(
            approvedText(
              context,
              'Oturum değişti. Geçmiş ayarlarını yeniden aç.',
              'The session changed. Reopen history settings.',
            ),
          ),
        ],
      );
    }
    final days = _days;
    final failureMessages = [
      for (final mutation in _HistoryMutation.values)
        if (_failedMutations.contains(mutation))
          _failureMessage(context, mutation),
    ];
    final successMessage = _clearCompleted
        ? approvedText(
            context,
            'Bu hesap ve cihazın alınan bildirimleri temizlendi.',
            'Received notifications for this account and device were cleared.',
          )
        : null;
    final summary = approvedText(
      context,
      'Bu hesap ve cihazın aldığı uygulama bildirimleri. Önceki yerel kayıtlar ve diğer hesapların geçmişi korunur.',
      'Received app notifications for this account and device. Earlier local records and other accounts’ history are kept.',
    );
    if (days == null) {
      return ApprovedPage(
        title: SettingsDestination.history.title(context),
        onBack: _back,
        children: [
          HistorySummary(
            summary: summary,
            recordCount: _recordCount,
            countLoading: _countLoading,
            countFailed: _countFailed,
            onRefresh: _refreshSummary,
            databaseBytes: _databaseBytes,
            sizeLoading: _sizeLoading,
            sizeFailed: _sizeFailed,
            onRefreshSize: _refreshSize,
          ),
          for (final message in failureMessages)
            RecoveryNotice(message: message),
          if (successMessage != null)
            InlineMessage(message: successMessage, tone: MessageTone.success),
          if (!_busy)
            RecoveryNotice(
              message: approvedText(
                context,
                'Geçmiş ayarları yüklenemedi.',
                'Couldn’t load history settings.',
              ),
              action: approvedText(context, 'Yeniden dene', 'Retry'),
              onAction: () {
                if (_canAct) _load();
              },
            )
          else
            const ApprovedSkeleton(),
        ],
      );
    }
    return HistorySettingsScreen(
      days: days,
      summary: summary,
      onDaysChanged: (value) {
        if (_canAct && _days != value) {
          _apply(
            action: (controller) => controller.setHistoryDays(value),
            mutation: _HistoryMutation.retention,
          );
        }
      },
      onClear: () {
        if (_canAct) {
          _apply(
            action: (controller) => controller.clearHistory(),
            mutation: _HistoryMutation.clear,
          );
        }
      },
      onBack: _back,
      processing: _busy,
      failureMessages: failureMessages,
      successMessage: successMessage,
      recordCount: _recordCount,
      countLoading: _countLoading,
      countFailed: _countFailed,
      onRefreshSummary: _refreshSummary,
      databaseBytes: _databaseBytes,
      sizeLoading: _sizeLoading,
      sizeFailed: _sizeFailed,
      onRefreshSize: _refreshSize,
    );
  }
}
