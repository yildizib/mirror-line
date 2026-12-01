import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/theme/theme.dart';
import 'package:mirrorline/features/home/ui/main_screens.dart';
import 'package:mirrorline/features/home/ui/source_screens.dart';
import 'package:mirrorline/features/pairing/ui/pairing_flow_screens.dart';
import 'package:mirrorline/features/permissions/ui/permission_screens.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

void main() {
  void noop() {}
  Future<void> show(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildMirrorLineTheme(Brightness.light), home: child),
    );
  }

  final event = MainEventPresentation(
    id: '1',
    source: 'Work',
    type: MainEventType.sms,
    title: 'Alex',
    summary: 'Hello',
    timestamp: DateTime(2026),
  );

  testWidgets('MP01 default and MP02 granted actions', (tester) async {
    var allow = 0;
    var continued = 0;
    Widget screen(PermissionPresentation state) =>
        MainNotificationPermissionScreen(
          state: state,
          onAllow: () => allow++,
          onContinue: () => continued++,
          onSettings: noop,
        );
    await show(tester, screen(PermissionPresentation.notRequested));
    expect(find.text('Main Phone notifications'), findsOneWidget);
    expect(find.text('Set up'), findsOneWidget);
    await tester.tap(find.text('Allow'));
    await tester.tap(find.text('Not now'));
    expect((allow, continued), (1, 1));
    await show(tester, screen(PermissionPresentation.granted));
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Allow'), findsNothing);
    await tester.tap(find.text('Continue'));
    expect(continued, 2);
  });

  testWidgets('SP01 and SP09 overview state-specific status and navigation', (
    tester,
  ) async {
    SourceCapability? selected;
    for (final summary in [false, true]) {
      for (final variant in ['fresh', 'partial', 'complete', 'attention']) {
        final states = <SourceCapability, PermissionPresentation>{
          if (variant == 'partial')
            SourceCapability.calls: PermissionPresentation.granted,
          if (variant == 'complete')
            for (final c in SourceCapability.values)
              c: PermissionPresentation.granted,
          if (variant == 'attention')
            SourceCapability.calls: PermissionPresentation.denied,
        };
        await show(
          tester,
          SourcePermissionOverviewScreen(
            states: states,
            summary: summary,
            onCapability: (value) => selected = value,
            onContinue: noop,
          ),
        );
        expect(
          find.text(summary ? 'Feature summary' : 'Set up Source features'),
          findsOneWidget,
        );
        expect(
          find.text('Active'),
          findsNWidgets(
            variant == 'complete'
                ? 7
                : variant == 'partial'
                ? 1
                : 0,
          ),
        );
        expect(
          find.text('Set up'),
          findsNWidgets(
            variant == 'complete'
                ? 0
                : variant == 'fresh'
                ? 7
                : 6,
          ),
        );
        if (variant == 'attention') {
          expect(find.text('Disabled'), findsOneWidget);
        }
        await tester.tap(find.text('View details').first);
        expect(selected, SourceCapability.calls);
      }
    }
  });

  testWidgets('SP02-SP08 capability states show status and correct actions', (
    tester,
  ) async {
    for (final capability in SourceCapability.values) {
      for (final entry in {
        PermissionPresentation.notRequested: 'Set up',
        PermissionPresentation.granted: 'Active',
        PermissionPresentation.denied: 'Disabled',
        PermissionPresentation.unavailable: 'Unavailable',
        PermissionPresentation.checking: 'Checking…',
        PermissionPresentation.skipped: 'Not enabled',
      }.entries) {
        var requests = 0;
        var settings = 0;
        var skips = 0;
        await show(
          tester,
          SourceCapabilityPermissionScreen(
            capability: capability,
            state: entry.key,
            onRequest: () => requests++,
            onSettings: () => settings++,
            onContinue: noop,
            onSkip: () => skips++,
          ),
        );
        expect(find.text(entry.value), findsOneWidget, reason: '$capability');
        final actionable =
            entry.key != PermissionPresentation.granted &&
            entry.key != PermissionPresentation.unavailable &&
            entry.key != PermissionPresentation.checking;
        final action = capability.usesSettings ? 'Open Settings' : 'Allow';
        expect(find.text(action), actionable ? findsOneWidget : findsNothing);
        if (actionable) {
          await tester.tap(find.text(action));
          expect(capability.usesSettings ? settings : requests, 1);
        }
        if (capability == SourceCapability.contacts &&
            entry.key == PermissionPresentation.skipped) {
          await tester.tap(find.text('Skip'));
          expect(skips, 1);
        }
      }
    }
  });

  testWidgets('M01 and M05 loading populated empty failed', (tester) async {
    for (final inbox in [true, false]) {
      for (final state in [
        FeedPresentation.loading,
        FeedPresentation.populated,
        FeedPresentation.empty,
        FeedPresentation.failed,
      ]) {
        var retry = 0;
        var opened = 0;
        final items = state == FeedPresentation.populated
            ? [event]
            : <MainEventPresentation>[];
        await show(
          tester,
          inbox
              ? MainInboxScreen(
                  state: state,
                  events: items,
                  boundary: PageBoundary.end,
                  sources: const [],
                  onOpen: (_) => opened++,
                  onRetry: () => retry++,
                  onLoadMore: noop,
                  onType: (_) {},
                  onSource: (_) {},
                  onAddSource: noop,
                )
              : SmsThreadsScreen(
                  state: state,
                  threads: items,
                  onOpen: (_) => opened++,
                  onRetry: () => retry++,
                ),
        );
        if (state == FeedPresentation.loading) {
          expect(find.byType(ApprovedSkeleton), findsOneWidget);
        } else if (state == FeedPresentation.populated) {
          expect(find.text('Hello'), findsOneWidget);
          await tester.tap(find.text('View details'));
          expect(opened, 1);
        } else if (state == FeedPresentation.empty) {
          expect(
            find.text(inbox ? 'No activity yet' : 'No messages yet.'),
            findsOneWidget,
          );
        } else {
          expect(
            find.text(
              inbox
                  ? 'Couldn’t load activity.'
                  : 'Couldn’t load conversations.',
            ),
            findsOneWidget,
          );
          await tester.tap(find.text('Retry'));
          expect(retry, 1);
        }
      }
    }
  });

  testWidgets('M02 source filter all one and no Sources', (tester) async {
    String? selected = 'unset';
    for (final sources in [
      <String>[],
      ['Work'],
    ]) {
      await show(
        tester,
        Scaffold(
          body: FeedFilterBar(
            type: null,
            source: null,
            sources: sources,
            onType: (_) {},
            onSource: (value) => selected = value,
          ),
        ),
      );
      await tester.tap(find.text('All Sources'));
      await tester.pumpAndSettle();
      if (sources.isEmpty) {
        expect(find.text('No Source Phones yet.'), findsOneWidget);
        await tester.tap(find.text('All Sources').last);
        expect(selected, isNull);
      } else {
        await tester.tap(find.text('Work'));
        expect(selected, 'Work');
      }
      await tester.pumpAndSettle();
    }
  });

  testWidgets('M03 and M06 pagination loading end and retry', (tester) async {
    var retry = 0;
    for (final older in [false, true]) {
      for (final state in [
        PageBoundary.loading,
        PageBoundary.end,
        PageBoundary.retry,
      ]) {
        await show(
          tester,
          Scaffold(
            body: PaginationBoundary(
              state: state,
              older: older,
              onLoad: () => retry++,
            ),
          ),
        );
        if (state == PageBoundary.loading) {
          expect(find.byType(ApprovedSkeleton), findsOneWidget);
        } else if (state == PageBoundary.end) {
          expect(
            find.text(older ? 'Beginning of conversation' : 'End of list'),
            findsOneWidget,
          );
        } else {
          expect(find.text('Couldn’t load more activity.'), findsOneWidget);
          await tester.tap(find.text('Retry'));
        }
      }
    }
    expect(retry, 2);
  });

  testWidgets('M04 call states and ringing rejection', (tester) async {
    var rejected = 0;
    for (final entry in {
      CallPresentation.ringing: 'Ringing',
      CallPresentation.answered: 'Answered',
      CallPresentation.missed: 'Missed',
      CallPresentation.ended: 'Ended',
      CallPresentation.staleAction: 'This action is no longer available.',
    }.entries) {
      await show(
        tester,
        CallDetailScreen(
          source: 'Work',
          identity: 'Alex',
          timestamp: DateTime(2026),
          duration: const Duration(seconds: 12),
          state: entry.key,
          canReject: true,
          onReject: () => rejected++,
        ),
      );
      expect(find.text(entry.value), findsOneWidget);
      expect(
        find.text('Reject call'),
        entry.key == CallPresentation.ringing ? findsOneWidget : findsNothing,
      );
      if (entry.key == CallPresentation.ringing) {
        await tester.tap(find.text('Reject call'));
      }
    }
    expect(rejected, 1);
  });

  testWidgets('M07 delivery statuses and failed retry', (tester) async {
    var retries = 0;
    for (final entry in {
      MessageDelivery.sending: 'Sending',
      MessageDelivery.queued: 'Queued',
      MessageDelivery.sent: 'Sent',
      MessageDelivery.failed: 'Failed',
    }.entries) {
      await show(
        tester,
        Scaffold(
          body: MessageBubble(
            message: MessagePresentation(
              id: '1',
              text: 'Hello',
              timestamp: DateTime(2026),
              outgoing: true,
              delivery: entry.key,
            ),
            onRetry: () => retries++,
            onExplain: noop,
          ),
        ),
      );
      expect(find.text('Hello'), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
      expect(
        find.text('Retry'),
        entry.key == MessageDelivery.failed ? findsOneWidget : findsNothing,
      );
      if (entry.key == MessageDelivery.failed) {
        await tester.tap(find.text('Retry'));
      }
    }
    expect(retries, 1);
  });

  testWidgets('M06 populated conversation shows source and sends reply', (
    tester,
  ) async {
    String? sent;
    await show(
      tester,
      SmsConversationScreen(
        source: 'Work',
        identity: 'Alex',
        messages: [
          MessagePresentation(
            id: '1',
            text: 'Hello',
            timestamp: DateTime(2026),
            outgoing: false,
            delivery: MessageDelivery.sent,
          ),
        ],
        boundary: PageBoundary.end,
        onOlder: noop,
        onSend: (value) => sent = value,
        onRetryMessage: (_) {},
        onExplainExpired: (_) {},
      ),
    );
    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' Hi ');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    expect(sent, 'Hi');
  });

  testWidgets('M08 reply supported sends and view only hides composer', (
    tester,
  ) async {
    String? reply;
    for (final state in [
      NotificationDetailPresentation.replySupported,
      NotificationDetailPresentation.viewOnly,
    ]) {
      await show(
        tester,
        AppNotificationDetailScreen(
          event: event,
          state: state,
          onReply: (value) => reply = value,
        ),
      );
      expect(find.text('Hello'), findsOneWidget);
      if (state == NotificationDetailPresentation.replySupported) {
        await tester.enterText(find.byType(TextField), '  Thanks  ');
        await tester.pump();
        await tester.tap(find.text('Send'));
        expect(reply, 'Thanks');
      } else {
        expect(find.text('View only'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
      }
    }
  });

  testWidgets('M10 source health and M11 removal states', (tester) async {
    for (final entry in {
      ApprovedStatus.active: 'Active',
      ApprovedStatus.limited: 'Limited',
      ApprovedStatus.disabled: 'Disabled',
    }.entries) {
      await show(
        tester,
        SourceDeviceDetailScreen(
          name: 'Work',
          status: entry.key,
          features: const {},
          onRemove: noop,
        ),
      );
      expect(find.text('Work'), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
    }
    var confirmed = 0;
    for (final state in ['default', 'processing', 'failed']) {
      await show(
        tester,
        RemoveSourceScreen(
          name: 'Work',
          onConfirm: () => confirmed++,
          onCancel: noop,
          processing: state == 'processing',
          failed: state == 'failed',
        ),
      );
      expect(find.text('Work'), findsOneWidget);
      expect(
        find.text('Couldn’t remove the connection.'),
        state == 'failed' ? findsOneWidget : findsNothing,
      );
      if (state != 'processing') {
        await tester.tap(find.text('Remove connection'));
      }
    }
    expect(confirmed, 2);
  });

  testWidgets('S01 protection state copy and actions', (tester) async {
    var attention = 0;
    var resumed = 0;
    for (final entry in {
      SourceProtection.active: 'Source protection is active',
      SourceProtection.needsAttention: 'Some features need setup',
      SourceProtection.paused: 'Forwarding is paused',
      SourceProtection.disconnected: 'Main Phone is disconnected',
      SourceProtection.unknown: 'Forwarding status is unknown',
    }.entries) {
      await show(
        tester,
        SourceStatusScreen(
          state: entry.key,
          features: const {},
          onAttention: () => attention++,
          onMain: null,
          onResume: () => resumed++,
        ),
      );
      expect(find.text(entry.value), findsOneWidget);
      if (entry.key == SourceProtection.needsAttention) {
        await tester.tap(find.text('Review missing features'));
      }
      if (entry.key == SourceProtection.paused) {
        await tester.tap(find.text('Manage pause'));
      }
    }
    expect((attention, resumed), (1, 1));
  });

  testWidgets('S02 feature status all active mixed unavailable', (
    tester,
  ) async {
    for (final variant in ['active', 'mixed', 'unavailable']) {
      final states = <SourceCapability, ApprovedStatus>{
        if (variant == 'active')
          for (final c in SourceCapability.values.take(5))
            c: ApprovedStatus.active,
        if (variant == 'mixed') SourceCapability.calls: ApprovedStatus.active,
      };
      await show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: SourceFeatureStatusList(features: states),
          ),
        ),
      );
      expect(
        find.text('Active'),
        findsNWidgets(
          variant == 'active'
              ? 5
              : variant == 'mixed'
              ? 1
              : 0,
        ),
      );
      expect(
        find.text('Unavailable'),
        findsNWidgets(
          variant == 'active'
              ? 0
              : variant == 'mixed'
              ? 4
              : 5,
        ),
      );
    }
  });

  testWidgets('S03 one and several missing features resolve individually', (
    tester,
  ) async {
    SourceCapability? resolved;
    for (final several in [false, true]) {
      await show(
        tester,
        SourceAttentionScreen(
          features: {
            SourceCapability.calls: ApprovedStatus.disabled,
            if (several) SourceCapability.sms: ApprovedStatus.disabled,
            SourceCapability.apps: ApprovedStatus.active,
          },
          onResolve: (value) => resolved = value,
          onBack: noop,
        ),
      );
      expect(find.text('Call monitoring'), findsOneWidget);
      expect(
        find.text('SMS viewing and replies'),
        several ? findsOneWidget : findsNothing,
      );
      expect(find.text('App notifications'), findsNothing);
      await tester.tap(find.text('Open Settings').first);
      expect(resolved, SourceCapability.calls);
    }
  });

  testWidgets('S04 privacy default and paused plus sharing interaction', (
    tester,
  ) async {
    SourceCapability? changed;
    bool? enabled;
    var pause = 0;
    for (final paused in [false, true]) {
      await show(
        tester,
        SourcePrivacyScreen(
          sharing: const {},
          paused: paused,
          onSharingChanged: (capability, value) {
            changed = capability;
            enabled = value;
          },
          onApps: noop,
          onContentPrivacy: noop,
          onPause: () => pause++,
        ),
      );
      expect(
        find.text('Forwarding is paused.'),
        paused ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.byType(SwitchListTile).first);
      expect((changed, enabled), (SourceCapability.calls, true));
      if (paused) {
        await tester.tap(find.text('Manage pause'));
        expect(pause, 1);
      }
    }
  });

  testWidgets('S05 app selection loading and failed retry', (tester) async {
    var retries = 0;
    for (final state in [AppSelectionState.loading, AppSelectionState.failed]) {
      await show(
        tester,
        SelectedAppsScreen(
          apps: const [],
          state: state,
          onChanged: (_, _) {},
          onRetry: () => retries++,
        ),
      );
      if (state == AppSelectionState.loading) {
        expect(find.byType(ApprovedSkeleton), findsOneWidget);
      } else {
        expect(find.text('Couldn’t load apps.'), findsOneWidget);
        await tester.tap(find.text('Retry'));
      }
    }
    expect(retries, 1);
  });

  testWidgets('S06 privacy toggle and S07 resumed confirmation', (
    tester,
  ) async {
    bool? changed;
    await show(
      tester,
      ContentPrivacyScreen(
        hidePreviews: false,
        onChanged: (value) => changed = value,
      ),
    );
    expect(find.text('Hide previews'), findsOneWidget);
    await tester.tap(find.byType(SwitchListTile));
    expect(changed, true);
    await show(
      tester,
      PauseForwardingScreen(
        state: PausePresentation.resumed,
        onPause: (_) {},
        onResume: noop,
      ),
    );
    expect(find.text('Forwarding has resumed.'), findsOneWidget);
    expect(find.text('Resume'), findsNothing);
  });

  testWidgets('S08 connected and unavailable Main', (tester) async {
    var removed = 0;
    for (final available in [true, false]) {
      await show(
        tester,
        ConnectedMainScreen(
          name: 'Main device',
          available: available,
          onRemove: () => removed++,
        ),
      );
      expect(find.text('Main device'), findsOneWidget);
      expect(find.text(available ? 'Active' : 'Unavailable'), findsOneWidget);
      await tester.tap(find.text('Remove current connection'));
    }
    expect(removed, 2);
  });

  testWidgets('SP04 SP07 SP08 specific capability state actions', (
    tester,
  ) async {
    for (final capability in [
      SourceCapability.apps,
      SourceCapability.battery,
      SourceCapability.autoStart,
    ]) {
      for (final state in [
        PermissionPresentation.notRequested,
        PermissionPresentation.denied,
        PermissionPresentation.granted,
        PermissionPresentation.unavailable,
      ]) {
        var settings = 0;
        var requests = 0;
        await show(
          tester,
          SourceCapabilityPermissionScreen(
            capability: capability,
            state: state,
            onRequest: () => requests++,
            onSettings: () => settings++,
            onContinue: noop,
          ),
        );
        final canOpen =
            state == PermissionPresentation.notRequested ||
            state == PermissionPresentation.denied;
        expect(
          find.text('Open Settings'),
          canOpen ? findsOneWidget : findsNothing,
          reason: '$capability $state',
        );
        if (canOpen) {
          await tester.tap(find.text('Open Settings'));
          expect(settings, 1);
          expect(requests, 0);
        }
        expect(
          find.text('Active'),
          state == PermissionPresentation.granted
              ? findsOneWidget
              : findsNothing,
        );
      }
    }
  });

  testWidgets('M09 source counts and unavailable disable adding', (
    tester,
  ) async {
    var adds = 0;
    var manages = 0;
    for (final count in [0, 1, 2, 3, 4, 5]) {
      for (final unavailable in [false, true]) {
        await show(
          tester,
          SourceListScreen(
            current: count,
            maximum: 5,
            phase: unavailable ? PairingPhase.unavailable : PairingPhase.active,
            sourceNames: [
              for (var index = 1; index <= count; index++) 'Source $index',
            ],
            onAdd: () => adds++,
            onManage: () => manages++,
          ),
        );
        expect(find.text('$count / 5 Source Phones'), findsOneWidget);
        for (var index = 1; index <= count; index++) {
          expect(find.text('Source $index'), findsOneWidget);
        }
        final add = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Add Source Phone'),
        );
        expect(add.onPressed == null, unavailable || count == 5);
        if (add.onPressed != null) {
          await tester.ensureVisible(find.text('Add Source Phone'));
          await tester.tap(find.text('Add Source Phone'));
        }
        await tester.ensureVisible(find.text('Manage devices'));
        await tester.tap(find.text('Manage devices'));
        expect(
          find.text('Pairing can’t be started right now.'),
          unavailable ? findsOneWidget : findsNothing,
        );
      }
    }
    expect(adds, 5);
    expect(manages, 12);
  });

  testWidgets('M11 processing disables confirmation and cancellation', (
    tester,
  ) async {
    var confirmed = 0;
    var cancelled = 0;
    await show(
      tester,
      RemoveSourceScreen(
        name: 'Work',
        processing: true,
        onConfirm: () => confirmed++,
        onCancel: () => cancelled++,
      ),
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Remove connection'),
          )
          .onPressed,
      isNull,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(confirmed, 0);
    expect(cancelled, 0);
  });

  testWidgets('M06 pagination is rendered and retried inside conversation', (
    tester,
  ) async {
    var loads = 0;
    for (final boundary in PageBoundary.values) {
      await show(
        tester,
        SmsConversationScreen(
          source: 'Work',
          identity: 'Alex',
          messages: [
            MessagePresentation(
              id: '1',
              text: 'Hello',
              timestamp: DateTime(2026),
              outgoing: false,
              delivery: MessageDelivery.sent,
            ),
          ],
          boundary: boundary,
          onOlder: () => loads++,
          onSend: (_) {},
          onRetryMessage: (_) {},
          onExplainExpired: (_) {},
        ),
      );
      expect(find.text('Hello'), findsOneWidget);
      if (boundary == PageBoundary.more) {
        await tester.tap(find.text('Load older messages'));
      } else if (boundary == PageBoundary.retry) {
        await tester.tap(find.text('Retry'));
      } else if (boundary == PageBoundary.loading) {
        expect(find.byType(ApprovedSkeleton), findsOneWidget);
      } else {
        expect(find.text('Beginning of conversation'), findsOneWidget);
      }
    }
    expect(loads, 2);
  });

  testWidgets('S07 resume callback drives paused to resumed presentation', (
    tester,
  ) async {
    var state = PausePresentation.paused;
    await show(
      tester,
      StatefulBuilder(
        builder: (context, setState) => PauseForwardingScreen(
          state: state,
          onPause: (_) {},
          onResume: () => setState(() => state = PausePresentation.resumed),
        ),
      ),
    );
    expect(find.text('Resume'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    expect(find.text('Resume'), findsNothing);
    expect(find.text('Forwarding has resumed.'), findsOneWidget);
  });
}
