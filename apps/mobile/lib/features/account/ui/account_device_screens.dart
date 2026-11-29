import 'package:flutter/material.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/ui/security_screens.dart'
    show localActivityTime;
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Displays registration metadata only, not live connection information.
class RegisteredDevicesScreen extends StatelessWidget {
  const RegisteredDevicesScreen({
    required this.devices,
    required this.loading,
    required this.onRetry,
    required this.onBack,
    required this.onOpen,
    super.key,
  });

  final List<RegisteredDeviceView>? devices;
  final bool loading;
  final VoidCallback onRetry;
  final VoidCallback onBack;
  final ValueChanged<RegisteredDeviceView> onOpen;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Kayıtlı cihazlar', 'Registered devices'),
    onBack: onBack,
    children: [
      _registrationExplanation(context),
      const SizedBox(height: 16),
      if (loading)
        const ApprovedSkeleton(shape: SkeletonShape.devices)
      else if (devices == null)
        RecoveryNotice(
          message: approvedText(
            context,
            'Cihazlar yüklenemedi.',
            'Couldn’t load devices.',
          ),
          action: approvedText(context, 'Yeniden dene', 'Retry'),
          onAction: onRetry,
        )
      else if (devices!.isEmpty)
        Text(
          approvedText(context, 'Kayıtlı cihaz yok.', 'No registered devices.'),
        )
      else
        for (final device in devices!)
          MergeSemantics(
            child: ApprovedRow(
              title: _deviceName(context, device),
              icon: Icons.phone_android,
              description: _role(context, device.role),
              status: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_registrationStatus(context, device.status)),
                  if (device.isCurrentDevice)
                    Text(approvedText(context, 'Bu cihaz', 'This device')),
                  Text(_createdAt(context, device.createdAt)),
                ],
              ),
              action: approvedText(context, 'Ayrıntıları gör', 'View details'),
              onAction: () => onOpen(device),
            ),
          ),
    ],
  );
}

class RegisteredDeviceDetailScreen extends StatelessWidget {
  const RegisteredDeviceDetailScreen({
    required this.device,
    required this.onBack,
    super.key,
  });

  final RegisteredDeviceView device;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Cihaz ayrıntıları', 'Device details'),
    onBack: onBack,
    children: [
      _registrationExplanation(context),
      const SizedBox(height: 16),
      ApprovedRow(
        title: _deviceName(context, device),
        icon: Icons.phone_android,
        description: _role(context, device.role),
        status: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_registrationStatus(context, device.status)),
            if (device.isCurrentDevice)
              Text(approvedText(context, 'Bu cihaz', 'This device')),
            Text(_createdAt(context, device.createdAt)),
          ],
        ),
      ),
    ],
  );
}

Widget _registrationExplanation(BuildContext context) => Text(
  approvedText(
    context,
    'Kayıt durumu cihazın şu anda bağlı olduğunu göstermez.',
    'Registration status does not indicate a current connection.',
  ),
);

String _deviceName(BuildContext context, RegisteredDeviceView device) =>
    device.displayName ?? approvedText(context, 'Telefon', 'Phone');

String _role(BuildContext context, RegisteredDeviceRole role) => switch (role) {
  RegisteredDeviceRole.main => approvedText(
    context,
    'Ana telefon',
    'Main phone',
  ),
  RegisteredDeviceRole.source => approvedText(
    context,
    'Kaynak telefon',
    'Source phone',
  ),
  RegisteredDeviceRole.unknown => approvedText(
    context,
    'Bilinmeyen rol',
    'Unknown role',
  ),
};

String _registrationStatus(
  BuildContext context,
  RegisteredDeviceStatus status,
) {
  final value = switch (status) {
    RegisteredDeviceStatus.active => approvedText(context, 'Etkin', 'Active'),
    RegisteredDeviceStatus.pending => approvedText(
      context,
      'Beklemede',
      'Pending',
    ),
    RegisteredDeviceStatus.retired => approvedText(
      context,
      'Kayıttan çıkarıldı',
      'Retired',
    ),
    RegisteredDeviceStatus.revoked => approvedText(
      context,
      'İptal edildi',
      'Revoked',
    ),
    RegisteredDeviceStatus.unknown => approvedText(
      context,
      'Bilinmiyor',
      'Unknown',
    ),
  };
  return '${approvedText(context, 'Kayıt durumu', 'Registration status')}: $value';
}

String _createdAt(BuildContext context, DateTime date) =>
    '${approvedText(context, 'Kayıt tarihi', 'Registered')}: '
    '${localActivityTime(context, date)}';
