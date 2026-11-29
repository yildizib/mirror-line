import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/terms_document.dart';
import 'package:mirrorline/features/account/ui/widgets/auth_widgets.dart';
import 'package:mirrorline/features/account/ui_service/terms_document_controller.dart';
import 'package:mirrorline/l10n/app_localizations.dart';

class TermsDocumentScreen extends ConsumerStatefulWidget {
  const TermsDocumentScreen({super.key});

  @override
  ConsumerState<TermsDocumentScreen> createState() =>
      _TermsDocumentScreenState();
}

class _TermsDocumentScreenState extends ConsumerState<TermsDocumentScreen> {
  String? _locale;
  Future<AccountResult<TermsDocument>>? _document;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).languageCode;
    if (_locale != locale) {
      _locale = locale;
      _load();
    }
  }

  void _load() {
    _document = ref.read(termsDocumentControllerProvider).current(_locale!);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.termsDocumentTitle)),
      body: SafeArea(
        child: FutureBuilder<AccountResult<TermsDocument>>(
          future: _document,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Center(
                child: CircularProgressIndicator(
                  semanticsLabel: l.stateLoading,
                ),
              );
            }
            final result = snapshot.data;
            if (result is AccountSuccess<TermsDocument>) {
              final document = result.value;
              return SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            document.title,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(l.termsDocumentVersion(document.version)),
                        const SizedBox(height: 20),
                        SelectableText(document.body),
                      ],
                    ),
                  ),
                ),
              );
            }
            final offline =
                result is AccountFailureResult<TermsDocument> &&
                result.failure.code == AccountFailureCode.network;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InlineMessage(
                      message: offline
                          ? l.stateOffline
                          : l.termsDocumentUnavailable,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => setState(_load),
                      child: Text(l.termsDocumentRetry),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
