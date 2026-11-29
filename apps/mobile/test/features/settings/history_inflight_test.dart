import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/settings/facade/history_change_signal.dart';
import 'package:mirrorline/shared/pagination/grouped_paginated_notifier.dart';
import 'package:mirrorline/shared/pagination/paginated_list_state.dart';

void main() {
  test(
    'disposed grouped page cannot publish an in-flight pre-deletion read',
    () async {
      final pending = Completer<List<String>>();
      var creations = 0;
      final provider =
          StateNotifierProvider<_Groups, PaginatedListState<String>>((ref) {
            ref.watch(historyChangeSignalProvider);
            return _Groups(
              ref,
              creations++ == 0 ? pending.future : Future.value([]),
            );
          });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final old = container.read(provider.notifier);
      final inFlight = old.loadInitial();
      container.read(historyChangeSignalProvider.notifier).state++;
      final replacement = container.read(provider.notifier);
      expect(replacement, isNot(same(old)));
      await replacement.loadInitial();
      pending.complete(['deleted']);
      await inFlight;
      expect(container.read(provider).items, isEmpty);
    },
  );
}

class _Groups extends GroupedPaginatedNotifier<String, String> {
  _Groups(super.ref, this.response);
  final Future<List<String>> response;

  @override
  Future<List<String>> fetchRecent({required int limit}) => response;
  @override
  Future<List<String>> fetchOlder({required int limit, required int offset}) =>
      response;
  @override
  String groupKeyOf(String event) => event;
  @override
  String groupKeyOfGroup(String group) => group;
  @override
  List<String> eventsOfGroup(String group) => [group];
  @override
  bool isRecentEvent(String event) => true;
  @override
  String buildGroup(String key, List<String> events) => key;
  @override
  DateTime groupTimestamp(String group) => DateTime(2026);
  @override
  List<String> mergeGroups(List<String> existing, List<String> newGroups) => [
    ...existing,
    ...newGroups,
  ];
}
