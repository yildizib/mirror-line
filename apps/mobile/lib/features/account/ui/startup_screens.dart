import 'package:flutter/material.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class AccountLaunchScreen extends StatelessWidget {
  const AccountLaunchScreen({this.slow = false, super.key});
  final bool slow;

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: 'MirrorLine',
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          approvedText(
            context,
            'MirrorLine hazırlanıyor…',
            'Preparing MirrorLine…',
          ),
        ),
      ),
      const SizedBox(height: 24),
      const ApprovedSkeleton(shape: SkeletonShape.form),
      if (slow)
        Text(
          approvedText(
            context,
            'Başlangıç beklenenden uzun sürüyor.',
            'Startup is taking longer than expected.',
          ),
        ),
    ],
  );
}

enum ChangeEmailPresentation {
  idle,
  invalid,
  alreadyUsed,
  offline,
  failed,
  submitting,
}

class ChangeRegistrationEmailScreen extends StatefulWidget {
  const ChangeRegistrationEmailScreen({
    required this.state,
    required this.onSubmit,
    required this.onBack,
    this.email = '',
    super.key,
  });
  final ChangeEmailPresentation state;
  final String email;
  final ValueChanged<String> onSubmit;
  final VoidCallback onBack;

  @override
  State<ChangeRegistrationEmailScreen> createState() =>
      _ChangeRegistrationEmailScreenState();
}

class _ChangeRegistrationEmailScreenState
    extends State<ChangeRegistrationEmailScreen> {
  late final _email = TextEditingController(text: widget.email);
  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ApprovedPage(
    title: approvedText(context, 'E-postayı değiştir', 'Change email'),
    onBack: widget.state == ChangeEmailPresentation.submitting
        ? null
        : widget.onBack,
    children: [
      AuthTextField(
        controller: _email,
        label: approvedText(context, 'E-posta', 'Email'),
        keyboardType: TextInputType.emailAddress,
        enabled: widget.state != ChangeEmailPresentation.submitting,
        errorText: switch (widget.state) {
          ChangeEmailPresentation.invalid => approvedText(
            context,
            'Geçerli bir e-posta adresi gir.',
            'Enter a valid email address.',
          ),
          ChangeEmailPresentation.alreadyUsed => approvedText(
            context,
            'Bu e-postayla oluşturulmuş bir hesap var.',
            'An account already exists for this email.',
          ),
          _ => null,
        },
        onChanged: (_) => setState(() {}),
      ),
      if (widget.state == ChangeEmailPresentation.offline ||
          widget.state == ChangeEmailPresentation.failed)
        Semantics(
          liveRegion: true,
          child: Text(
            widget.state == ChangeEmailPresentation.offline
                ? approvedText(
                    context,
                    'Bağlantını kontrol edip tekrar dene.',
                    'Check your connection and try again.',
                  )
                : approvedText(
                    context,
                    'Bir sorun oluştu. Tekrar dene.',
                    'Something went wrong. Try again.',
                  ),
          ),
        ),
      ApprovedAction(
        label: approvedText(context, 'Kaydet', 'Save'),
        busy: widget.state == ChangeEmailPresentation.submitting,
        onPressed:
            _email.text.trim().isEmpty ||
                widget.state == ChangeEmailPresentation.submitting
            ? null
            : () => widget.onSubmit(_email.text.trim()),
      ),
    ],
  );
}
