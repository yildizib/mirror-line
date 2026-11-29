import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// A local summary only; it does not inspect or verify delivery.
class PassiveDiagnosticsRoute extends StatefulWidget {
  const PassiveDiagnosticsRoute({required this.role, super.key});

  final SettingsRole role;

  @override
  State<PassiveDiagnosticsRoute> createState() =>
      _PassiveDiagnosticsRouteState();
}

class _PassiveDiagnosticsRouteState extends State<PassiveDiagnosticsRoute> {
  bool _busy = false;
  bool _failed = false;
  String? _copiedReport;
  String? _currentReport;
  int _reportVersion = 0;

  Future<void> _copy(String report, int version) async {
    if (!mounted ||
        _busy ||
        version != _reportVersion ||
        report != _currentReport) {
      return;
    }
    setState(() {
      _busy = true;
      _failed = false;
      _copiedReport = null;
    });
    var copied = false;
    try {
      await Clipboard.setData(ClipboardData(text: report));
      copied = true;
    } catch (_) {
      // Clipboard failures must not be reported as successful copies.
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (version == _reportVersion) {
        _copiedReport = copied ? report : null;
        _failed = !copied;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isTurkish = Localizations.localeOf(context).languageCode == 'tr';
    final role = widget.role == SettingsRole.main
        ? approvedText(context, 'Ana Telefon', 'Main Phone')
        : approvedText(context, 'Kaynak Telefon', 'Source Phone');
    final report = isTurkish
        ? 'Rol: $role\nDil: Türkçe\nAktarım ve teslim: Doğrulanmadı'
        : 'Role: $role\nLanguage: English\n'
              'Forwarding and delivery: Not verified';
    if (_currentReport != report) {
      _currentReport = report;
      _reportVersion++;
      _copiedReport = null;
      _failed = false;
    }
    final reportVersion = _reportVersion;

    return ApprovedPage(
      title: SettingsDestination.diagnostics.title(context),
      onBack: () => Navigator.of(context).pop(),
      children: [
        Text(
          approvedText(
            context,
            'Bu yerel rapor telefon rolünü, geçerli dili ve aktarım ile '
                'teslimin doğrulanmadığı bilgisini içerir.',
            'This local report contains the phone role, current language, '
                'and a statement that forwarding and delivery are not verified.',
          ),
        ),
        const SizedBox(height: 16),
        Text(report, key: const ValueKey('passive-diagnostics-report')),
        ApprovedAction(
          label: approvedText(context, 'Raporu kopyala', 'Copy report'),
          onPressed: () => _copy(report, reportVersion),
          busy: _busy,
        ),
        if (_failed)
          RecoveryNotice(
            message: approvedText(
              context,
              'Rapor kopyalanamadı.',
              'Could not copy report.',
            ),
            warning: false,
          ),
        if (_copiedReport == report)
          InlineMessage(
            message: approvedText(
              context,
              'Rapor kopyalandı.',
              'Report copied.',
            ),
            tone: MessageTone.success,
          ),
      ],
    );
  }
}
