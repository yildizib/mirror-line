import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/home/ui_service/source_pause_provider.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class PauseForwardingRoute extends ConsumerStatefulWidget {
  const PauseForwardingRoute({super.key});

  @override
  ConsumerState<PauseForwardingRoute> createState() =>
      _PauseForwardingRouteState();
}

class _PauseForwardingRouteState extends ConsumerState<PauseForwardingRoute>
    with WidgetsBindingObserver {
  Duration _duration = const Duration(minutes: 30);
  bool _busy = false;
  bool _failed = false;
  bool _wasResume = false;
  bool _justResumed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(sourcePauseStateProvider);
    }
  }

  Future<void> _change({required bool resume}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
      _wasResume = resume;
      if (!resume) _justResumed = false;
    });
    bool success;
    try {
      final facade = ref.read(sourcePauseFacadeProvider);
      success = resume ? await facade.resume() : await facade.pause(_duration);
    } catch (_) {
      success = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !success;
      if (success) _justResumed = resume;
    });
    if (success) ref.invalidate(sourcePauseStateProvider);
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(sourcePauseStateProvider);
    final until = result.valueOrNull;
    return ApprovedPage(
      title: approvedText(context, 'Aktarımı duraklat', 'Pause forwarding'),
      onBack: () => Navigator.of(context).pop(),
      children: [
        Text(
          approvedText(
            context,
            'Duraklatma sırasında yeni etkinlikler aktarılmaz. Önceden sıraya alınanlar ulaşabilir. Eşleştirmen korunur.',
            'New activity is not forwarded while paused. Previously queued activity may still arrive. Your pairing is kept.',
          ),
        ),
        const SizedBox(height: 16),
        if (result.isLoading)
          CircularProgressIndicator(
            semanticsLabel: approvedText(
              context,
              'Durum yükleniyor',
              'Loading status',
            ),
          )
        else if (result.hasError) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              approvedText(
                context,
                'Duraklatma durumu yüklenemedi.',
                'Couldn’t load pause status.',
              ),
            ),
          ),
          TextButton(
            onPressed: () => ref.invalidate(sourcePauseStateProvider),
            child: Text(approvedText(context, 'Yeniden dene', 'Retry')),
          ),
        ] else ...[
          if (until == null) ...[
            if (_justResumed)
              Semantics(
                liveRegion: true,
                child: Text(
                  approvedText(
                    context,
                    'Aktarım devam ediyor.',
                    'Forwarding has resumed.',
                  ),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final minutes in [15, 30, 60])
                  ChoiceChip(
                    label: Text(
                      approvedText(
                        context,
                        '$minutes dakika',
                        '$minutes minutes',
                      ),
                    ),
                    selected: _duration.inMinutes == minutes,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                            _duration = Duration(minutes: minutes);
                            _failed = false;
                          }),
                  ),
              ],
            ),
            ApprovedAction(
              label: approvedText(context, 'Duraklat', 'Pause'),
              onPressed: _busy ? null : () => _change(resume: false),
            ),
          ] else ...[
            Semantics(
              liveRegion: true,
              child: Text(
                approvedText(
                  context,
                  'Aktarım duraklatıldı.',
                  'Forwarding is paused.',
                ),
              ),
            ),
            Text(
              approvedText(
                context,
                'Bitiş: ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(until.toLocal()), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}',
                'Until: ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(until.toLocal()), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}',
              ),
            ),
            ApprovedAction(
              label: approvedText(context, 'Devam ettir', 'Resume'),
              onPressed: _busy ? null : () => _change(resume: true),
            ),
          ],
          if (_busy)
            CircularProgressIndicator(
              semanticsLabel: approvedText(context, 'Kaydediliyor', 'Saving'),
            ),
          if (_failed) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                approvedText(
                  context,
                  'Değişiklik kaydedilemedi.',
                  'Couldn’t save the change.',
                ),
              ),
            ),
            TextButton(
              onPressed: () => _change(resume: _wasResume),
              child: Text(approvedText(context, 'Yeniden dene', 'Retry')),
            ),
          ],
        ],
      ],
    );
  }
}
