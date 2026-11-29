import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, List<String>> parseApprovedManifest(String markdown) {
  final result = <String, List<String>>{};
  final id = RegExp(r'^[A-Z]+\d+$');
  for (final line in markdown.split('\n')) {
    if (!line.startsWith('|') || !line.endsWith('|')) {
      continue;
    }
    final cells = line.split('|').skip(1).toList()..removeLast();
    final values = cells.map((cell) => cell.trim()).toList();
    if (values.isEmpty || !id.hasMatch(values.first)) {
      continue;
    }
    final variants = values.length >= 4 || values.first.startsWith('X')
        ? values.last
        : 'default';
    result[values.first] = variants
        .split(',')
        .map((variant) => variant.trim())
        .toList();
  }
  return result;
}

void main() {
  test('approved screen inventory exactly tracks all 97 IDs and 257 states', () {
    final root = Directory.current.parent.parent;
    final markdown = File(
      '${root.path}/docs/stitch-wireframe/03_SCREEN_MANIFEST.md',
    ).readAsStringSync();
    final fixture =
        jsonDecode(
              File(
                '${Directory.current.path}/test/fixtures/approved_screen_manifest.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final expected = fixture.map(
      (id, variants) =>
          MapEntry(id, (variants as List<dynamic>).cast<String>()),
    );
    final parsed = parseApprovedManifest(markdown);

    expect(expected.length, 97);
    expect(expected.values.expand((variants) => variants), hasLength(257));
    expect(parsed, expected);
    for (final id in ['A12', 'A13', 'A14', 'R08', 'P17', 'SS10', 'X09']) {
      expect(expected[id], isNotNull, reason: '$id is required by approval');
    }
  });
}
