import 'package:flutter/material.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

String localActivityTime(BuildContext context, DateTime instant) {
  final local = instant.toLocal();
  final material = MaterialLocalizations.of(context);
  return '${material.formatMediumDate(local)} · '
      '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
}

enum SecurityListState { loading, populated, empty, failed, moreFailed }

enum SessionPresentationStatus { current, active, revoked }

class SessionPresentation {
  const SessionPresentation({
    required this.label,
    required this.lastLogin,
    required this.status,
    this.coarseContext,
  });
  final String label;
  final DateTime lastLogin;
  final SessionPresentationStatus status;

  /// An approved coarse description, never an IP address or raw API payload.
  final String? coarseContext;
}

class ActiveSessionsScreen extends StatelessWidget {
  const ActiveSessionsScreen({
    required this.state,
    required this.sessions,
    required this.onSession,
    required this.onRetry,
    this.lastLogin,
    this.lastLoginUnavailable = false,
    this.onMore,
    this.onBack,
    super.key,
  });
  final SecurityListState state;
  final List<SessionPresentation> sessions;
  final ValueChanged<int> onSession;
  final VoidCallback onRetry;
  final DateTime? lastLogin;
  final bool lastLoginUnavailable;
  final VoidCallback? onMore;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Etkin oturumlar', 'Active sessions'),
    onBack: onBack,
    children: [
      Text(
        approvedText(
          context,
          'Son giriş, en son başarılı girişi gösterir.',
          'Last login shows the most recent successful sign-in.',
        ),
      ),
      if (lastLoginUnavailable)
        Text(
          approvedText(
            context,
            'Son giriş bilgisi alınamadı.',
            'Last login unavailable.',
          ),
        )
      else if (lastLogin != null)
        Text(localActivityTime(context, lastLogin!)),
      const SizedBox(height: 16),
      if (state == SecurityListState.loading)
        const ApprovedSkeleton(shape: SkeletonShape.devices)
      else ...[
        if (state == SecurityListState.failed)
          RecoveryNotice(
            message: approvedText(
              context,
              'Oturumlar yüklenemedi.',
              'Couldn’t load sessions.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: onRetry,
          ),
        if (state == SecurityListState.empty)
          Text(
            approvedText(
              context,
              'Başka etkin oturum yok.',
              'No other active sessions.',
            ),
          ),
        if (state != SecurityListState.failed)
          for (var index = 0; index < sessions.length; index++)
            MergeSemantics(
              child: ApprovedRow(
                title: sessions[index].label,
                icon: Icons.phone_android,
                description: localActivityTime(
                  context,
                  sessions[index].lastLogin,
                ),
                status: Text(_sessionStatus(context, sessions[index].status)),
                action: approvedText(
                  context,
                  'Ayrıntıları gör',
                  'View details',
                ),
                onAction: () => onSession(index),
              ),
            ),
        if (state == SecurityListState.moreFailed)
          RecoveryNotice(
            message: approvedText(
              context,
              'Daha fazla oturum yüklenemedi.',
              'Couldn’t load more sessions.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: onRetry,
          ),
        if (state == SecurityListState.populated && onMore != null)
          ApprovedAction(
            label: approvedText(context, 'Daha fazla göster', 'Load more'),
            onPressed: onMore!,
          ),
      ],
    ],
  );
}

String _sessionStatus(BuildContext context, SessionPresentationStatus status) =>
    switch (status) {
      SessionPresentationStatus.current => approvedText(
        context,
        'Bu oturum',
        'This session',
      ),
      SessionPresentationStatus.active => approvedText(
        context,
        'Etkin',
        'Active',
      ),
      SessionPresentationStatus.revoked => approvedText(
        context,
        'Sonlandırıldı',
        'Revoked',
      ),
    };

class SessionDetailScreen extends StatelessWidget {
  const SessionDetailScreen({
    required this.session,
    required this.onRevoke,
    this.onBack,
    this.failed = false,
    this.processing = false,
    super.key,
  });
  final SessionPresentation session;
  final VoidCallback onRevoke;
  final VoidCallback? onBack;
  final bool failed;
  final bool processing;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Oturum ayrıntısı', 'Session detail'),
    onBack: onBack,
    children: [
      Text(session.label, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 16),
      Text(_sessionStatus(context, session.status)),
      Text(localActivityTime(context, session.lastLogin)),
      if (session.coarseContext != null) Text(session.coarseContext!),
      if (failed)
        RecoveryNotice(
          message: approvedText(
            context,
            'Oturum sonlandırılamadı.',
            'Couldn’t revoke the session.',
          ),
        ),
      if (session.status != SessionPresentationStatus.revoked)
        ApprovedAction(
          label: approvedText(context, 'Oturumu sonlandır', 'Revoke session'),
          busy: processing,
          onPressed: () => showDialog<void>(
            context: context,
            builder: (dialogContext) => SecurityConfirmationDialog(
              title: approvedText(
                context,
                'Oturumu sonlandır?',
                'Revoke session?',
              ),
              consequences: session.status == SessionPresentationStatus.current
                  ? approvedText(
                      context,
                      'Bu telefonda çıkış yapılacak.',
                      'You will be signed out on this phone.',
                    )
                  : approvedText(
                      context,
                      'Bu oturumdaki telefon yeniden giriş yapmalı.',
                      'The phone using this session will need to sign in again.',
                    ),
              confirmLabel: approvedText(
                context,
                'Oturumu sonlandır',
                'Revoke session',
              ),
              onCancel: () => Navigator.pop(dialogContext),
              onConfirm: () {
                Navigator.pop(dialogContext);
                onRevoke();
              },
            ),
          ),
        ),
    ],
  );
}

enum SecurityActivityKind {
  signIn,
  signOut,
  deviceRegistered,
  deviceRemoved,
  pairingCompleted,
  pairingRejected,
  keysUpdated,
  securityCheck,
}

class SecurityActivityPresentation {
  const SecurityActivityPresentation({
    required this.kind,
    required this.occurredAt,
    this.deviceLabel,
    this.reasonCode,
    this.correlationId,
  });
  final SecurityActivityKind kind;
  final DateTime occurredAt;
  final String? deviceLabel;
  final String? reasonCode;
  final String? correlationId;
}

class SecurityActivityScreen extends StatelessWidget {
  const SecurityActivityScreen({
    required this.state,
    required this.events,
    required this.onRetry,
    this.onMore,
    this.onBack,
    super.key,
  });
  final SecurityListState state;
  final List<SecurityActivityPresentation> events;
  final VoidCallback onRetry;
  final VoidCallback? onMore;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'Güvenlik etkinliği', 'Security activity'),
    onBack: onBack,
    children: [
      if (state == SecurityListState.loading)
        const ApprovedSkeleton()
      else ...[
        if (state == SecurityListState.failed)
          RecoveryNotice(
            message: approvedText(
              context,
              'Güvenlik etkinliği yüklenemedi.',
              'Couldn’t load security activity.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: onRetry,
          ),
        if (state == SecurityListState.empty)
          Text(
            approvedText(
              context,
              'Henüz güvenlik etkinliği yok.',
              'No security activity yet.',
            ),
          ),
        if (state != SecurityListState.failed)
          for (final event in events)
            ApprovedRow(
              title: _title(context, event.kind),
              icon: Icons.shield_outlined,
              description: [
                if (event.deviceLabel != null) event.deviceLabel!,
                localActivityTime(context, event.occurredAt),
                if (event.reasonCode != null)
                  _reason(context, event.reasonCode!),
                if (event.correlationId != null) event.correlationId!,
              ].join('\n'),
            ),
        if (state == SecurityListState.moreFailed)
          RecoveryNotice(
            message: approvedText(
              context,
              'Daha fazla güvenlik etkinliği yüklenemedi.',
              'Couldn’t load more security activity.',
            ),
            action: approvedText(context, 'Yeniden dene', 'Retry'),
            onAction: onRetry,
          ),
        if (state == SecurityListState.populated && onMore != null)
          ApprovedAction(
            label: approvedText(context, 'Daha fazla göster', 'Load more'),
            onPressed: onMore!,
          ),
      ],
    ],
  );

  String _reason(BuildContext context, String code) {
    final (tr, en) = switch (code) {
      'VALIDATION_FAILED' => ('Doğrulama başarısız', 'Validation failed'),
      'AUTH_INVALID_CREDENTIALS' => (
        'Giriş bilgileri geçersiz',
        'Invalid credentials',
      ),
      'AUTH_FORBIDDEN' => ('İşleme izin verilmedi', 'Action not permitted'),
      'AUTH_SESSION_EXPIRED' => ('Oturumun süresi doldu', 'Session expired'),
      'DEVICE_REVOKED' => ('Cihaz erişimi kaldırıldı', 'Device access revoked'),
      'DEVICE_NOT_FOUND' => ('Cihaz bulunamadı', 'Device not found'),
      'DEVICE_LIMIT_REACHED' => (
        'Cihaz sınırına ulaşıldı',
        'Device limit reached',
      ),
      'DEVICE_ROLE_CONFLICT' => (
        'Cihaz rolü uyuşmazlığı',
        'Device role conflict',
      ),
      'PAIRING_STATE_INVALID' => (
        'Eşleştirme durumu geçersiz',
        'Invalid pairing state',
      ),
      'PAIRING_CODE_USED' => (
        'Eşleştirme kodu kullanılmış',
        'Pairing code already used',
      ),
      'PAIRING_CODE_INVALID' => (
        'Eşleştirme kodu geçersiz',
        'Invalid pairing code',
      ),
      'PAIRING_CODE_EXPIRED' => (
        'Eşleştirme kodunun süresi doldu',
        'Pairing code expired',
      ),
      'PAIRING_PROOF_INVALID' => (
        'Eşleştirme doğrulaması geçersiz',
        'Invalid pairing proof',
      ),
      'PAIRING_NOT_FOUND' => ('Eşleştirme bulunamadı', 'Pairing not found'),
      'SERVICE_UNAVAILABLE' => ('Hizmet kullanılamıyor', 'Service unavailable'),
      'SIGN_OUT' => ('Çıkış yapıldı', 'Signed out'),
      'USER_REVOKED' => (
        'Kullanıcı tarafından sonlandırıldı',
        'Revoked by user',
      ),
      'SECURITY_INVALIDATION' => (
        'Güvenlik nedeniyle geçersiz kılındı',
        'Invalidated for security',
      ),
      'EXPIRED' => ('Süresi doldu', 'Expired'),
      'RELAY_POLICY_REJECTED' => (
        'İletim politikası reddetti',
        'Rejected by relay policy',
      ),
      'REPLAY_CONFLICT' => ('Tekrar isteği uyuşmazlığı', 'Replay conflict'),
      'KEY_VERSION_INVALID' => (
        'Anahtar sürümü geçersiz',
        'Invalid key version',
      ),
      'KEY_ROTATION_CONFLICT' => (
        'Anahtar yenileme uyuşmazlığı',
        'Key rotation conflict',
      ),
      'KEY_ROTATION_NOT_DUE' => (
        'Anahtar yenileme zamanı gelmedi',
        'Key rotation not due',
      ),
      'KEY_CONTINUITY_INVALID' => (
        'Anahtar sürekliliği geçersiz',
        'Invalid key continuity',
      ),
      'KEY_ACK_NOT_REQUIRED' => (
        'Anahtar onayı gerekmiyor',
        'Key acknowledgment not required',
      ),
      'KEY_RECOVERY_REQUIRED' => (
        'Anahtar kurtarma gerekiyor',
        'Key recovery required',
      ),
      'KEY_ACK_INVALID' => (
        'Anahtar onayı geçersiz',
        'Invalid key acknowledgment',
      ),
      'KEY_ROTATION_NOT_FOUND' => (
        'Anahtar yenileme bulunamadı',
        'Key rotation not found',
      ),
      _ => ('Neden kullanılamıyor', 'Reason unavailable'),
    };
    return approvedText(context, tr, en);
  }

  String _title(BuildContext context, SecurityActivityKind kind) {
    final (tr, en) = switch (kind) {
      SecurityActivityKind.signIn => ('Başarılı giriş', 'Successful sign-in'),
      SecurityActivityKind.signOut => ('Çıkış yapıldı', 'Signed out'),
      SecurityActivityKind.deviceRegistered => (
        'Telefon kaydedildi',
        'Phone registered',
      ),
      SecurityActivityKind.deviceRemoved => (
        'Telefon kaldırıldı',
        'Phone removed',
      ),
      SecurityActivityKind.pairingCompleted => (
        'Eşleştirme tamamlandı',
        'Pairing completed',
      ),
      SecurityActivityKind.pairingRejected => (
        'Eşleştirme reddedildi',
        'Pairing rejected',
      ),
      SecurityActivityKind.keysUpdated => (
        'Güvenlik anahtarları güncellendi',
        'Security keys updated',
      ),
      SecurityActivityKind.securityCheck => (
        'Güvenlik kontrolü',
        'Security check',
      ),
    };
    return approvedText(context, tr, en);
  }
}

enum MainReplacementStep {
  existingMain,
  consequences,
  finalConfirmation,
  ready,
}

class MainReplacementScreen extends StatelessWidget {
  const MainReplacementScreen({
    required this.step,
    required this.onContinue,
    required this.onCancel,
    this.processing = false,
    this.failed = false,
    this.returningMain = false,
    super.key,
  });
  final MainReplacementStep step;
  final VoidCallback onContinue;
  final VoidCallback onCancel;
  final bool processing;
  final bool failed;
  final bool returningMain;

  @override
  Widget build(BuildContext context) {
    final title = switch (step) {
      MainReplacementStep.existingMain => approvedText(
        context,
        'Bu hesapta zaten bir Ana Telefon var',
        'This account already has a Main Phone',
      ),
      MainReplacementStep.consequences ||
      MainReplacementStep.finalConfirmation => approvedText(
        context,
        'Ana Telefonu değiştirmek üzeresin',
        'You’re about to replace your Main Phone',
      ),
      MainReplacementStep.ready => approvedText(
        context,
        'Ana Telefon hazır',
        'Main Phone is ready',
      ),
    };
    return ApprovedPage(
      title: title,
      children: [
        Text(switch (step) {
          MainReplacementStep.existingMain => approvedText(
            context,
            'Güvenliğin için aynı anda yalnızca bir Ana Telefon etkin olabilir.',
            'For your security, only one Main Phone can be active at a time.',
          ),
          MainReplacementStep.consequences ||
          MainReplacementStep.finalConfirmation => approvedText(
            context,
            'Eski Ana Telefon çıkış yapacak ve tüm Kaynak Telefon bağlantıları kaldırılacak. Kaynakları yeniden eşleştirmen gerekecek.',
            'The old Main Phone will be signed out and all Source connections will be removed. You’ll need to pair your Sources again.',
          ),
          MainReplacementStep.ready =>
            returningMain
                ? approvedText(
                    context,
                    'Kaynak Telefonlarını yönetebilirsin.',
                    'You can manage your Source Phones.',
                  )
                : approvedText(
                    context,
                    'İlk Kaynak Telefonunu ekle.',
                    'Add your first Source Phone.',
                  ),
        }),
        if (failed)
          RecoveryNotice(
            message: approvedText(
              context,
              'İşlem tamamlanamadı. Tekrar dene.',
              'The action couldn’t be completed. Try again.',
            ),
          ),
        ApprovedAction(
          label: step == MainReplacementStep.ready
              ? approvedText(context, 'Cihazları yönet', 'Manage devices')
              : approvedText(
                  context,
                  'Ana Telefonu değiştir',
                  'Replace Main Phone',
                ),
          onPressed: onContinue,
          busy: processing,
          destructive: step == MainReplacementStep.finalConfirmation,
        ),
        TextButton(
          onPressed: processing ? null : onCancel,
          child: Text(
            step == MainReplacementStep.existingMain
                ? approvedText(
                    context,
                    'Mevcut Ana ile devam et',
                    'Keep current Main',
                  )
                : approvedText(context, 'Geri', 'Back'),
          ),
        ),
      ],
    );
  }
}

/// R05 / X07. A successful password entry is not assumed locally: the caller
/// must supply processing/failure and advance only after reauthentication.
class ReauthenticationScreen extends StatefulWidget {
  const ReauthenticationScreen({
    required this.onSubmit,
    required this.onCancel,
    this.processing = false,
    this.failed = false,
    this.failureMessage,
    super.key,
  });
  final ValueChanged<String> onSubmit;
  final VoidCallback onCancel;
  final bool processing;
  final bool failed;
  final String? failureMessage;

  @override
  State<ReauthenticationScreen> createState() => _ReauthenticationScreenState();
}

class _ReauthenticationScreenState extends State<ReauthenticationScreen> {
  final _password = TextEditingController();
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(
      context,
      'Devam etmek için parolanı doğrula.',
      'Confirm your password to continue.',
    ),
    children: [
      AuthTextField(
        controller: _password,
        password: true,
        enabled: !widget.processing,
        label: approvedText(context, 'Parola', 'Password'),
        errorText: widget.failed
            ? widget.failureMessage ??
                  approvedText(
                    context,
                    'Parola doğrulanamadı.',
                    'Couldn’t confirm your password.',
                  )
            : null,
        onChanged: (_) => setState(() {}),
      ),
      ApprovedAction(
        label: approvedText(context, 'Devam et', 'Continue'),
        onPressed: _password.text.isEmpty
            ? null
            : () => widget.onSubmit(_password.text),
        busy: widget.processing,
      ),
      TextButton(
        onPressed: widget.processing ? null : widget.onCancel,
        child: Text(approvedText(context, 'Vazgeç', 'Cancel')),
      ),
    ],
  );
}
