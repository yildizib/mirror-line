import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/ui_service/source_self_unpair_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Removes the current Source enrollment only after server confirmation.
class SourceSelfUnpairRoute extends ConsumerStatefulWidget {
  const SourceSelfUnpairRoute({required this.onSignIn, super.key});
  final VoidCallback onSignIn;

  @override
  ConsumerState<SourceSelfUnpairRoute> createState() =>
      _SourceSelfUnpairRouteState();
}

class _SourceSelfUnpairRouteState extends ConsumerState<SourceSelfUnpairRoute> {
  final _password = TextEditingController();
  bool _confirming = false;

  void _clearPasswordAfterFrame(SourceSelfUnpairController controller) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          identical(ref.read(sourceSelfUnpairControllerProvider), controller)) {
        _password.clear();
      }
    });
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _back() {
    final controller = ref.read(sourceSelfUnpairControllerProvider);
    if (controller.state.busy ||
        controller.state.error == SourceSelfUnpairError.cleanup) {
      return;
    }
    if (_confirming) {
      controller.cancel();
      _password.clear();
      setState(() => _confirming = false);
    } else {
      controller.cancel();
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sourceSelfUnpairControllerProvider, (previous, controller) {
      final state = controller.state;
      if ((previous != null && !identical(previous, controller)) ||
          state.success ||
          state.invalidated ||
          state.error == SourceSelfUnpairError.cleanup) {
        _clearPasswordAfterFrame(controller);
      }
    });
    final controller = ref.watch(sourceSelfUnpairControllerProvider);
    final state = controller.state;
    if (state.invalidated) {
      return ApprovedPage(
        title: approvedText(context, 'Oturum değişti', 'Session changed'),
        onBack: () => Navigator.of(context).pop(),
        children: [
          Text(
            approvedText(
              context,
              'İşlemi yeni oturumda yeniden aç.',
              'Open this action again in the current session.',
            ),
          ),
        ],
      );
    }
    if (state.success) {
      return PopScope(
        canPop: false,
        child: ApprovedPage(
          title: approvedText(
            context,
            'Bağlantı kaldırıldı',
            'Connection removed',
          ),
          children: [
            Text(
              approvedText(
                context,
                'Yeni eşleştirme için oturum açıp bu telefonu yeniden kaydet.',
                'Sign in and enroll this phone again to start a new pairing.',
              ),
            ),
            ApprovedAction(
              label: approvedText(context, 'Oturum aç', 'Sign in'),
              onPressed: widget.onSignIn,
            ),
          ],
        ),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: ApprovedPage(
        title: approvedText(
          context,
          'Ana Telefon bağlantısını kaldır',
          'Remove Main Phone connection',
        ),
        onBack: state.busy || state.error == SourceSelfUnpairError.cleanup
            ? null
            : _back,
        children: [
          if (!_confirming) ...[
            Text(
              approvedText(
                context,
                'Bu telefonun Kaynak oturumu kapatılır ve yeni etkinlikler alınmaz. Yeniden kullanmak için oturum açıp telefonu yeniden kaydetmelisin.',
                'This Source session will be signed out and new activity will stop. Sign in and enroll this phone again to use it.',
              ),
            ),
            ApprovedAction(
              label: approvedText(context, 'Devam et', 'Continue'),
              destructive: true,
              onPressed: () => setState(() => _confirming = true),
            ),
            TextButton(
              onPressed: _back,
              child: Text(approvedText(context, 'Vazgeç', 'Cancel')),
            ),
          ] else ...[
            Text(
              approvedText(
                context,
                'Devam etmek için parolanı doğrula.',
                'Confirm your password to continue.',
              ),
            ),
            TextField(
              controller: _password,
              obscureText: true,
              enabled: !state.busy,
              decoration: InputDecoration(
                labelText: approvedText(context, 'Parola', 'Password'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (state.error != null)
              Semantics(
                liveRegion: true,
                child: Text(switch (state.error!) {
                  SourceSelfUnpairError.uncertain => approvedText(
                    context,
                    'Sonuç doğrulanamadı. Oturumunu kontrol edip yeniden dene.',
                    'The result could not be confirmed. Check your session and try again.',
                  ),
                  SourceSelfUnpairError.cleanup => approvedText(
                    context,
                    'Sunucu bağlantıyı kaldırdı, ancak bu cihazdaki temizlik tamamlanamadı.',
                    'The server removed the connection, but cleanup on this device could not be completed.',
                  ),
                  SourceSelfUnpairError.unavailable => approvedText(
                    context,
                    'Bu işlem kullanılamıyor. Geçerli oturumunu ve cihaz durumunu kontrol edip yeniden dene.',
                    'This action is unavailable. Check your current session and device status, then try again.',
                  ),
                  SourceSelfUnpairError.denied => approvedText(
                    context,
                    'Bağlantı kaldırılamadı. Parolanı ve bağlantını kontrol edip yeniden dene.',
                    'Could not remove the connection. Check your password and connection, then try again.',
                  ),
                }),
              ),
            if (state.error == SourceSelfUnpairError.cleanup)
              ApprovedAction(
                label: approvedText(
                  context,
                  'Temizlemeyi yeniden dene',
                  'Retry cleanup',
                ),
                onPressed: state.busy ? null : controller.retryCleanup,
                busy: state.busy,
              ),
            ApprovedAction(
              label: approvedText(
                context,
                'Bağlantıyı kaldır',
                'Remove connection',
              ),
              destructive: true,
              busy: state.busy,
              onPressed:
                  _password.text.isEmpty ||
                      state.busy ||
                      state.error == SourceSelfUnpairError.cleanup
                  ? null
                  : () => controller.remove(_password.text),
            ),
            TextButton(
              onPressed:
                  state.busy || state.error == SourceSelfUnpairError.cleanup
                  ? null
                  : _back,
              child: Text(approvedText(context, 'Vazgeç', 'Cancel')),
            ),
          ],
        ],
      ),
    );
  }
}
