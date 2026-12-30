// Regression guard for #210: the project inherited an old lint set
// (flutter_lints 3.x) that missed rules catching several audit findings.
// The upgrade to flutter_lints 6 landed; this test keeps it that way so the
// project cannot silently regress to an old major or drop the rule set.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('flutter_lints stays on a modern major and stays active (#210)', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'flutter_lints:\s*\^?(\d+)\.').firstMatch(pubspec);
    expect(match, isNotNull, reason: 'flutter_lints must be declared');
    final major = int.parse(match!.group(1)!);
    expect(major, greaterThanOrEqualTo(6),
        reason: 'flutter_lints regressed to an old major ($major)');

    final options = File('analysis_options.yaml').readAsStringSync();
    expect(options, contains('package:flutter_lints/flutter.yaml'),
        reason: 'analysis_options.yaml must include the flutter_lints rules');
  });
}