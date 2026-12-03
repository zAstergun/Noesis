import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/shop_service.dart';
import 'package:noesis/core/theme.dart';
import 'package:noesis/features/auth/auth_screen.dart';
import 'package:noesis/features/landing/landing_screen.dart';
import 'package:noesis/features/settings/settings_screen.dart';
import 'package:noesis/main.dart';

import '../../harness/test_app_harness.dart';
import '../helpers/localization_test_helpers.dart';

/// Runs [body] with an unmasked FlutterError collector that records every
/// `RenderFlex overflowed` diagnostic without silently dropping it.
Future<List<String>> _runWithOverflowCapture(
  WidgetTester tester,
  Size screenSize,
  Future<void> Function() body,
) async {
  final previousOnError = FlutterError.onError;
  final captured = <FlutterErrorDetails>[];

  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1.0;

  FlutterError.onError = (FlutterErrorDetails details) {
    captured.add(details);
    if (details.exceptionAsString().contains('RenderFlex overflowed') ||
        details.exceptionAsString().contains(
          'ListTile background color or ink splashes may be invisible',
        )) {
      return;
    }
    previousOnError?.call(details);
  };

  try {
    await body();
  } finally {
    FlutterError.onError = previousOnError;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }

  return captured
      .where((e) => e.exceptionAsString().contains('RenderFlex overflowed'))
      .map((e) {
        final summary = e.exceptionAsString();
        final info = e.informationCollector
                ?.call()
                .map((n) => n.toDescription())
                .where(
                  (d) =>
                      d.contains('The relevant error-causing widget was:') ||
                      d.contains('creator:'),
                )
                .join(' | ') ??
            '';
        return info.isEmpty ? summary : '$summary [$info]';
      })
      .toList();
}

Future<void> _pumpNoesisAppDirect(WidgetTester tester) async {
  await tester.pumpWidget(const NoesisApp());
  await tester.pump();
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
  await tester.pump();
  await GoogleFonts.pendingFonts();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

String _extractAllTextUnder(WidgetTester tester, Finder rootFinder) {
  final textFinder = find.descendant(
    of: rootFinder,
    matching: find.byType(Text),
  );
  final buffer = StringBuffer();
  for (final widget in tester.widgetList<Text>(textFinder)) {
    final text = widget.data ?? widget.textSpan?.toPlainText() ?? '';
    if (text.trim().isNotEmpty) {
      buffer.writeln(text);
    }
  }
  return buffer.toString();
}

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('Tier 3 Pairwise P2 — Arabic RTL × Mobile Viewport × Theme × Shell Navigation', () {
    testWidgets(
      'T3-P2-T1: Arabic RTL on 360x780 mobile mirrors menu hub, opens SettingsScreen, switches to dark theme aurora without overflow',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        ShopService.instance.unlockedThemesNotifier.value = {
          ...ShopService.instance.unlockedThemesNotifier.value,
          'aurora',
        };

        final overflows = await _runWithOverflowCapture(
          tester,
          const Size(360, 780),
          () async {
            await _pumpNoesisAppDirect(tester);
            await TestAppHarness.drainAsync(tester);

            expect(find.byType(RootScreen), findsOneWidget);
            expect(
              Directionality.of(tester.element(find.byType(RootScreen))),
              equals(TextDirection.rtl),
            );

            final menuBtn = find.byKey(const Key('mobile_menu_button'));
            expect(menuBtn, findsOneWidget);
            expect(
              tester.getCenter(menuBtn).dx,
              lessThan(180),
              reason: 'In Arabic RTL mobile bottom nav, menu button should mirror toward left',
            );

            await tester.tap(menuBtn);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));

            final hubSheet = find.byKey(const Key('mobile_menu_hub_sheet'));
            expect(hubSheet, findsOneWidget);
            expect(
              Directionality.of(tester.element(hubSheet)),
              equals(TextDirection.rtl),
            );

            final settingsItem = find.byKey(const Key('mobile_menu_item_6'));
            await tester.ensureVisible(settingsItem);
            await tester.pump();
            await tester.tap(settingsItem);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);

            expect(find.byType(SettingsScreen), findsOneWidget);
            expect(
              Directionality.of(tester.element(find.byType(SettingsScreen))),
              equals(TextDirection.rtl),
            );

            final auroraCard = find.byKey(const Key('theme_option_aurora'));
            await tester.ensureVisible(auroraCard);
            await tester.pump();
            await tester.tap(auroraCard);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            await TestAppHarness.drainAsync(tester);

            expect(AsterTheme.isDarkMode, isTrue);
            expect(NoesisLocaleService.currentCode, equals('ar'));
            expect(
              Directionality.of(tester.element(find.byType(SettingsScreen))),
              equals(TextDirection.rtl),
            );

            final settingsText = _extractAllTextUnder(
              tester,
              find.byType(SettingsScreen),
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(settingsText),
              isFalse,
            );
          },
        );

        expect(
          overflows,
          isEmpty,
          reason: 'Arabic RTL mobile shell/hub/settings must not overflow at 360x780: $overflows',
        );
      },
    );

    testWidgets(
      'T3-P2-T2: Landing language switcher (en -> ar) mirrors header coordinates and propagates RTL into AuthScreen',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'en');
        RootScreen.bypassAuthForTesting = false;
        RootScreen.isWebOverrideForTesting = true;

        final overflows = await _runWithOverflowCapture(
          tester,
          const Size(1280, 800),
          () async {
            await _pumpNoesisAppDirect(tester);
            await TestAppHarness.drainAsync(tester);

            expect(find.byType(LandingScreen), findsOneWidget);
            expect(
              Directionality.of(tester.element(find.byType(LandingScreen))),
              equals(TextDirection.ltr),
            );

            final ltrLangDx = tester
                .getCenter(find.byKey(const Key('landing_language_button')))
                .dx;
            expect(ltrLangDx, greaterThan(640));

            await tester.tap(find.byKey(const Key('landing_language_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));

            final arOpt = find.byKey(const Key('landing_lang_option_ar'));
            await tester.ensureVisible(arOpt);
            await tester.tap(arOpt);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);

            expect(NoesisLocaleService.currentCode, equals('ar'));
            expect(
              Directionality.of(tester.element(find.byType(LandingScreen))),
              equals(TextDirection.rtl),
            );

            final rtlLangDx = tester
                .getCenter(find.byKey(const Key('landing_language_button')))
                .dx;
            expect(
              rtlLangDx,
              lessThan(640),
              reason: 'Landing language button must mirror to the left half in RTL',
            );

            await tester.tap(find.byKey(const Key('landing_nav_login_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);

            expect(find.byType(AuthScreen), findsOneWidget);
            expect(
              Directionality.of(tester.element(find.byType(AuthScreen))),
              equals(TextDirection.rtl),
            );

            final backBtn = find.byKey(const Key('auth_back_to_landing_button'));
            expect(backBtn, findsOneWidget);
            expect(
              tester.getCenter(backBtn).dx,
              greaterThan(640),
              reason: 'Back-to-landing button in AuthScreen should mirror to right side in RTL',
            );

            final authText = _extractAllTextUnder(
              tester,
              find.byType(AuthScreen),
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(authText),
              isFalse,
            );
          },
        );

        expect(overflows, isEmpty);
      },
    );

    testWidgets(
      'T3-P2-T3: DesktopTopBar theme picker (aurora dark) persists across CJK (jp, cn, kr) and Arabic (ar) RTL shell switches',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'jp');
        ShopService.instance.unlockedThemesNotifier.value = {
          ...ShopService.instance.unlockedThemesNotifier.value,
          'aurora',
        };

        final overflows = await _runWithOverflowCapture(
          tester,
          const Size(1280, 800),
          () async {
            await _pumpNoesisAppDirect(tester);
            await TestAppHarness.drainAsync(tester);

            await tester.tap(find.byKey(const Key('top_bar_theme_toggle')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));

            final auroraItem = find.byKey(const Key('theme_picker_item_aurora'));
            expect(auroraItem, findsOneWidget);
            await tester.tap(auroraItem);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            await TestAppHarness.drainAsync(tester);

            expect(AsterTheme.isDarkMode, isTrue);

            for (final code in const ['jp', 'cn', 'kr', 'ar']) {
              await NoesisLocaleService.setLanguage(code);
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 150));
              await TestAppHarness.drainAsync(tester);

              expect(AsterTheme.isDarkMode, isTrue);

              final sidebarFinder = find.byKey(
                const ValueKey('sidebar_expanded_panel'),
              );
              expect(sidebarFinder, findsOneWidget);

              final expectedDir =
                  code == 'ar' ? TextDirection.rtl : TextDirection.ltr;
              expect(
                Directionality.of(tester.element(find.byType(RootScreen))),
                equals(expectedDir),
              );

              final sidebarDx = tester.getTopLeft(sidebarFinder).dx;
              if (code == 'ar') {
                expect(sidebarDx, greaterThan(800));
              } else {
                expect(sidebarDx, lessThan(100));
              }

              final shellText = _extractAllTextUnder(
                tester,
                find.byType(RootScreen),
              );
              expect(
                LocalizationTestHelpers.containsPortugueseLeakage(shellText),
                isFalse,
                reason: 'Shell leaked Portuguese under $code + aurora dark theme',
              );
            }
          },
        );

        expect(overflows, isEmpty);
      },
    );

    testWidgets(
      'T3-P2-T4: Arabic RTL mirrors ProfileSettingsDialog and WeeklyGoalDialog opened from RootScreen sidebar',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');

        final overflows = await _runWithOverflowCapture(
          tester,
          const Size(1280, 800),
          () async {
            await _pumpNoesisAppDirect(tester);
            await TestAppHarness.drainAsync(tester);

            // Open ProfileSettingsDialog from sidebar.
            final profileBtn = find.byKey(const Key('sidebar_profile_button'));
            await tester.ensureVisible(profileBtn);
            await tester.tap(profileBtn);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            await TestAppHarness.drainAsync(tester);

            final generalTab = find.byKey(const Key('profile_tab_general'));
            final securityTab = find.byKey(const Key('profile_tab_security'));
            expect(generalTab, findsOneWidget);
            expect(securityTab, findsOneWidget);
            expect(
              Directionality.of(tester.element(generalTab)),
              equals(TextDirection.rtl),
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(
                _extractAllTextUnder(tester, find.byType(Dialog)),
              ),
              isFalse,
            );

            Navigator.of(tester.element(generalTab)).pop();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            await TestAppHarness.drainAsync(tester);

            // Open WeeklyGoalDialog from sidebar weekly goal card.
            final weeklyCard = find.byKey(const Key('sidebar_weekly_goal_card'));
            await tester.ensureVisible(weeklyCard);
            await tester.tap(weeklyCard);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            await TestAppHarness.drainAsync(tester);

            final weeklyTab = find.byKey(const Key('goal_mode_weekly_tab'));
            final dailyTab = find.byKey(const Key('goal_mode_daily_tab'));
            expect(weeklyTab, findsOneWidget);
            expect(dailyTab, findsOneWidget);
            expect(
              Directionality.of(tester.element(weeklyTab)),
              equals(TextDirection.rtl),
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(
                _extractAllTextUnder(tester, find.byType(Dialog)),
              ),
              isFalse,
            );

            Navigator.of(tester.element(weeklyTab)).pop();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            await TestAppHarness.drainAsync(tester);
          },
        );

        expect(overflows, isEmpty);
      },
    );
  });
}
