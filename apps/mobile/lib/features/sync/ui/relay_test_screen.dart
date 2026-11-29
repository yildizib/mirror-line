import 'package:flutter/material.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

enum RelayTestResult { sent, retried, checked }

enum RelayTestProblem {
  unavailable,
  sessionExpired,
  countsUnavailable,
  blocked,
}

/// A presentation-only peer. The opaque value is never displayed.
class RelayTestPeerPresentation {
  const RelayTestPeerPresentation({required this.value, required this.label});
  final String value;
  final String label;
}

class RelayTestScreen extends StatelessWidget {
  const RelayTestScreen({
    required this.peers,
    required this.selectedPeer,
    required this.enabled,
    required this.busy,
    required this.available,
    required this.queued,
    required this.accepted,
    required this.received,
    required this.uncertain,
    required this.onSelectPeer,
    required this.onConsent,
    required this.onSend,
    required this.onCheck,
    required this.onRetry,
    required this.onRefresh,
    required this.onRefreshCounts,
    required this.onBack,
    this.problem,
    this.result,
    this.countsAvailable = true,
    super.key,
  });

  final List<RelayTestPeerPresentation> peers;
  final String? selectedPeer;
  final bool enabled;
  final bool busy;
  final bool available;
  final int queued;
  final int accepted;
  final int received;
  final int uncertain;
  final ValueChanged<String?> onSelectPeer;
  final ValueChanged<bool> onConsent;
  final VoidCallback onSend;
  final VoidCallback onCheck;
  final VoidCallback onRetry;
  final VoidCallback onRefresh;
  final VoidCallback onRefreshCounts;
  final VoidCallback onBack;
  final RelayTestProblem? problem;
  final RelayTestResult? result;
  final bool countsAvailable;

  @override
  Widget build(BuildContext context) {
    String text(String tr, String en) => approvedText(context, tr, en);
    final canAct = available && !busy;
    final hasSelection = peers.any((peer) => peer.value == selectedPeer);
    final status = !available
        ? text('Test kullanılamıyor.', 'Test unavailable.')
        : busy
        ? text('İşlem sürüyor.', 'Working.')
        : problem != null
        ? text('Test kullanılamıyor.', 'Test unavailable.')
        : peers.isEmpty
        ? text('Doğrulanmış telefon yok.', 'No verified phones.')
        : !enabled
        ? text('Bu telefonda test kapalı.', 'Test is off on this phone.')
        : text('Test açık.', 'Test is on.');
    return ApprovedPage(
      title: text('Bağlantı testi', 'Relay test'),
      onBack: onBack,
      children: [
        Text(
          text(
            'Bu test yalnızca sabit bir test mesajı kullanır; gerçek etkinlikleri paylaşmaz.',
            'This test uses only a fixed test message; it does not share real events.',
          ),
        ),
        Text(
          text(
            'Eşleştirme izin değildir. Her telefon bu teste kendi cihazında açıkça izin vermelidir.',
            'Pairing is not consent. Each phone must opt in locally to this test.',
          ),
        ),
        Text(
          text(
            'İzin kaldırıldığında sıradaki mesaj bekletilir. Sunucunun kabul etmesi teslim edildiği anlamına gelmez.',
            'When consent is withdrawn, a queued message is held. Server acceptance does not mean delivery.',
          ),
        ),
        Text(
          text(
            'Uygulama arka plana alındığında, bu ekrandan çıkıldığında veya uygulama yeniden başlatıldığında izin sıfırlanır. Sayaçlar bu telefonda saklanabilir; görmek için telefonu yeniden seçin.',
            'Consent resets when the app goes to the background, you leave this screen, or the app restarts. Counts may remain on this phone; select the phone again to view them.',
          ),
        ),
        Semantics(liveRegion: true, child: Text(status)),
        if (problem != null)
          Semantics(
            liveRegion: true,
            child: Text(switch (problem!) {
              RelayTestProblem.unavailable => text(
                'Test kullanılamıyor. Yeniden deneyin.',
                'Test unavailable. Please try again.',
              ),
              RelayTestProblem.sessionExpired => text(
                'Oturum kullanılamıyor. Yeniden giriş yapın ve izin verin.',
                'Session unavailable. Sign in and opt in again.',
              ),
              RelayTestProblem.countsUnavailable => text(
                'Sayaçlar alınamadı. Yerel sayaçları yeniden yükleyin.',
                'Counts could not be loaded. Reload local counts.',
              ),
              RelayTestProblem.blocked => text(
                'Bu telefon için güvenlik doğrulaması gerekli. Bağlantıyı kontrol edin.',
                'A security check is required for this phone. Review the connection.',
              ),
            }),
          ),
        if (canAct)
          TextButton(
            onPressed: onRefresh,
            child: Text(text('Telefonları yenile', 'Refresh phones')),
          ),
        if (result != null && !busy && problem == null)
          Semantics(
            liveRegion: true,
            child: Text(switch (result!) {
              RelayTestResult.sent => text(
                'Test işlemi tamamlandı.',
                'Test send completed.',
              ),
              RelayTestResult.retried => text(
                'Yeniden deneme tamamlandı.',
                'Retry completed.',
              ),
              RelayTestResult.checked => text(
                'Kontrol tamamlandı.',
                'Check completed.',
              ),
            }),
          ),
        if (hasSelection)
          TextButton(
            onPressed: canAct ? onRefreshCounts : null,
            child: Text(text('Yerel sayaçları yükle', 'Reload local counts')),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            text('Bu telefonda teste izin ver', 'Allow test on this phone'),
          ),
          value: enabled,
          onChanged:
              available && (!busy || enabled) && (enabled || hasSelection)
              ? onConsent
              : null,
        ),
        if (peers.isNotEmpty)
          DropdownButtonFormField<String>(
            key: ValueKey(selectedPeer),
            initialValue: hasSelection ? selectedPeer : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: text('Doğrulanmış telefon', 'Verified phone'),
            ),
            items: [
              for (final peer in peers)
                DropdownMenuItem(value: peer.value, child: Text(peer.label)),
            ],
            onChanged: canAct ? onSelectPeer : null,
          ),
        if (countsAvailable) ...[
          Text(text('Sırada: $queued', 'Queued: $queued')),
          Text(
            text('Sunucu kabul etti: $accepted', 'Server accepted: $accepted'),
          ),
          Text(text('Alındı: $received', 'Received: $received')),
          Text(text('Belirsiz: $uncertain', 'Uncertain: $uncertain')),
        ] else
          Semantics(
            liveRegion: true,
            child: Text(
              busy && hasSelection
                  ? text('Sayaçlar yükleniyor.', 'Counts pending.')
                  : text('Sayaçlar kullanılamıyor.', 'Counts unavailable.'),
            ),
          ),
        FilledButton(
          onPressed: canAct && enabled && hasSelection ? onSend : null,
          child: Text(text('Test mesajı gönder', 'Send test message')),
        ),
        OutlinedButton(
          onPressed: canAct && enabled && hasSelection ? onCheck : null,
          child: Text(text('Şimdi kontrol et', 'Check now')),
        ),
        OutlinedButton(
          onPressed: canAct && enabled && hasSelection ? onRetry : null,
          child: Text(text('Yeniden dene', 'Retry')),
        ),
      ],
    );
  }
}
