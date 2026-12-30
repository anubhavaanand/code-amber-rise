import 'package:flutter/cupertino.dart'
    show
        CupertinoPageTransitionsBuilder,
        CupertinoTextThemeData,
        CupertinoThemeData;
import 'package:flutter/material.dart';

/// Rise's colour system.
///
/// The surface and text tokens are measured from the reference implementation
/// (Sleep as Android 20261016), then pushed deeper toward black as the brief
/// asked. The accent is our own — amber, taken from the launcher icon — so the
/// app and its icon read as one object. Teal is reserved for sleep data, where
/// it separates the hypnogram from the interface.
///
/// Structure follows Apple's HIG: a near-black canvas, elevated grouped
/// surfaces, hairline separators and a four-step white alpha ramp for
/// primary/secondary/tertiary/quaternary text. Values remain Rise's own.
class AppColors {
  AppColors._();

  // ── Surfaces ───────────────────────────────────────────────────────────────
  static const background = Color(0xFF070A0E); // near-black canvas
  static const surface = Color(0xFF0E1319); // grouped cards, sheets
  static const surfaceHigh = Color(0xFF161D25); // fills, switches, inputs
  static const surfaceHighest = Color(0xFF1E262E);
  static const outline = Color(0xFF232C36); // hairlines

  // ── Accent: brand ─────────────────────────────────────────────────────────
  // Our own, from the launcher icon (sun #FFB347).
  static const primary = Color(0xFFFFB347);
  static const onPrimary = Color(0xFF1A1206);
  static const primaryContainer = Color(0xFF3A2A12);
  static const onPrimaryContainer = Color(0xFFFFD9A0);

  // ── Accent: data ──────────────────────────────────────────────────────────
  // Reference sleep-phase hues, used only for sleep data.
  static const teal = Color(0xFF4DB6AC); // reference rem_sleep
  static const tealLight = Color(0xFF80CBC4); // reference light_sleep
  static const tealPale = Color(0xFFB2DFDB); // reference awake

  static const error = Color(0xFFFF5C5C);
  static const errorDim = Color(0xFFFF5588);
  static const success = Color(0xFF00FF88);
  static const successDim = Color(0xFF00DD66);

  // ── Text ramp ─────────────────────────────────────────────────────────────
  // HIG-style label / secondaryLabel / tertiaryLabel / quaternaryLabel
  // expressed as alpha steps on white: 100 / 70 / 33 / 12%.
  static const onSurface = Color(0xFFFFFFFF);
  static const onSurfaceVariant = Color(0xB2FFFFFF);
  static const onSurfaceFaint = Color(0x54FFFFFF);
  static const onSurfaceGhost = Color(0x1EFFFFFF);

  // ── Sleep phases (hypnogram) ──────────────────────────────────────────────
  // Reference: deep #E5E5E5, light #80CBC4, rem #4DB6AC, awake #B2DFDB.
  static const phaseDeep = Color(0xFFE5E5E5);
  static const phaseLight = tealLight;
  static const phaseRem = teal;
  static const phaseAwake = tealPale;

  // ── Alternate phase palette ───────────────────────────────────────────────
  // Reference olive/lime variant, kept for completeness. Needs a contrast
  // check before it can be exposed as a user option.
  static const altPhaseDeep = Color(0xFF5A713C);
  static const altPhaseLight = Color(0xFF799B33);
  static const altPhaseAwake = Color(0xFFA6D725);

  // ── Shape ─────────────────────────────────────────────────────────────────
  // HIG grouped lists and prominent buttons use continuous 10–14pt corners.
  static const radiusCard = 12.0;
  static const radiusButton = 12.0;
  static const radiusSheet = 14.0;
  static const gutter = 16.0;
  static const hairline = 0.5;
}

/// Layout measurements from Apple's Human Interface Guidelines, sized for an
/// Android screen.
///
/// Apple's HIG minimum touch target is 44pt; Android asks for 48dp. We follow
/// the larger number because the audience uses these controls half-asleep.
class AppSizes {
  AppSizes._();

  /// Minimum interactive target: 48dp (exceeds Apple's 44pt minimum).
  static const double minTouchTarget = 48.0;

  /// Apple's own minimum hit region (44pt), kept for reference and tests.
  static const double hitTarget = 44.0;

  /// Room between two primary actions.
  static const double actionSpacing = 56.0;

  /// Screen gutter (HIG layout margin is 16pt on compact width).
  static const double gutter = 16.0;

  /// Standard inset grouped list row height (HIG is 44pt minimum).
  static const double rowHeight = 48.0;

  /// HIG dynamic-type point sizes (iOS default / Large).
  static const double largeTitle = 34.0;
  static const double title1 = 28.0;
  static const double title2 = 22.0;
  static const double title3 = 20.0;
  static const double headline = 17.0;
  static const double body = 17.0;
  static const double callout = 16.0;
  static const double subhead = 15.0;
  static const double footnote = 13.0;
  static const double caption1 = 12.0;
  static const double caption2 = 11.0;

  /// Material's `bodyLarge` slot maps to HIG Callout/Body; both slots carry
  /// the HIG body size so Material widgets keep HIG proportions.
  static const double bodyLarge = 17.0;
}

/// Apple's HIG type ramp, rendered in the bundled Inter variable font.
///
/// Inter is the closest open face to SF Pro; letter spacing is tightened for
/// display sizes and relaxed for captions, following HIG tracking guidance.
class AppType {
  AppType._();

  static TextStyle _style({
    required double size,
    required double weight,
    double height = 1.25,
    double letterSpacing = 0,
    Color color = AppColors.onSurface,
  }) {
    return TextStyle(
      fontFamily: 'Inter',
      fontSize: size,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
      fontWeight: _weight(weight),
      fontVariations: [FontVariation('wght', weight)],
    );
  }

  static FontWeight _weight(double value) => FontWeight.values.firstWhere(
        (w) => w.value == value,
        orElse: () => FontWeight.w400,
      );

  /// 34pt Bold — page-level hero titles.
  static final largeTitle = _style(
    size: AppSizes.largeTitle,
    weight: 700,
    height: 1.18,
    letterSpacing: -0.4,
  );

  /// 28pt Bold — section heroes and big numbers.
  static final title1 = _style(
    size: AppSizes.title1,
    weight: 700,
    height: 1.2,
    letterSpacing: -0.2,
  );

  /// 22pt Bold — card headings.
  static final title2 = _style(
    size: AppSizes.title2,
    weight: 700,
    height: 1.22,
    letterSpacing: -0.1,
  );

  /// 20pt Semibold — subsection headings.
  static final title3 = _style(
    size: AppSizes.title3,
    weight: 600,
    height: 1.25,
  );

  /// 17pt Semibold — row titles, navigation titles, alert titles.
  static final headline = _style(
    size: AppSizes.headline,
    weight: 600,
    height: 1.3,
    letterSpacing: -0.1,
  );

  /// 17pt Regular — default body copy (HIG Body).
  static final body = _style(
    size: AppSizes.body,
    weight: 400,
    height: 1.4,
    letterSpacing: -0.1,
  );

  /// 16pt Regular — callouts.
  static final callout = _style(
    size: AppSizes.callout,
    weight: 400,
    height: 1.35,
  );

  /// 15pt Regular — grouped list row titles and subtitles (HIG Subhead).
  static final subhead = _style(
    size: AppSizes.subhead,
    weight: 400,
    height: 1.35,
  );

  /// 15pt Semibold — button labels and emphasized rows.
  static final subheadSemibold = _style(
    size: AppSizes.subhead,
    weight: 600,
    height: 1.3,
  );

  /// 13pt Regular — footnotes and metadata.
  static final footnote = _style(
    size: AppSizes.footnote,
    weight: 400,
    height: 1.35,
  );

  /// 13pt Semibold — section headers and secondary buttons.
  static final footnoteSemibold = _style(
    size: AppSizes.footnote,
    weight: 600,
    height: 1.3,
  );

  /// 12pt Regular — captions.
  static final caption1 = _style(
    size: AppSizes.caption1,
    weight: 400,
    height: 1.3,
  );

  /// 11pt Regular — tab labels and tight metadata.
  static final caption2 = _style(
    size: AppSizes.caption2,
    weight: 400,
    height: 1.25,
  );
}

/// Motion tokens calibrated against Apple's HIG durations (`.fast` ≈ 250 ms,
/// `.regular` ≈ 350 ms, `.slow` ≈ 400 ms). Never invent a duration outside
/// these tiers.
class AppMotion {
  AppMotion._();

  /// 60–100 ms: press feedback, switches, small state changes.
  static const Duration micro = Duration(milliseconds: 100);

  /// 100–300 ms: show/hide, small cross-fades, expand/collapse.
  static const Duration small = Duration(milliseconds: 200);

  /// 200–600 ms: larger moves. Sits at HIG `.regular` (350 ms).
  static const Duration medium = Duration(milliseconds: 350);

  /// Route transitions. Sits at HIG `.slow` (400 ms).
  static const Duration large = Duration(milliseconds: 400);

  /// Stagger step for sequential items inside [large].
  static const Duration stagger = Duration(milliseconds: 50);

  /// Collapses [duration] to zero when the OS "reduce motion" setting is on.
  static Duration adapt(BuildContext context, Duration duration) =>
      MediaQuery.of(context).reduceMotion ? Duration.zero : duration;
}

/// Builds the Cupertino theme used by the HIG-native screens.
///
/// Cupertino widgets resolve colours and type through this; Material widgets
/// (missions, any remaining system surfaces) still get [buildAppTheme].
CupertinoThemeData buildRiseCupertinoTheme() {
  return CupertinoThemeData(
    brightness: Brightness.dark,
    primaryColor: AppColors.primary,
    primaryContrastingColor: AppColors.onPrimary,
    scaffoldBackgroundColor: AppColors.background,
    barBackgroundColor: AppColors.surface.withValues(alpha: 0.88),
    selectionHandleColor: AppColors.primary,
    textTheme: CupertinoTextThemeData(
      primaryColor: AppColors.primary,
      textStyle: AppType.body,
      actionTextStyle: AppType.body.copyWith(
        color: AppColors.primary,
        fontWeight: FontWeight.w500,
      ),
      actionSmallTextStyle: AppType.subhead.copyWith(
        color: AppColors.primary,
        fontWeight: FontWeight.w500,
      ),
      tabLabelTextStyle: AppType.caption2.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      navTitleTextStyle: AppType.headline,
      navLargeTitleTextStyle: AppType.largeTitle,
      navActionTextStyle: AppType.body.copyWith(
        color: AppColors.primary,
        fontWeight: FontWeight.w500,
      ),
      pickerTextStyle: AppType.title3,
      dateTimePickerTextStyle: AppType.title3,
    ),
  );
}

/// Material theme kept for any Material widget still in the tree.
///
/// Everything visible in the app's own screens is built from Cupertino
/// widgets; this theme keeps Material fallbacks (ripple disabled, capsule-ish
/// buttons, HIG type/colour) from breaking that language.
ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: AppColors.background,
    canvasColor: AppColors.background,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
  );

  const colorScheme = ColorScheme.dark(
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    primaryContainer: AppColors.primaryContainer,
    onPrimaryContainer: AppColors.onPrimaryContainer,
    secondary: AppColors.teal,
    onSecondary: AppColors.onPrimary,
    surface: AppColors.surface,
    onSurface: AppColors.onSurface,
    surfaceContainerHighest: AppColors.surfaceHigh,
    onSurfaceVariant: AppColors.onSurfaceVariant,
    outline: AppColors.outline,
    error: AppColors.error,
    onError: AppColors.onPrimary,
  );

  return base.copyWith(
    colorScheme: colorScheme,
    textTheme: base.textTheme
        .apply(
          fontFamily: 'Inter',
          bodyColor: AppColors.onSurface,
          displayColor: AppColors.onSurface,
        )
        .copyWith(
          displayLarge: AppType.largeTitle,
          displayMedium: AppType.title1,
          displaySmall: AppType.title2,
          headlineMedium: AppType.title3,
          headlineSmall: AppType.headline,
          titleLarge: AppType.title3,
          titleMedium: AppType.headline,
          titleSmall: AppType.subheadSemibold,
          bodyLarge: AppType.body.copyWith(fontSize: AppSizes.bodyLarge),
          bodyMedium: AppType.body.copyWith(fontSize: AppSizes.body),
          bodySmall: AppType.footnote,
          labelLarge: AppType.subheadSemibold,
          labelMedium: AppType.footnoteSemibold,
          labelSmall: AppType.caption2.copyWith(fontWeight: FontWeight.w600),
        ),

    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontFamily: 'Inter',
        color: AppColors.onSurface,
        fontSize: AppSizes.headline,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
      iconTheme: IconThemeData(color: AppColors.primary, size: 24),
    ),

    cardTheme: CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.radiusCard),
        side: const BorderSide(color: AppColors.outline, width: AppColors.hairline),
      ),
    ),

    listTileTheme: const ListTileThemeData(
      iconColor: AppColors.onSurfaceVariant,
      textColor: AppColors.onSurface,
    ),

    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      elevation: 0,
      height: 64,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return AppType.caption2.copyWith(
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.primary : AppColors.onSurfaceVariant,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? AppColors.primary : AppColors.onSurfaceVariant,
        );
      }),
    ),

    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return AppColors.onSurfaceVariant;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return AppColors.primary;
        return AppColors.surfaceHigh;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return AppColors.primary;
        return AppColors.outline;
      }),
    ),

    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        disabledBackgroundColor: AppColors.surfaceHigh,
        disabledForegroundColor: AppColors.onSurfaceGhost,
        elevation: 0,
        minimumSize: const Size(64, AppSizes.minTouchTarget),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppColors.radiusButton),
        ),
        textStyle: AppType.subheadSemibold,
      ),
    ),

    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        disabledBackgroundColor: AppColors.surfaceHigh,
        disabledForegroundColor: AppColors.onSurfaceGhost,
        elevation: 0,
        minimumSize: const Size(64, AppSizes.minTouchTarget),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppColors.radiusButton),
        ),
        textStyle: AppType.subheadSemibold,
      ),
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        minimumSize: const Size(AppSizes.minTouchTarget, AppSizes.minTouchTarget),
        textStyle: AppType.body.copyWith(fontWeight: FontWeight.w500),
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.onSurface,
        backgroundColor: AppColors.surfaceHigh,
        minimumSize: const Size(64, AppSizes.minTouchTarget),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppColors.radiusButton),
        ),
        textStyle: AppType.subheadSemibold,
      ),
    ),

    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(
          Size.square(AppSizes.minTouchTarget),
        ),
      ),
    ),

    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: AppType.body.copyWith(color: AppColors.onSurfaceFaint),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    ),

    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppColors.radiusSheet)),
      ),
    ),

    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppColors.radiusSheet),
        ),
      ),
    ),

    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceHighest,
      contentTextStyle: AppType.subhead,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),

    dividerTheme: const DividerThemeData(
      color: AppColors.outline,
      thickness: AppColors.hairline,
      space: AppColors.hairline,
    ),

    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primary,
      linearTrackColor: AppColors.surfaceHigh,
      circularTrackColor: AppColors.surfaceHigh,
    ),
  );
}
