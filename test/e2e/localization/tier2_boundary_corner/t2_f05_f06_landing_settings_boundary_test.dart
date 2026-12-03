import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/features/landing/landing_screen.dart';
import 'package:noesis/features/settings/settings_screen.dart';
import 'package:noesis/widgets/country_flag_icon.dart';

import '../../harness/test_app_harness.dart';
import '../helpers/localization_test_helpers.dart';

bool _googleFontsWarmed = false;

Future<void> _warmGoogleFonts(WidgetTester tester) async {
  if (_googleFontsWarmed) return;
  final prevOnError = FlutterError.onError;
  await LocalizationTestHelpers.pumpScreen(
    tester,
    Column(
      children: [
        for (final w in const [
          FontWeight.w400,
          FontWeight.w500,
          FontWeight.w600,
          FontWeight.w700,
          FontWeight.w800,
          FontWeight.w900,
        ]) ...[
          Text('Warm', style: GoogleFonts.manrope(fontWeight: w)),
          Text('Warm', style: GoogleFonts.jetBrainsMono(fontWeight: w)),
          Text('Warm', style: GoogleFonts.spaceGrotesk(fontWeight: w)),
        ],
      ],
    ),
  );
  await GoogleFonts.pendingFonts();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  FlutterError.onError = prevOnError;
  _googleFontsWarmed = true;
}

Future<List<String>> _runUnmasked(
  WidgetTester tester,
  Size screenSize,
  Future<void> Function() body,
) async {
  await _warmGoogleFonts(tester);
  final previousOnError = FlutterError.onError;
  final capturedErrors = <FlutterErrorDetails>[];
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    FlutterError.onError = previousOnError;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  try {
    FlutterError.onError = (FlutterErrorDetails details) {
      capturedErrors.add(details);
      final msg = details.exceptionAsString();
      if (msg.contains('RenderFlex overflowed') ||
          msg.contains(
            'ListTile background color or ink splashes may be invisible',
          )) {
        return;
      }
      previousOnError?.call(details);
    };
    await body();
  } finally {
    FlutterError.onError = previousOnError;
  }

  return capturedErrors
      .map((e) => e.exceptionAsString())
      .where((m) => m.contains('RenderFlex overflowed'))
      .toList();
}

Future<void> _pumpWrapped(
  WidgetTester tester,
  Widget child, {
  Size screenSize = const Size(360, 780),
}) async {
  await tester.pumpWidget(
    TestAppHarness.wrapWidget(child, screenSize: screenSize),
  );
  await tester.pump();
  await tester.runAsync(
    () => Future.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pump();
  await GoogleFonts.pendingFonts();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('Feature 05: Landing Top-Bar Language Switcher — Boundary & Corner', () {
    testWidgets(
      'F05-B1: 360x780 compact mobile renders LandingScreen top bar and opens language dialog without RenderFlex overflow across long and RTL locales (de, ru, ar, jp)',
      (tester) async {
        const size = Size(360, 780);
        for (final code in const ['de', 'ru', 'ar', 'jp']) {
          await LocalizationTestHelpers.resetState(initialCode: code);

          final overflows = await _runUnmasked(tester, size, () async {
            await _pumpWrapped(
              tester,
              LandingScreen(onOpenLogin: () {}),
              screenSize: size,
            );

            final langBtn = find.byKey(const Key('landing_language_button'));
            expect(langBtn, findsOneWidget);
            await tester.tap(langBtn);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);

            final dialogFinder = find.byKey(const Key('landing_language_dialog'));
            expect(dialogFinder, findsOneWidget);
            final dialogRect = tester.getRect(dialogFinder);
            expect(dialogRect.left, greaterThanOrEqualTo(0.0));
            expect(dialogRect.right, lessThanOrEqualTo(360.0));
            expect(dialogRect.top, greaterThanOrEqualTo(0.0));
            expect(dialogRect.bottom, lessThanOrEqualTo(780.0));

            await tester.tap(
              find.descendant(
                of: dialogFinder,
                matching: find.byIcon(Icons.close_rounded),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            await TestAppHarness.drainAsync(tester);
          });

          expect(
            overflows,
            isEmpty,
            reason: 'LandingScreen 360x780 overflowed in "$code": $overflows',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'F05-B2: 480x800 breakpoint (non-compact, non-wide with ASTER badge + full CTA + menu) renders without overflow in de and ru',
      (tester) async {
        const size = Size(480, 800);
        for (final code in const ['de', 'ru']) {
          await LocalizationTestHelpers.resetState(initialCode: code);

          final overflows = await _runUnmasked(tester, size, () async {
            await _pumpWrapped(
              tester,
              LandingScreen(onOpenLogin: () {}),
              screenSize: size,
            );

            for (final finder in <Finder>[
              find.byKey(const Key('landing_language_button')),
              find.byKey(const Key('landing_theme_button')),
              find.byKey(const Key('landing_nav_login_button')),
              find.byIcon(Icons.menu_rounded),
            ]) {
              expect(finder, findsOneWidget);
              final rect = tester.getRect(finder);
              expect(rect.left, greaterThanOrEqualTo(0.0));
              expect(rect.right, lessThanOrEqualTo(480.0));
            }
          });

          expect(
            overflows,
            isEmpty,
            reason: 'LandingScreen 480x800 overflowed in "$code": $overflows',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'F05-B3: 940x800 wide desktop breakpoint shows all 4 nav links plus language, theme, and login CTA without clipping or overlap',
      (tester) async {
        const size = Size(940, 800);
        await LocalizationTestHelpers.resetState(initialCode: 'de');

        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            LandingScreen(onOpenLogin: () {}),
            screenSize: size,
          );

          final downloadRect = tester.getRect(
            find.byKey(const Key('landing_nav_download_button')),
          );
          final langRect = tester.getRect(
            find.byKey(const Key('landing_language_button')),
          );
          final themeRect = tester.getRect(
            find.byKey(const Key('landing_theme_button')),
          );
          final loginRect = tester.getRect(
            find.byKey(const Key('landing_nav_login_button')),
          );

          expect(downloadRect.right, lessThanOrEqualTo(langRect.left));
          expect(langRect.right, lessThanOrEqualTo(themeRect.left));
          expect(themeRect.right, lessThanOrEqualTo(loginRect.left));
          expect(loginRect.right, lessThanOrEqualTo(940.0));
        });

        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F05-B4: Arabic (ar) RTL mirrors top-bar button horizontal order and sets RTL Directionality inside landing_language_dialog',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        const size = Size(1280, 800);

        await LocalizationTestHelpers.pumpScreen(
          tester,
          LandingScreen(onOpenLogin: () {}),
          screenSize: size,
        );

        final langBtn = find.byKey(const Key('landing_language_button'));
        final themeBtn = find.byKey(const Key('landing_theme_button'));
        final loginBtn = find.byKey(const Key('landing_nav_login_button'));

        expect(
          Directionality.of(tester.element(langBtn)),
          equals(TextDirection.rtl),
        );

        final rtlLangRect = tester.getRect(langBtn);
        final rtlThemeRect = tester.getRect(themeBtn);
        final rtlLoginRect = tester.getRect(loginBtn);
        expect(rtlLoginRect.right, lessThanOrEqualTo(rtlThemeRect.left));
        expect(rtlThemeRect.right, lessThanOrEqualTo(rtlLangRect.left));

        await tester.tap(langBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        final dialogFinder = find.byKey(const Key('landing_language_dialog'));
        expect(
          Directionality.of(tester.element(dialogFinder)),
          equals(TextDirection.rtl),
        );

        final enOption = find.byKey(const Key('landing_lang_option_en'));
        await tester.ensureVisible(enOption);
        await tester.tap(enOption);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        expect(dialogFinder, findsNothing);
        expect(NoesisLocaleService.currentCode, equals('en'));
        expect(
          Directionality.of(tester.element(langBtn)),
          equals(TextDirection.ltr),
        );

        final ltrLangRect = tester.getRect(langBtn);
        final ltrThemeRect = tester.getRect(themeBtn);
        expect(ltrLangRect.right, lessThanOrEqualTo(ltrThemeRect.left));
      },
    );

    testWidgets(
      'F05-B5: 360x780 dialog scrolls to bottom option (pt), selects it, and updates flag & CTA without leakage',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'en');
        const size = Size(360, 780);

        await LocalizationTestHelpers.pumpScreen(
          tester,
          LandingScreen(onOpenLogin: () {}),
          screenSize: size,
        );

        await tester.tap(find.byKey(const Key('landing_language_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        final ptOption = find.byKey(const Key('landing_lang_option_pt'));
        await tester.ensureVisible(ptOption);
        await tester.pump();
        await tester.tap(ptOption);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        expect(find.byKey(const Key('landing_language_dialog')), findsNothing);
        expect(NoesisLocaleService.currentCode, equals('pt'));

        final flag = tester.widget<CountryFlagIcon>(
          find.descendant(
            of: find.byKey(const Key('landing_language_button')),
            matching: find.byType(CountryFlagIcon),
          ),
        );
        expect(flag.code, equals('pt'));

        final loginText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('landing_nav_login_button')),
            matching: find.byType(Text),
          ),
        );
        expect(loginText.data, equals(NoesisL10n.tr('Acessar', null, 'pt')));
      },
    );

    testWidgets(
      'F05-B6: dismissing landing_language_dialog via close icon preserves active locale across rapid cycles',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'kr');
        const size = Size(1280, 800);

        await LocalizationTestHelpers.pumpScreen(
          tester,
          LandingScreen(onOpenLogin: () {}),
          screenSize: size,
        );

        await tester.tap(find.byKey(const Key('landing_language_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('landing_language_dialog')),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);
        expect(NoesisLocaleService.currentCode, equals('kr'));

        for (final code in const ['de', 'ar', 'pt']) {
          await tester.tap(find.byKey(const Key('landing_language_button')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          final opt = find.byKey(Key('landing_lang_option_$code'));
          await tester.ensureVisible(opt);
          await tester.tap(opt);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          expect(NoesisLocaleService.currentCode, equals(code));
          final flag = tester.widget<CountryFlagIcon>(
            find.descendant(
              of: find.byKey(const Key('landing_language_button')),
              matching: find.byType(CountryFlagIcon),
            ),
          );
          expect(flag.code, equals(code));

          final tooltip = tester.widget<Tooltip>(
            find.ancestor(
              of: find.byKey(const Key('landing_language_button')),
              matching: find.byType(Tooltip),
            ),
          );
          expect(
            tooltip.message,
            contains(NoesisLocaleService.optionForCode(code).nativeName),
          );
        }
      },
    );
  });

  group('Feature 06: Settings Language & Region Screen — Boundary & Corner', () {
    testWidgets(
      'F06-B1: 360x780 and 320x780 narrow mobile SettingsScreen render all 15 language tiles without RenderFlex overflow in de and ar',
      (tester) async {
        for (final pair in const <(Size, String)>[
          (Size(360, 780), 'de'),
          (Size(320, 780), 'ar'),
        ]) {
          await LocalizationTestHelpers.resetState(initialCode: pair.$2);

          final overflows = await _runUnmasked(tester, pair.$1, () async {
            await _pumpWrapped(
              tester,
              const SettingsScreen(),
              screenSize: pair.$1,
            );

            final ptTile = find.byKey(const Key('settings_lang_option_pt'));
            await tester.ensureVisible(ptTile);
            await tester.pump();
            await tester.tap(ptTile);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));

            expect(NoesisLocaleService.currentCode, equals('pt'));
            expect(find.byType(SnackBar), findsOneWidget);

            await tester.pump(const Duration(seconds: 4));
            await TestAppHarness.drainAsync(tester);
          });

          expect(
            overflows,
            isEmpty,
            reason:
                'SettingsScreen ${pair.$1} overflowed in "${pair.$2}": $overflows',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'F06-B2: responsive wrap switches column count across 1280px (4), 760px (3), 440px (2), and 320px (1) widths',
      (tester) async {
        const cases = <(Size, int)>[
          (Size(1280, 800), 4),
          (Size(760, 900), 3),
          (Size(440, 780), 2),
          (Size(320, 780), 1),
        ];

        for (final entry in cases) {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await LocalizationTestHelpers.resetState(initialCode: 'en');
          await LocalizationTestHelpers.pumpScreen(
            tester,
            const SettingsScreen(),
            screenSize: entry.$1,
          );
          await tester.pump(const Duration(milliseconds: 250));
          await tester.ensureVisible(
            find.byKey(const Key('settings_lang_option_br')),
          );
          await tester.pump();

          final rowY = tester
              .getTopLeft(find.byKey(const Key('settings_lang_option_br')))
              .dy;
          final firstFiveYs = <double>[
            for (final code in const ['br', 'en', 'es', 'jp', 'cn'])
              tester
                  .getTopLeft(find.byKey(Key('settings_lang_option_$code')))
                  .dy,
          ];
          final firstRowCount =
              firstFiveYs.where((y) => (y - rowY).abs() < 4.0).length;
          expect(
            firstRowCount,
            equals(entry.$2),
            reason: 'Expected ${entry.$2} columns at ${entry.$1}, got $firstRowCount ($firstFiveYs)',
          );
        }
      },
    );

    testWidgets(
      'F06-B3: development warning banner is absent across all 15 translation maps and across rendered en, ar, jp, pt SettingsScreen',
      (tester) async {
        for (final entry in NoesisL10n.translations.entries) {
          final joined = '${entry.value.keys.join('\n')}\n${entry.value.values.join('\n')}';
          expect(
            joined,
            isNot(contains('As traduções completas estão em desenvolvimento')),
            reason: 'Legacy dev warning found in lang_${entry.key}',
          );
          expect(
            joined,
            isNot(contains('Sua seleção fica registrada no perfil')),
            reason: 'Legacy dev warning subtitle found in lang_${entry.key}',
          );
        }

        for (final code in const ['en', 'ar', 'jp', 'pt']) {
          await LocalizationTestHelpers.resetState(initialCode: code);
          await LocalizationTestHelpers.pumpScreen(
            tester,
            const SettingsScreen(),
            screenSize: const Size(1280, 800),
          );
          await tester.ensureVisible(
            find.byKey(const Key('settings_lang_option_br')),
          );
          await tester.pump();

          expect(
            find.textContaining('As traduções completas'),
            findsNothing,
          );
          expect(
            find.textContaining('Sua seleção fica registrada'),
            findsNothing,
          );

          if (code != 'pt') {
            final headerRow = find
                .ancestor(
                  of: find.byIcon(Icons.language_rounded),
                  matching: find.byType(Row),
                )
                .first;
            final headerTexts = tester
                .widgetList<Text>(
                  find.descendant(of: headerRow, matching: find.byType(Text)),
                )
                .map((w) => (w.data ?? '').trim())
                .toList();
            for (final txt in headerTexts) {
              expect(txt, isNotEmpty);
              expect(
                LocalizationTestHelpers.containsPortugueseLeakage(txt),
                isFalse,
                reason: 'Header text "$txt" leaked PT in $code',
              );
            }
          }
        }
      },
    );

    testWidgets(
      'F06-B4: all 15 region subtitles in SettingsScreen are non-empty and free of Portuguese leakage in de, ru, jp, and ar',
      (tester) async {
        const distinctivePtRegions = <String>{
          'Japão',
          'Coreia do Sul',
          'Mundo Árabe',
          'Alemanha',
          'França',
          'Itália',
          'Holanda',
          'Rússia',
          'Indonésia',
          'Vietnã',
          'Espanha / América Latina',
        };

        for (final code in const ['de', 'ru', 'jp', 'ar']) {
          await LocalizationTestHelpers.resetState(initialCode: code);
          await LocalizationTestHelpers.pumpScreen(
            tester,
            const SettingsScreen(),
            screenSize: const Size(1280, 800),
          );
          await tester.ensureVisible(
            find.byKey(const Key('settings_lang_option_ar')),
          );
          await tester.pump();

          for (final lang in NoesisLocaleService.supportedLanguages) {
            final optionTexts = tester
                .widgetList<Text>(
                  find.descendant(
                    of: find.byKey(Key('settings_lang_option_${lang.code}')),
                    matching: find.byType(Text),
                  ),
                )
                .map((w) => (w.data ?? '').trim())
                .toList();
            expect(optionTexts, hasLength(2));
            expect(optionTexts[0], equals(lang.nativeName));
            final regionLabel = optionTexts[1];
            expect(regionLabel, isNotEmpty);
            expect(
              distinctivePtRegions.contains(regionLabel),
              isFalse,
              reason: 'Region "${lang.code}" stayed PT "$regionLabel" in "$code"',
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(regionLabel),
              isFalse,
              reason: 'Region "${lang.code}" leaked PT "$regionLabel" in "$code"',
            );
          }
        }
      },
    );

    testWidgets(
      'F06-B5: rapid consecutive SettingsScreen language taps move single check icon cleanly and avoid queued SnackBars',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'en');
        await LocalizationTestHelpers.pumpScreen(
          tester,
          const SettingsScreen(),
          screenSize: const Size(1280, 800),
        );

        for (final code in const ['de', 'ar', 'jp', 'pt']) {
          final tile = find.byKey(Key('settings_lang_option_$code'));
          await tester.ensureVisible(tile);
          await tester.pump();
          await tester.tap(tile);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 150));
        }

        expect(NoesisLocaleService.currentCode, equals('pt'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
        expect(
          Directionality.of(tester.element(find.byType(SettingsScreen))),
          equals(TextDirection.ltr),
        );

        for (final code in LocalizationTestHelpers.all15LanguageCodes) {
          final checkIcons = find.descendant(
            of: find.byKey(Key('settings_lang_option_$code')),
            matching: find.byIcon(Icons.check_circle_rounded),
          );
          expect(
            checkIcons,
            code == 'pt' ? findsOneWidget : findsNothing,
            reason: 'Check icon mismatch for $code after rapid switching',
          );
        }

        expect(find.byType(SnackBar).evaluate().length, lessThanOrEqualTo(1));
        await tester.pump(const Duration(seconds: 4));
        await TestAppHarness.drainAsync(tester);
      },
    );

    testWidgets(
      'F06-B6: re-selecting the already active language option is idempotent and displays confirmation SnackBar',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'en');
        await LocalizationTestHelpers.pumpScreen(
          tester,
          const SettingsScreen(),
          screenSize: const Size(1280, 800),
        );

        final enTile = find.byKey(const Key('settings_lang_option_en'));
        await tester.ensureVisible(enTile);
        await tester.pump();
        await tester.tap(enTile);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(NoesisLocaleService.currentCode, equals('en'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.descendant(
            of: enTile,
            matching: find.byIcon(Icons.check_circle_rounded),
          ),
          findsOneWidget,
        );

        await tester.pump(const Duration(seconds: 4));
        await TestAppHarness.drainAsync(tester);
      },
    );
  });
}
