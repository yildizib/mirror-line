import 'package:mirrorline/features/calls/service/call_history_service.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/ui/core/theme.dart';
import 'package:mirrorline/features/calls/domain/call_event.dart';
import 'package:mirrorline/features/calls/ui/call_group_detail_screen.dart';
import 'package:mirrorline/features/calls/ui/calls_screen.dart';
import 'package:mirrorline/features/calls/ui_service/call_group_provider.dart';
import 'package:mirrorline/features/sync/facade/sync_facade.dart';
import 'package:mirrorline/l10n/app_localizations.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

void main() {
  late _Calls calls;
  late _Sync sync;

  Future<void> show(WidgetTester tester, List<CallGroup> groups) async {
    calls = _Calls(
      groups
          .expand((group) => group.calls)
          .map(
            (c) => CallEvent(
              id: c.id,
              direction: c.direction,
              number: c.number,
              contactName: c.contactName,
              timestamp: c.timestamp,
              encrypted: '',
              status: c.status,
              createdAt: c.timestamp,
            ),
          )
          .toList(),
    );
    sync = _Sync();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          callFacadeProvider.overrideWith((_) => calls),
          syncFacadeProvider.overrideWith((_) => sync),
          callGroupsPaginatedProvider.overrideWith(
            (ref) => _Groups(ref, groups),
          ),
        ],
        child: MaterialApp(
          theme: buildMirrorLineTheme(Brightness.light),
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const Scaffold(body: CallsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('reject targets the ringing call rather than the newest call', (
    tester,
  ) async {
    await show(tester, [
      _group('Alice', [
        _call('new-missed', 'missed'),
        _call('older-active', 'ringing', old: true),
      ]),
    ]);
    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await tester.pump();
    expect(calls.updates, [('older-active', 'rejected')]);
    expect(sync.rejected, ['older-active']);
    final l = AppLocalizations.of(tester.element(find.byType(CallsScreen)));
    expect(find.text(l.callsRejected), findsOneWidget);
  });

  testWidgets(
    'group deletion confirms flattened IDs and cancellation is inert',
    (tester) async {
      await show(tester, [
        _group('Alice', [_call('a1', 'missed'), _call('a2', 'answered')]),
        _group('Bob', [_call('b', 'rejected')]),
      ]);
      final l = AppLocalizations.of(tester.element(find.byType(CallsScreen)));
      await tester.tap(find.byTooltip(l.callsSelectMode));
      await tester.pump();
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton &&
                    widget.tooltip == l.commonDeleteSelected,
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Alice'));
      await tester.pump();
      expect(find.text(l.callsSelectedCount(1)), findsOneWidget);
      await tester.tap(find.byTooltip(l.commonDeleteSelected));
      await tester.pumpAndSettle();
      expect(find.text(l.callsDeleteConfirmBody(1, 2)), findsOneWidget);
      await tester.tap(find.text(l.commonCancel));
      await tester.pumpAndSettle();
      expect(calls.deleted, isEmpty);
      await tester.tap(find.byTooltip(l.commonDeleteSelected));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.commonDelete));
      await tester.pumpAndSettle();
      expect(calls.deleted, [
        {'a1', 'a2'},
      ]);
      expect(find.text(l.callsDeleted), findsOneWidget);
      expect(find.byTooltip(l.callsSelectMode), findsOneWidget);
    },
  );

  testWidgets('deselecting the final group exits selection without deletion', (
    tester,
  ) async {
    await show(tester, [
      _group('Alice', [_call('a', 'answered')]),
    ]);
    final l = AppLocalizations.of(tester.element(find.byType(CallsScreen)));
    await tester.tap(find.byTooltip(l.callsSelectMode));
    await tester.pump();
    await tester.tap(find.text('Alice'));
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    expect(find.byTooltip(l.callsSelectMode), findsOneWidget);
    expect(calls.deleted, isEmpty);
  });

  testWidgets(
    'group opens live call details and deleting all returns to list',
    (tester) async {
      await show(tester, [
        _group('Alice', [
          _call('a', 'answered'),
          _call('b', 'missed', old: true),
        ]),
      ]);
      final l = AppLocalizations.of(tester.element(find.byType(CallsScreen)));
      await tester.tap(find.text('Alice'));
      await tester.pumpAndSettle();
      expect(find.byType(CallGroupDetailScreen), findsOneWidget);
      expect(find.text(l.callsCallCount(2)), findsOneWidget);
      expect(find.text(l.callStatusAnswered), findsOneWidget);
      expect(find.text(l.callStatusMissed), findsOneWidget);
      calls.publish([]);
      await tester.pumpAndSettle();
      expect(find.byType(CallGroupDetailScreen), findsNothing);
      expect(find.byType(CallsScreen), findsOneWidget);
    },
  );

  testWidgets('completed call statuses and old timestamps remain visible', (
    tester,
  ) async {
    await show(tester, [
      _group('Answered', [_call('a', 'answered')]),
      _group('Missed', [_call('m', 'missed', old: true)]),
      _group('Rejected', [_call('r', 'rejected')]),
      _group('Finished', [_call('f', 'ended')]),
    ]);
    final l = AppLocalizations.of(tester.element(find.byType(CallsScreen)));
    expect(find.text(l.callStatusAnswered), findsWidgets);
    expect(find.text(l.callStatusMissed), findsWidgets);
    expect(find.text(l.callStatusRejected), findsWidgets);
    expect(find.text('02.01 03:04'), findsOneWidget);
    expect(find.byIcon(Icons.call_end_rounded), findsNothing);
  });
}

CallEvent _call(String id, String status, {bool old = false}) => CallEvent(
  id: id,
  direction: old ? 'outgoing' : 'incoming',
  number: '+15550100',
  contactName: 'Alice',
  timestamp: old ? DateTime(2020, 1, 2, 3, 4) : DateTime.now(),
  encrypted: '',
  status: status,
  createdAt: DateTime(2020),
);

CallGroup _group(String name, List<CallEvent> calls) => CallGroup(
  key: name,
  displayName: name,
  calls: calls.map((c) => CallPresentation.fromRecord(_record(c))).toList(),
);

class _Groups extends CallGroupPaginated {
  _Groups(super.ref, List<CallGroup> groups) {
    state = PaginatedListState(
      items: groups,
      hasLoadedInitial: true,
      hasReachedEnd: true,
    );
  }
}

class _Calls extends StateNotifier<List<CallEvent>> implements CallFacade {
  _Calls(super.state);
  final updates = <(String, String)>[];
  final deleted = <Set<String>>[];
  void publish(List<CallEvent> events) => state = events;
  @override
  Future<void> updateStatus(String id, String status) async {
    updates.add((id, status));
  }

  @override
  Future<void> removeMany(Iterable<String> ids) async {
    deleted.add(ids.toSet());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends StateNotifier<bool> implements SyncFacade {
  _Sync() : super(false);
  final rejected = <String>[];
  @override
  Future<bool> sendCallRejected(String callId) async {
    rejected.add(callId);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CallHistoryRecord _record(CallEvent call) => CallHistoryRecord(
  id: call.id,
  direction: call.direction,
  number: call.number,
  contactName: call.contactName,
  timestamp: call.timestamp,
  status: call.status,
);
