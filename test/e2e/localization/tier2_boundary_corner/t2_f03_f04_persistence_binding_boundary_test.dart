import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/supabase_service.dart';
import 'package:noesis/core/theme.dart';
import 'package:noesis/main.dart';

import '../helpers/localization_test_helpers.dart';

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('Feature 03: Persistence & Precedence — Boundary & Corner', () {
    testWidgets(
      'F03-B1: didChangeLocales / handlePlatformLocalesChanged does not override manual or profile locale selections',
      (tester) async {
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        expect(NoesisLocaleService.currentCode, equals('de'));

        await NoesisLocaleService.setLanguage('fr');
        await tester.pump();
        expect(NoesisLocaleService.currentCode, equals('fr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        NoesisLocaleService.platformLocalesOverrideForTesting = null;
        addTearDown(() {
          NoesisLocaleService.platformLocalesOverrideForTesting = null;
          tester.platformDispatcher.clearLocalesTestValue();
        });
        addTearDown(
          () => tester.binding.setLocales(const [Locale('pt', 'BR')]),
        );

        tester.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];
        await tester.binding.setLocales(const [Locale('ja', 'JP')]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(NoesisLocaleService.currentCode, equals('fr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        // Now verify profile selection also resists OS locale changes
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        await NoesisLocaleService.applyProfileLanguageIfNoManualOverride(
          const {
            'stats': {'noesis_language': 'kr'},
          },
        );
        expect(NoesisLocaleService.currentCode, equals('kr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.profile),
        );

        NoesisLocaleService.platformLocalesOverrideForTesting = const [
          Locale('es', 'ES'),
        ];
        await NoesisLocaleService.handlePlatformLocalesChanged();
        expect(NoesisLocaleService.currentCode, equals('kr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.profile),
        );
      },
    );

    test(
      'F03-B2: setLanguage normalizes aliases, falls back to en on invalid input, and respects persistManual/syncProfile flags',
      () async {
        await NoesisLocaleService.setLanguage('ja');
        expect(NoesisLocaleService.currentCode, equals('jp'));

        await NoesisLocaleService.setLanguage('pt-PT');
        expect(NoesisLocaleService.currentCode, equals('pt'));

        await NoesisLocaleService.setLanguage('xx-INVALID');
        expect(NoesisLocaleService.currentCode, equals('en'));

        await NoesisLocaleService.setLanguage('');
        expect(NoesisLocaleService.currentCode, equals('en'));

        await LocalizationTestHelpers.resetState(
          clearStoredPreference: true,
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        await NoesisLocaleService.setLanguage(
          'fr',
          persistManual: false,
          syncProfile: false,
        );
        expect(NoesisLocaleService.currentCode, equals('fr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.profile),
        );
        expect(
          NoesisLocaleService.extractLanguageFromProfile(
            SupabaseService.userProfileNotifier.value,
          ),
          isNull,
        );

        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        expect(NoesisLocaleService.currentCode, equals('de'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );
      },
    );

    test(
      'F03-B3: extractLanguageFromProfile, applyProfileLanguageIfNoManualOverride, and saveUserLanguagePreference ignore corrupt/invalid payloads',
      () async {
        expect(NoesisLocaleService.extractLanguageFromProfile(null), isNull);
        expect(NoesisLocaleService.extractLanguageFromProfile(const {}), isNull);
        expect(
          NoesisLocaleService.extractLanguageFromProfile(
            const {'noesis_language': ''},
          ),
          isNull,
        );
        expect(
          NoesisLocaleService.extractLanguageFromProfile(
            const {'noesis_language': 'xx'},
          ),
          isNull,
        );
        expect(
          NoesisLocaleService.extractLanguageFromProfile(
            const {'stats': 'not-a-map'},
          ),
          isNull,
        );
        expect(
          NoesisLocaleService.extractLanguageFromProfile(
            const {
              'stats': {'noesis_language': 123},
            },
          ),
          isNull,
        );

        expect(
          NoesisLocaleService.extractLanguageFromProfile(
            const {
              'noesis_language': 'pt-PT',
              'stats': {'noesis_language': 'de'},
            },
          ),
          equals('pt'),
        );
        expect(
          NoesisLocaleService.extractLanguageFromProfile(
            const {
              'noesis_language': 'invalid',
              'stats': {'noesis_language': 'ar'},
            },
          ),
          equals('ar'),
        );

        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        await NoesisLocaleService.applyProfileLanguageIfNoManualOverride(
          const {
            'stats': {'noesis_language': 'xx'},
          },
        );
        expect(NoesisLocaleService.currentCode, equals('de'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );

        final profileBefore = SupabaseService.userProfileNotifier.value;
        await SupabaseService.saveUserLanguagePreference('xx');
        expect(SupabaseService.userProfileNotifier.value, equals(profileBefore));
        expect(
          NoesisLocaleService.extractLanguageFromProfile(
            SupabaseService.userProfileNotifier.value,
          ),
          isNull,
        );
      },
    );

    test(
      'F03-B4: full 4-tier precedence chain (manual > profile > auto > en) holds across simulated restarts and loadFullProfile',
      () async {
        // Tier 4: unsupported OS -> en (auto)
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('th', 'TH')],
        );
        expect(NoesisLocaleService.currentCode, equals('en'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );

        // Tier 3: supported OS -> it (auto)
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('it', 'IT')],
        );
        expect(NoesisLocaleService.currentCode, equals('it'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );

        // Tier 2: saved profile -> ru (profile) beats OS it (auto)
        await SupabaseService.saveUserLanguagePreference('ru');
        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: true,
          platformLocalesOverride: const [Locale('it', 'IT')],
        );
        expect(NoesisLocaleService.currentCode, equals('ru'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.profile),
        );

        // Tier 1: manual selection -> vn (manual) beats profile ru and OS it
        await NoesisLocaleService.setLanguage('vn');
        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('it', 'IT')],
        );
        expect(NoesisLocaleService.currentCode, equals('vn'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        await SupabaseService.saveUserLanguagePreference('ru');
        await SupabaseService.loadFullProfile();
        expect(NoesisLocaleService.currentCode, equals('vn'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
      },
    );

    test(
      'F03-B5: persisted manual preference blocks subsequent applyProfileLanguageIfNoManualOverride even after restart',
      () async {
        await NoesisLocaleService.setLanguage('es');
        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        expect(NoesisLocaleService.currentCode, equals('es'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        await NoesisLocaleService.applyProfileLanguageIfNoManualOverride(
          const {
            'stats': {'noesis_language': 'jp'},
          },
        );
        expect(NoesisLocaleService.currentCode, equals('es'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
      },
    );

    test(
      'F03-B6: switching from RTL ar back to LTR pt clears RTL state and persists LTR across restart',
      () async {
        await NoesisLocaleService.setLanguage('ar');
        expect(NoesisLocaleService.isRtl, isTrue);
        expect(NoesisLocaleService.textDirection, equals(TextDirection.rtl));

        await NoesisLocaleService.setLanguage('pt');
        expect(NoesisLocaleService.isRtl, isFalse);
        expect(NoesisLocaleService.textDirection, equals(TextDirection.ltr));

        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('ar', 'SA')],
        );
        expect(NoesisLocaleService.currentCode, equals('pt'));
        expect(NoesisLocaleService.isRtl, isFalse);
        expect(NoesisLocaleService.textDirection, equals(TextDirection.ltr));
      },
    );
  });

  group('Feature 04: App Locale Binding & Date/Font Setup — Boundary & Corner', () {
    test(
      'F04-B1: intl DateFormat handles leap, year-boundary, and future dates across all 15 locales and invalid intlLocale fallback',
      () async {
        final boundaryDates = <DateTime>[
          DateTime(2024, 2, 29, 23, 59),
          DateTime(1999, 12, 31, 0, 0),
          DateTime(2030, 1, 1, 12, 30),
        ];

        for (final lang in NoesisLocaleService.supportedLanguages) {
          for (final dt in boundaryDates) {
            expect(
              DateFormat.yMMMMd(lang.intlLocale).format(dt).trim(),
              isNotEmpty,
              reason: 'yMMMMd empty for ${lang.intlLocale} on $dt',
            );
            expect(
              DateFormat.yMd(lang.intlLocale).format(dt).trim(),
              isNotEmpty,
              reason: 'yMd empty for ${lang.intlLocale} on $dt',
            );
            expect(
              DateFormat.Hm(lang.intlLocale).format(dt).trim(),
              isNotEmpty,
              reason: 'Hm empty for ${lang.intlLocale} on $dt',
            );
            expect(
              DateFormat.MMMM(lang.intlLocale).format(dt).trim(),
              isNotEmpty,
              reason: 'MMMM empty for ${lang.intlLocale} on $dt',
            );
          }
        }

        await NoesisLocaleService.ensureDateFormattingInitialized('xx_INVALID');
      },
    );

    testWidgets(
      'F04-B2: AsterTheme and NoesisApp DefaultTextStyle provide multi-script fontFamilyFallback for Arabic, CJK, and Cyrillic',
      (tester) async {
        expect(
          AsterTheme.scriptFontFamilyFallback,
          containsAll(const <String>[
            'Noto Sans Arabic',
            'Noto Sans CJK SC',
            'Noto Sans CJK JP',
            'Noto Sans CJK KR',
            'Noto Sans',
          ]),
        );

        expect(
          AsterTheme.activeLightThemeData().textTheme.bodyMedium?.fontFamilyFallback,
          isNotEmpty,
        );
        expect(
          AsterTheme.activeDarkThemeData().textTheme.bodyMedium?.fontFamilyFallback,
          isNotEmpty,
        );
        expect(
          AsterTheme.softClayTheme.textTheme.titleLarge?.fontFamilyFallback,
          isNotEmpty,
        );

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        final fallback = DefaultTextStyle.of(
          tester.element(find.byType(RootScreen)),
        ).style.fontFamilyFallback;
        expect(fallback, isNotNull);
        expect(
          fallback!,
          containsAll(const <String>['Noto Sans Arabic', 'Noto Sans CJK JP']),
        );
      },
    );

    testWidgets(
      'F04-B3: NoesisApp updates MaterialApp.locale, Localizations.localeOf, and Directionality across rapid multi-script cycles',
      (tester) async {
        await LocalizationTestHelpers.pumpNoesisApp(tester);

        for (final code in const ['ar', 'jp', 'cn', 'kr', 'ru', 'pt', 'en']) {
          await NoesisLocaleService.setLanguage(code);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          final expectedLocale = NoesisLocaleService.optionForCode(code).locale;
          final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
          expect(app.locale, equals(expectedLocale));

          final rootElement = tester.element(find.byType(RootScreen));
          expect(Localizations.localeOf(rootElement), equals(expectedLocale));
          expect(
            Directionality.of(rootElement),
            equals(code == 'ar' ? TextDirection.rtl : TextDirection.ltr),
          );
        }
      },
    );

    testWidgets(
      'F04-B4: NoesisL10n.watchCode falls back to Localizations.maybeLocaleOf when NoesisLocaleScope is absent',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'en');
        late String observedCode;
        late String observedLabel;

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('fr', 'FR'),
            supportedLocales: NoesisLocaleService.supportedFlutterLocales,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Builder(
              builder: (context) {
                observedCode = NoesisL10n.watchCode(context);
                observedLabel = context.tr('Configurações');
                return Text(observedLabel);
              },
            ),
          ),
        );
        await tester.pump();

        expect(observedCode, equals('fr'));
        expect(
          observedLabel,
          equals(NoesisL10n.translations['fr']!['Configurações']),
        );
        expect(
          observedLabel,
          isNot(equals(NoesisL10n.translations['en']!['Configurações'])),
        );
      },
    );

    testWidgets(
      'F04-B5: NoesisApp renders mixed Arabic, CJK, Cyrillic, and Latin scripts in both light and dark themes without exceptions',
      (tester) async {
        addTearDown(() => AsterTheme.setThemeMode(ThemeMode.light));

        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        AsterTheme.setThemeMode(ThemeMode.dark);
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        expect(tester.takeException(), isNull);

        for (final step in const <(String, ThemeMode)>[
          ('jp', ThemeMode.light),
          ('cn', ThemeMode.dark),
          ('ru', ThemeMode.light),
          ('br', ThemeMode.light),
        ]) {
          await NoesisLocaleService.setLanguage(step.$1);
          AsterTheme.setThemeMode(step.$2);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
