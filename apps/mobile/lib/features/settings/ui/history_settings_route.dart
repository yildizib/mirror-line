import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui_service/settings_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class HistorySettingsRoute extends ConsumerStatefulWidget {
  const HistorySettingsRoute({super.key});

  @override
  ConsumerState<HistorySettingsRoute> createState() =>
      _HistorySettingsRouteState();
}

class _HistorySettingsRouteState extends ConsumerState<HistorySettingsRoute> {
  int? _days;
  bool _busy = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() => _apply((controller) async {});

  Future<void> _apply(Future<void> Function(SettingsController) action) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final controller = ref.read(settingsControllerProvider);
    try {
      await action(controller);
      final days = await controller.historyDays();
      if (mounted) setState(() => _days = days);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    if (days == null) {
      return ApprovedPage(
        title: SettingsDestination.history.title(context),
        children: [
          if (_failed)
            RecoveryNotice(
              message: approvedText(
                context,
                'Geçmiş ayarları yüklenemedi.',
                'Couldn’t load history settings.',
              ),
              action: approvedText(context, 'Yeniden dene', 'Retry'),
              onAction: _load,
            )
          else
            const ApprovedSkeleton(),
        ],
      );
    }
    return HistorySettingsScreen(
      days: days,
      summary: approvedText(
        context,
        'Bu telefondaki arama, mesaj ve bildirim geçmişi.',
        'Call, message and notification history on this phone.',
      ),
      onDaysChanged: (value) {
        if (!_busy && days != value) {
          _apply((controller) => controller.setHistoryDays(value));
        }
      },
      onClear: () {
        if (!_busy) _apply((controller) => controller.clearHistory());
      },
      processing: _busy,
      failed: _failed,
    );
  }
}
