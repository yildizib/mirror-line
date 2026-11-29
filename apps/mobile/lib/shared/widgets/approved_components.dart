import 'package:flutter/material.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';

String approvedText(BuildContext context, String tr, String en) =>
    Localizations.localeOf(context).languageCode == 'tr' ? tr : en;

/// Single-column surface shared by the approved screen families. Actions live
/// in the scrollable content so large text and the keyboard cannot cover them.
class ApprovedPage extends StatelessWidget {
  const ApprovedPage({
    required this.title,
    required this.children,
    this.onBack,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onBack != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onBack,
                      icon: const Icon(Icons.arrow_back),
                      label: Text(approvedText(context, 'Geri', 'Back')),
                    ),
                  ),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 24),
                ...children,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class ApprovedAction extends StatelessWidget {
  const ApprovedAction({
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.destructive = false,
    super.key,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool destructive;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: FilledButton(
      onPressed: busy ? null : onPressed,
      style: destructive
          ? FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            )
          : null,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          if (busy)
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: approvedText(
                  context,
                  'İşlem sürüyor',
                  'Working',
                ),
              ),
            ),
          Text(label, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

/// Divider-based rows remain readable at 200% without a fixed-height trailing
/// status. Status and actions wrap below content rather than competing for width.
class ApprovedRow extends StatelessWidget {
  const ApprovedRow({
    required this.title,
    required this.icon,
    this.description,
    this.status,
    this.action,
    this.onAction,
    super.key,
  });
  final String title;
  final IconData icon;
  final String? description;
  final Widget? status;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(icon)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  if (description != null) ...[
                    const SizedBox(height: 8),
                    Text(description!),
                  ],
                  if (status != null) ...[const SizedBox(height: 8), status!],
                  if (action != null)
                    TextButton(onPressed: onAction, child: Text(action!)),
                ],
              ),
            ),
          ],
        ),
      ),
      const Divider(height: 1),
    ],
  );
}

enum ApprovedStatus { active, limited, disabled, needsAttention, unavailable }

class FeatureStatusLabel extends StatelessWidget {
  const FeatureStatusLabel(this.status, {super.key});
  final ApprovedStatus status;

  @override
  Widget build(BuildContext context) {
    final (tr, en, icon) = switch (status) {
      ApprovedStatus.active => ('Etkin', 'Active', Icons.check_circle_outline),
      ApprovedStatus.limited => ('Kısıtlı', 'Limited', Icons.info_outline),
      ApprovedStatus.disabled => (
        'Kapalı',
        'Disabled',
        Icons.pause_circle_outline,
      ),
      ApprovedStatus.needsAttention => (
        'Dikkat gerekiyor',
        'Needs attention',
        Icons.warning_amber,
      ),
      ApprovedStatus.unavailable => (
        'Kullanılamıyor',
        'Unavailable',
        Icons.block,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          ExcludeSemantics(child: Icon(icon, size: 20)),
          const SizedBox(width: 8),
          Expanded(child: Text(approvedText(context, tr, en))),
        ],
      ),
    );
  }
}

enum SkeletonShape { form, events, devices, conversation }

class ApprovedSkeleton extends StatelessWidget {
  const ApprovedSkeleton({this.shape = SkeletonShape.events, super.key});
  final SkeletonShape shape;

  @override
  Widget build(BuildContext context) => Semantics(
    label: approvedText(context, 'Yükleniyor…', 'Loading…'),
    liveRegion: true,
    child: ExcludeSemantics(
      child: Column(
        children: List.generate(
          3,
          (index) => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Align(
              alignment: shape == SkeletonShape.conversation && index.isOdd
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: shape == SkeletonShape.conversation ? .75 : 1,
                child: Container(
                  height: switch (shape) {
                    SkeletonShape.form => 52,
                    SkeletonShape.devices => 72,
                    SkeletonShape.events || SkeletonShape.conversation => 88,
                  },
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class RecoveryNotice extends StatelessWidget {
  const RecoveryNotice({
    required this.message,
    this.action,
    this.onAction,
    this.warning = true,
    super.key,
  });
  final String message;
  final String? action;
  final VoidCallback? onAction;
  final bool warning;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InlineMessage(
        message: message,
        tone: warning ? MessageTone.warning : MessageTone.error,
      ),
      if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
    ],
  );
}

enum SyncNoticeState { synchronizing, delayed, mailboxExpired, securityCheck }

class SyncStatusNotice extends StatelessWidget {
  const SyncStatusNotice({
    required this.state,
    required this.onResolve,
    super.key,
  });
  final SyncNoticeState state;
  final VoidCallback onResolve;

  @override
  Widget build(BuildContext context) {
    final (tr, en) = switch (state) {
      SyncNoticeState.synchronizing => ('Eşitleniyor…', 'Synchronizing…'),
      SyncNoticeState.delayed => (
        'Eşitleme gecikti. Daha önce yüklenen içerik gösteriliyor.',
        'Sync is delayed. Showing previously loaded content.',
      ),
      SyncNoticeState.mailboxExpired => (
        'Yedi gün içinde alınmayan etkinliklerin süresi doldu.',
        'Activity not received within seven days has expired.',
      ),
      SyncNoticeState.securityCheck => (
        'Eşitlemeye devam etmeden önce güvenlik kontrolü gerekiyor.',
        'A security check is needed before sync can continue.',
      ),
    };
    return RecoveryNotice(
      message: approvedText(context, tr, en),
      action: state == SyncNoticeState.synchronizing
          ? null
          : approvedText(context, 'Ayrıntıları gör', 'View details'),
      onAction: onResolve,
    );
  }
}

/// No primary destructive focus; the safe action is first and autofocuses.
class SecurityConfirmationDialog extends StatelessWidget {
  const SecurityConfirmationDialog({
    required this.title,
    required this.consequences,
    required this.confirmLabel,
    required this.onConfirm,
    required this.onCancel,
    this.processing = false,
    this.failed = false,
    this.destructive = true,
    super.key,
  });
  final String title;
  final String consequences;
  final String confirmLabel;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final bool processing;
  final bool failed;
  final bool destructive;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(title),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(consequences),
        if (failed) ...[
          const SizedBox(height: 12),
          InlineMessage(
            message: approvedText(
              context,
              'İşlem tamamlanamadı. Tekrar dene.',
              'The action couldn’t be completed. Try again.',
            ),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        autofocus: true,
        onPressed: processing ? null : onCancel,
        child: Text(approvedText(context, 'Vazgeç', 'Cancel')),
      ),
      ApprovedAction(
        label: confirmLabel,
        onPressed: onConfirm,
        busy: processing,
        destructive: destructive,
      ),
    ],
  );
}
