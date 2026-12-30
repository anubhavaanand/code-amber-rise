import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/theme/app_theme.dart';

/// Calibration against Apple's Human Interface Guidelines, measured from
/// Apple's documentation: iOS touch target 44pt, body 17pt, and motion
/// durations .fast ≈ 250 ms / .regular ≈ 350 ms / .slow ≈ 400 ms.
void main() {
  group('motion tokens', () {
    test('stay inside the five tiers and are ordered', () {
      expect(AppMotion.micro.inMilliseconds, inInclusiveRange(60, 100));
      expect(AppMotion.small.inMilliseconds, inInclusiveRange(100, 300));
      expect(AppMotion.medium.inMilliseconds, inInclusiveRange(200, 600));
      expect(AppMotion.large, const Duration(milliseconds: 400));
      expect(AppMotion.micro < AppMotion.small, isTrue);
      expect(AppMotion.small <= AppMotion.medium, isTrue);
      expect(AppMotion.medium <= AppMotion.large, isTrue);
    });

    test('medium and large match the HIG regular and slow bands', () {
      // HIG .regular ≈ 350 ms, .slow ≈ 400 ms.
      expect(AppMotion.medium.inMilliseconds, 350);
      expect(AppMotion.large.inMilliseconds, 400);
    });
  });

  group('touch targets', () {
    test('exceed both Android 48dp and Apple 44pt minimums', () {
      expect(AppSizes.minTouchTarget, greaterThanOrEqualTo(48));
      expect(AppSizes.minTouchTarget, greaterThanOrEqualTo(44));
    });

    test('primary actions leave room for 56dp separation', () {
      expect(AppSizes.actionSpacing, greaterThanOrEqualTo(56));
    });

    test('button themes enforce the minimum target height', () {
      final theme = buildAppTheme();

      double? minHeight(ButtonStyle? style) =>
          style?.minimumSize?.resolve({})?.height;

      expect(minHeight(theme.filledButtonTheme.style),
          greaterThanOrEqualTo(AppSizes.minTouchTarget));
      expect(minHeight(theme.outlinedButtonTheme.style),
          greaterThanOrEqualTo(AppSizes.minTouchTarget));
      expect(minHeight(theme.textButtonTheme.style),
          greaterThanOrEqualTo(AppSizes.minTouchTarget));
      expect(
        theme.iconButtonTheme.style?.minimumSize?.resolve({})?.height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
    });
  });

  group('theme', () {
    test('uses the Apple-like horizontal page transition', () {
      final theme = buildAppTheme();
      expect(
        theme.pageTransitionsTheme.builders[TargetPlatform.android],
        isA<CupertinoPageTransitionsBuilder>(),
      );
    });

    test('body ramps follow the HIG-calibrated sizes', () {
      final theme = buildAppTheme();
      expect(theme.textTheme.bodyMedium?.fontSize, AppSizes.body);
      expect(theme.textTheme.bodyLarge?.fontSize, AppSizes.bodyLarge);
    });
  });
}
