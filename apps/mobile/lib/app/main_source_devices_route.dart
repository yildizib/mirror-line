import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/ui/account_device_screens.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart';
import 'package:mirrorline/features/account/ui_service/source_removal_controller.dart';
import 'package:mirrorline/features/home/ui/main_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

enum _SourcePage { list, detail, warning, reauthenticate }

/// Main-only management of server-registered Source Phones.
class MainSourceDevicesRoute extends ConsumerStatefulWidget {
  const MainSourceDevicesRoute({super.key});

  @override
  ConsumerState<MainSourceDevicesRoute> createState() =>
      _MainSourceDevicesRouteState();
}

class _MainSourceDevicesRouteState
    extends ConsumerState<MainSourceDevicesRoute> {
  _SourcePage _page = _SourcePage.list;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(sourceRemovalControllerProvider).load();
    });
  }

  void _back() {
    final controller = ref.read(sourceRemovalControllerProvider);
    if (controller.state.busy) return;
    switch (_page) {
      case _SourcePage.list:
        Navigator.of(context).pop();
      case _SourcePage.detail:
        controller.cancel();
        setState(() => _page = _SourcePage.list);
      case _SourcePage.warning:
        setState(() => _page = _SourcePage.detail);
      case _SourcePage.reauthenticate:
        setState(() => _page = _SourcePage.warning);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(sourceRemovalControllerProvider);
    final state = controller.state;
    if (state.invalidated) {
      return ApprovedPage(
        title: approvedText(context, 'Kaynak Telefonlar', 'Source Phones'),
        onBack: () => Navigator.of(context).pop(),
        children: [
          Text(
            approvedText(
              context,
              'Hesap oturumu değişti. Cihazları yeniden açın.',
              'Account session changed. Open devices again.',
            ),
          ),
        ],
      );
    }
    final selected = state.selected;
    final name =
        selected?.displayName ?? approvedText(context, 'Telefon', 'Phone');
    return PopScope(
      canPop: _page == _SourcePage.list && !state.busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: switch (_page) {
        _SourcePage.list => RegisteredDevicesScreen(
          devices: state.devices,
          loading: state.loading,
          onRetry: controller.load,
          onBack: _back,
          onOpen: (device) {
            controller.select(device);
            if (controller.state.selected != null) {
              setState(() => _page = _SourcePage.detail);
            }
          },
        ),
        _SourcePage.detail => ApprovedPage(
          title: name,
          onBack: _back,
          children: [
            Text(
              approvedText(
                context,
                'Özellik durumu ve son etkinlik kullanılamıyor.',
                'Feature status and last activity are unavailable.',
              ),
            ),
            const SizedBox(height: 24),
            ApprovedAction(
              label: approvedText(
                context,
                'Bağlantıyı kaldır',
                'Remove connection',
              ),
              destructive: true,
              onPressed: () => setState(() => _page = _SourcePage.warning),
            ),
          ],
        ),
        _SourcePage.warning => RemoveSourceScreen(
          name: name,
          onCancel: _back,
          onConfirm: () => setState(() => _page = _SourcePage.reauthenticate),
        ),
        _SourcePage.reauthenticate => ReauthenticationScreen(
          processing: state.busy,
          failed: state.failed,
          failureMessage: approvedText(
            context,
            'Bağlantı kaldırılamadı. Parolanı ve bağlantını kontrol edip yeniden dene.',
            'Couldn’t remove the connection. Check your password and connection, then try again.',
          ),
          onCancel: _back,
          onSubmit: (password) async {
            final success = await controller.remove(password);
            if (mounted && success) {
              setState(() => _page = _SourcePage.list);
              ScaffoldMessenger.of(this.context).showSnackBar(
                SnackBar(
                  content: Text(
                    approvedText(
                      this.context,
                      'Kaynak bağlantısı kaldırıldı.',
                      'Source connection removed.',
                    ),
                  ),
                ),
              );
            }
          },
        ),
      },
    );
  }
}
