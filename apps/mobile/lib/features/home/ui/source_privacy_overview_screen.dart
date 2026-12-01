import 'package:flutter/material.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Describes Source sharing without claiming unsupported per-category controls.
class SourcePrivacyOverviewScreen extends StatelessWidget {
  const SourcePrivacyOverviewScreen({
    required this.onBack,
    required this.onApps,
    super.key,
  });

  final VoidCallback onBack;
  final VoidCallback onApps;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Gizlilik', 'Privacy'),
    onBack: onBack,
    children: [
      Text(
        approvedText(
          context,
          'İzinler ve bağlantı hazır olduğunda Kaynak Telefon şu bilgileri Ana Telefonla paylaşabilir. Bu kategoriler için ayrı paylaşım kontrolleri bu sürümde kullanılamıyor.',
          'When permissions and the connection are ready, the Source Phone can share the following with the Main Phone. Separate sharing controls for these categories are unavailable in this version.',
        ),
      ),
      for (final capability in [
        SourceCapability.calls,
        SourceCapability.sms,
        SourceCapability.apps,
      ])
        ApprovedRow(
          title: capability.title(context),
          description: capability.rationale(context),
          icon: capability.icon,
        ),
      ApprovedRow(
        title: approvedText(context, 'Seçili uygulamalar', 'Selected apps'),
        icon: Icons.apps,
        action: approvedText(context, 'Uygulamaları seç', 'Choose apps'),
        onAction: onApps,
      ),
      ApprovedRow(
        title: approvedText(context, 'İçerik gizliliği', 'Content privacy'),
        description: approvedText(
          context,
          'İçerik gizliliği kontrolleri bu sürümde kullanılamıyor.',
          'Content privacy controls are unavailable in this version.',
        ),
        icon: Icons.visibility_off_outlined,
        status: const FeatureStatusLabel(ApprovedStatus.unavailable),
      ),
    ],
  );
}
