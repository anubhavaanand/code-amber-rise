// Regression guard for #131: `withOpacity` is deprecated in favour of
// `withValues(alpha:)`. The analyzer only reports it as a non-fatal info, so
// this test makes the migration stick — it fails the suite if a
// `.withOpacity(` call is reintroduced anywhere in lib/.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/ uses withValues(alpha:) instead of the deprecated withOpacity '
      '(#131)', () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue,
        reason: 'flutter test must run from the package root');

    final violations = <String>[];
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        // Match the call site only, so a comment merely mentioning the word
        // does not trip the guard.
        if (lines[i].contains('.withOpacity(')) {
          violations.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }

    expect(violations, isEmpty,
        reason: 'withOpacity is deprecated; use withValues(alpha:) (#131):\n'
            '${violations.join('\n')}');
  });
}