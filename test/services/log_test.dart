// Tests for the debug-only logger.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/services/log.dart';

void main() {
  test('logDebug writes through debugPrint in debug builds', () {
    final captured = <String?>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => captured.add(message);
    addTearDown(() => debugPrint = original);

    logDebug('hello');

    expect(captured, ['[rise] hello']);
  });
}