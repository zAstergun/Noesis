import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/supabase_service.dart';
import 'package:noesis/features/auth/auth_screen.dart';
import 'package:noesis/features/landing/landing_screen.dart';
import 'package:noesis/features/settings/settings_screen.dart';
import 'package:noesis/main.dart';
import 'package:noesis/widgets/country_flag_icon.dart';

import '../../harness/test_app_harness.dart';
import '../helpers/localization_test_helpers.dart';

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

  group('Tier 3 Pairwise P1 — Language Switch × Persistence × Precedence × Auth/Shell', () {
    testWidgets(
      'T3-P1-T1: Landing top-bar switcher (pt-BR -> fr) propagates to AuthScreen, persists across relaunch over de-DE OS, and reflects in RootScreen + SettingsScreen',
      (tester) async {
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('pt', 'BR')],
        );
        RootScreen.bypassAuthForTesting = false;
        RootScreen.isWebOverrideForTesting = true;

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        expect(find.byType(LandingScreen), findsOneWidget);
        expect(NoesisLocaleService.currentCode, equals('br'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );

        await tester.tap(find.byKey(const Key('landing_language_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final frLandingOpt = find.byKey(const Key('landing_lang_option_fr'));
        await tester.ensureVisible(frLandingOpt);
        await tester.tap(frLandingOpt);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(NoesisLocaleService.currentCode, equals('fr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        final flag = tester.widget<CountryFlagIcon>(
          find.descendant(
            of: find.byKey(const Key('landing_language_button')),
            matching: find.byType(CountryFlagIcon),
          ),
        );
        expect(flag.code, equals('fr'));

        final loginBtnText = _extractAllTextUnder(
          tester,
          find.byKey(const Key('landing_nav_login_button')),
        );
        expect(loginBtnText.trim(), isNot('Acessar ferramenta'));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(loginBtnText),
          isFalse,
        );

        // Navigate from LandingScreen -> AuthScreen and confirm French propagates.
        await tester.tap(find.byKey(const Key('landing_nav_login_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        expect(find.byType(AuthScreen), findsOneWidget);
        final expectedFrenchCta = NoesisL10n.tr(
          'Entrar na Aster Account',
          null,
          'fr',
        );
        expect(find.text(expectedFrenchCta), findsOneWidget);
        final authText = _extractAllTextUnder(tester, find.byType(AuthScreen));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(authText),
          isFalse,
        );

        // Simulate app relaunch with a different OS locale (de-DE) while keeping stored preference.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        RootScreen.bypassAuthForTesting = true;
        RootScreen.isWebOverrideForTesting = null;
        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('de', 'DE')],
        );

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('fr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
        expect(find.byType(RootScreen), findsOneWidget);

        final shellText = _extractAllTextUnder(tester, find.byType(RootScreen));
        expect(shellText, isNot(contains('Simulados')));
        expect(shellText, isNot(contains('Configurações')));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(shellText),
          isFalse,
        );

        // Open Settings via DesktopTopBar and verify French selection + zero PT leakage.
        await tester.tap(find.byKey(const Key('top_bar_settings_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        expect(find.byType(SettingsScreen), findsOneWidget);
        final frSettingsOpt = find.byKey(const Key('settings_lang_option_fr'));
        await tester.ensureVisible(frSettingsOpt);
        await tester.pump();

        final settingsText = _extractAllTextUnder(
          tester,
          find.byType(SettingsScreen),
        );
        expect(
          settingsText,
          isNot(contains('As traduções completas estão em desenvolvimento')),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(settingsText),
          isFalse,
        );
      },
    );

    testWidgets(
      'T3-P1-T2: Strict precedence chain (pt-PT OS -> jp profile -> ar manual RTL -> stale it profile rejected -> de-DE relaunch preserves ar)',
      (tester) async {
        // Step 1: OS/browser pt-PT auto-detection.
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('pt', 'PT')],
        );
        expect(NoesisLocaleService.currentCode, equals('pt'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );

        // Step 2: Signed-in profile language (jp) overrides auto-detected pt-PT.
        await NoesisLocaleService.applyProfileLanguageIfNoManualOverride(const {
          'stats': {'noesis_language': 'jp'},
        });
        expect(NoesisLocaleService.currentCode, equals('jp'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.profile),
        );

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);
        var materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.locale, equals(const Locale('ja', 'JP')));

        // Step 3: Manual switch in SettingsScreen to Arabic (ar) switches source to manual & RTL.
        await tester.tap(find.byKey(const Key('top_bar_settings_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        final arOption = find.byKey(const Key('settings_lang_option_ar'));
        await tester.ensureVisible(arOption);
        await tester.pump();
        await tester.tap(arOption);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(NoesisLocaleService.currentCode, equals('ar'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
        expect(NoesisLocaleService.isRtl, isTrue);
        expect(
          Directionality.of(tester.element(find.byType(RootScreen))),
          equals(TextDirection.rtl),
        );

        // Drain 2s Settings SnackBar timer.
        await tester.pump(const Duration(seconds: 3));
        await TestAppHarness.drainAsync(tester);

        // Step 4: Stale profile update ('it') must NOT override manual ('ar').
        await NoesisLocaleService.applyProfileLanguageIfNoManualOverride(const {
          'stats': {'noesis_language': 'it'},
        });
        expect(NoesisLocaleService.currentCode, equals('ar'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        // Step 5: Simulated relaunch under de-DE OS preserves manual Arabic RTL.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('ar'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
        materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.locale, equals(const Locale('ar', 'SA')));
        expect(
          Directionality.of(tester.element(find.byType(RootScreen))),
          equals(TextDirection.rtl),
        );
      },
    );

    testWidgets(
      'T3-P1-T3: Unsupported sv-SE OS falls back to English (en), then manual Settings switch to Korean (kr) persists across sv-SE relaunch',
      (tester) async {
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('sv', 'SE')],
        );
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('en'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );
        var materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.locale, equals(const Locale('en', 'GB')));

        await tester.tap(find.byKey(const Key('top_bar_settings_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        final krOption = find.byKey(const Key('settings_lang_option_kr'));
        await tester.ensureVisible(krOption);
        await tester.pump();
        await tester.tap(krOption);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(NoesisLocaleService.currentCode, equals('kr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        await tester.pump(const Duration(seconds: 3));
        await TestAppHarness.drainAsync(tester);

        // Relaunch with unsupported sv-SE OS locale.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('sv', 'SE')],
        );
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('kr'));
        expect(NoesisLocaleService.intlLocale, equals('ko_KR'));
        materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.locale, equals(const Locale('ko', 'KR')));

        final shellText = _extractAllTextUnder(tester, find.byType(RootScreen));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(shellText),
          isFalse,
        );
      },
    );

    testWidgets(
      'T3-P1-T4: Saved profile preference (vn) overrides fr-FR OS across RootScreen tab switches, and manual Settings switch (id) syncs back to profile',
      (tester) async {
        await SupabaseService.saveUserLanguagePreference('vn');
        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: true,
          platformLocalesOverride: const [Locale('fr', 'FR')],
        );
        expect(NoesisLocaleService.currentCode, equals('vn'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.profile),
        );

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        for (final tabIndex in const [6, 1, 0]) {
          RootScreen.switchTab(tabIndex);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          await TestAppHarness.drainAsync(tester);
          expect(NoesisLocaleService.currentCode, equals('vn'));
        }

        RootScreen.switchTab(6);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        final idOption = find.byKey(const Key('settings_lang_option_id'));
        await tester.ensureVisible(idOption);
        await tester.pump();
        await tester.tap(idOption);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.pump(const Duration(seconds: 3));
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('id'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
        expect(
          SupabaseService.userProfileNotifier.value?['stats']?['noesis_language'],
          equals('id'),
        );
      },
    );
  });
}
