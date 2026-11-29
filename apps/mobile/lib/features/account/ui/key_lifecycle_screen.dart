import 'package:flutter/material.dart';
import 'package:mirrorline/features/key_lifecycle/ui_service/key_lifecycle_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// UI-only composition for SS10. It never exposes key material or calls a
/// lifecycle facade directly; all state and mutations flow through [controller].
class KeyLifecycleScreen extends StatefulWidget {
  const KeyLifecycleScreen({
    required this.controller,
    this.onBack,
    DateTime Function()? clock,
    super.key,
  }) : _clock = clock ?? DateTime.now;
  final KeyLifecycleController controller;
  final VoidCallback? onBack;
  final DateTime Function() _clock;

  @override
  State<KeyLifecycleScreen> createState() => _KeyLifecycleScreenState();
}

class _KeyLifecycleScreenState extends State<KeyLifecycleScreen> {
  late KeyLifecycleUiState _state;
  late void Function() _removeListener;

  @override
  void initState() {
    super.initState();
    _state = const KeyLifecycleUiState();
    _removeListener = widget.controller.addListener((state) {
      if (mounted) {
        setState(() => _state = state);
      } else {
        _state = state;
      }
    });
    widget.controller.load();
  }

  @override
  void didUpdateWidget(KeyLifecycleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _removeListener();
      _removeListener = widget.controller.addListener((state) {
        if (mounted) setState(() => _state = state);
      });
      widget.controller.load();
    }
  }

  @override
  void dispose() {
    _removeListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final lifecycle = state.lifecycle;
    final title = approvedText(
      context,
      'Anahtarlar ve eşitleme',
      'Keys and sync security',
    );
    if (state.isLoading) {
      return ApprovedPage(
        title: title,
        onBack: widget.onBack,
        children: const [ApprovedSkeleton(shape: SkeletonShape.devices)],
      );
    }
    if (state.failure != null) {
      return ApprovedPage(
        title: title,
        onBack: widget.onBack,
        children: [
          Card(
            child: Column(
              children: [
                Text(
                  approvedText(
                    context,
                    'Güvenlik durumu alınamadı.',
                    'Security status could not be loaded.',
                  ),
                ),
                TextButton(
                  onPressed: state.isWorking ? null : widget.controller.refresh,
                  child: Text(approvedText(context, 'Tekrar dene', 'Retry')),
                ),
              ],
            ),
          ),
        ],
      );
    }
    if (lifecycle == null) {
      return ApprovedPage(
        title: title,
        onBack: widget.onBack,
        children: const [],
      );
    }
    final pending = lifecycle.pendingRotationId;
    final rotationDue = lifecycle.rotationDue(widget._clock());
    return ApprovedPage(
      title: title,
      onBack: widget.onBack,
      children: [
        Text(
          approvedText(
            context,
            'Etkin anahtar sürümü ${lifecycle.activeKeyVersion}',
            'Active key version ${lifecycle.activeKeyVersion}',
          ),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (state.needsRecovery)
          Card(
            child: Column(
              children: [
                Text(
                  approvedText(
                    context,
                    'Kurtarma doğrulaması gerekli.',
                    'Recovery comparison is required.',
                  ),
                ),
                TextButton(
                  onPressed: state.isWorking
                      ? null
                      : widget.controller.rotateEmergency,
                  child: Text(
                    approvedText(context, 'Acil döndür', 'Rotate urgently'),
                  ),
                ),
              ],
            ),
          )
        else if (pending != null)
          FilledButton(
            onPressed: state.isWorking
                ? null
                : () => widget.controller.acknowledgePeerRotation(
                    pending,
                    recoveryComparisonConfirmed: true,
                  ),
            child: Text(
              approvedText(
                context,
                'Döndürmeyi onayla',
                'Acknowledge rotation',
              ),
            ),
          )
        else ...[
          if (rotationDue)
            Text(
              approvedText(
                context,
                'Anahtar döndürme zamanı geldi.',
                'Key rotation is due.',
              ),
            ),
          FilledButton(
            onPressed: state.isWorking ? null : widget.controller.rotateManual,
            child: Text(approvedText(context, 'Anahtarı döndür', 'Rotate key')),
          ),
        ],
        TextButton(
          onPressed: state.isWorking ? null : widget.controller.refresh,
          child: Text(approvedText(context, 'Durumu yenile', 'Refresh status')),
        ),
      ],
    );
  }
}
