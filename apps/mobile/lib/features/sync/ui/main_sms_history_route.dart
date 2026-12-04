import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/sync/ui_service/main_sms_history_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

/// Read-only captured Source SMS history; it never opens legacy actions.
class MainSmsHistoryRoute extends ConsumerStatefulWidget {
  const MainSmsHistoryRoute({super.key});

  @override
  ConsumerState<MainSmsHistoryRoute> createState() =>
      _MainSmsHistoryRouteState();
}

class _MainSmsHistoryRouteState extends ConsumerState<MainSmsHistoryRoute> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(mainSmsHistoryControllerProvider).open();
    });
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(mainSmsHistoryControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          approvedText(context, 'Kaynak SMS geçmişi', 'Source SMS history'),
        ),
      ),
      body: history.invalidated
          ? Center(
              child: Text(
                approvedText(
                  context,
                  'Oturum değişti. Geçmişi yeniden açın.',
                  'Session changed. Reopen history.',
                ),
              ),
            )
          : history.unavailable
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    approvedText(
                      context,
                      'SMS geçmişi kullanılamıyor.',
                      'SMS history is unavailable.',
                    ),
                  ),
                  TextButton(
                    onPressed: history.open,
                    child: Text(approvedText(context, 'Yeniden dene', 'Retry')),
                  ),
                ],
              ),
            )
          : history.loading && history.items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : history.items.isEmpty
          ? Center(
              child: Text(
                approvedText(
                  context,
                  'Henüz kaynak SMS yok.',
                  'No Source SMS yet.',
                ),
              ),
            )
          : ListView(
              children: [
                for (final sms in history.items)
                  ListTile(
                    title: Text(
                      sms.contactName.isNotEmpty
                          ? sms.contactName
                          : sms.address,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            if (sms.sourceLabel?.trim().isNotEmpty == true)
                              sms.sourceLabel!.trim(),
                            '${approvedText(context, 'Kaynak telefon', 'Source phone')} ${sms.sourceOrdinal}',
                          ].join(' · '),
                        ),
                        Text(sms.body),
                        Text(
                          MaterialLocalizations.of(context).formatFullDate(
                            DateTime.fromMillisecondsSinceEpoch(
                              sms.observedAt,
                            ).toLocal(),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (history.loading)
                  const Center(child: CircularProgressIndicator())
                else if (history.hasMore)
                  TextButton(
                    onPressed: history.loadMore,
                    child: Text(
                      approvedText(context, 'Daha fazla yükle', 'Load more'),
                    ),
                  ),
              ],
            ),
    );
  }
}
