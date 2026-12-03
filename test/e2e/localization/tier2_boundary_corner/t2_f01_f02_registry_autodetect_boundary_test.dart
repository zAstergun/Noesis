import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/main.dart';
import 'package:noesis/widgets/country_flag_icon.dart';

import '../helpers/localization_test_helpers.dart';

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('Feature 01: 15-Language Canonical Registry — Boundary & Corner', () {
    test(
      'F01-B1: normalizeCode normalizes regional, script, underscore, case, and whitespace variants and rejects invalid codes',
      () {
        const validInputs = <String, String>{
          '  PT_pt  ': 'pt',
          'pt-Latn-PT': 'pt',
          'PT-AO': 'br',
          'pt_br': 'br',
          'zh_Hans_CN': 'cn',
          'zh-Hant-TW': 'cn',
          'zh-HK': 'cn',
          'es_419': 'es',
          'es-MX': 'es',
          'en_AU': 'en',
          'ar_EG': 'ar',
          'in-ID': 'id',
          'ja_JP': 'jp',
          'ko_KR': 'kr',
          'vi_VN': 'vn',
        };

        for (final entry in validInputs.entries) {
          expect(
            NoesisLocaleService.normalizeCode(entry.key),
            equals(entry.value),
            reason: 'Expected normalizeCode("${entry.key}") == "${entry.value}"',
          );
        }

        const invalidInputs = <String?>[
          null,
          '',
          '   ',
          '\t\n',
          '-PT',
          'xx',
          'xx-YY',
          'und',
          'zxx',
          'sv-SE',
          'th-TH',
          'he-IL',
          'iw-IL',
          '123',
          'english',
        ];

        for (final raw in invalidInputs) {
          expect(
            NoesisLocaleService.normalizeCode(raw),
            isNull,
            reason: 'Expected normalizeCode($raw) to return null',
          );
        }
      },
    );

    test(
      'F01-B2: isSupportedCode strictly validates canonical codes while optionForCode normalizes aliases and falls back to en',
      () {
        expect(NoesisLocaleService.isSupportedCode('  BR  '), isTrue);
        expect(NoesisLocaleService.isSupportedCode(' ar '), isTrue);

        const nonCanonicalOrInvalid = <String?>[
          'ja',
          'zh',
          'ko',
          'vi',
          'in',
          'pt-PT',
          'pt-BR',
          'en-GB',
          'ar-SA',
          null,
          '',
          'xx',
        ];
        for (final code in nonCanonicalOrInvalid) {
          expect(
            NoesisLocaleService.isSupportedCode(code),
            isFalse,
            reason: 'isSupportedCode("$code") must strictly reject non-canonical/invalid codes',
          );
        }

        expect(NoesisLocaleService.optionForCode('ja').code, equals('jp'));
        expect(NoesisLocaleService.optionForCode('zh-Hant-TW').code, equals('cn'));
        expect(NoesisLocaleService.optionForCode('in').code, equals('id'));
        expect(NoesisLocaleService.optionForCode('pt-PT').code, equals('pt'));

        for (final fallbackInput in <String?>[null, '', '   ', 'sv-SE']) {
          expect(
            NoesisLocaleService.optionForCode(fallbackInput).code,
            equals(NoesisLocaleService.defaultFallbackCode),
            reason: 'optionForCode($fallbackInput) must fall back to en',
          );
        }
      },
    );

    test(
      'F01-B3: registry metadata maintains 1:1 parity with NoesisL10n.translations and unique locale identifiers',
      () {
        final supported = NoesisLocaleService.supportedLanguages;
        expect(supported, hasLength(15));
        expect(
          NoesisL10n.translations.keys.toSet(),
          equals(supported.map((l) => l.code).toSet()),
        );

        final aiNames = <String>{};
        for (final lang in supported) {
          final country = lang.locale.countryCode ?? '';
          expect(
            RegExp(r'^[A-Z]{2}$').hasMatch(country),
            isTrue,
            reason: '${lang.code} countryCode "$country" must be 2 uppercase letters',
          );
          expect(
            lang.bcp47,
            equals('${lang.locale.languageCode}-$country'),
          );
          expect(
            lang.intlLocale,
            equals('${lang.locale.languageCode}_$country'),
          );
          expect(
            aiNames.add(lang.aiLanguageName),
            isTrue,
            reason: 'Duplicate aiLanguageName: ${lang.aiLanguageName}',
          );
          expect(
            (NoesisL10n.translations['en']?[lang.regionKey] ?? '').trim(),
            isNotEmpty,
            reason: 'Missing en translation for regionKey "${lang.regionKey}"',
          );
          expect(
            (NoesisL10n.translations['br']?[lang.regionKey] ?? '').trim(),
            isNotEmpty,
            reason: 'Missing br translation for regionKey "${lang.regionKey}"',
          );
        }

        final br = NoesisLocaleService.optionForCode('br');
        final pt = NoesisLocaleService.optionForCode('pt');
        expect(br.nativeName, equals('Português'));
        expect(pt.nativeName, equals('Português'));
        expect(br.regionKey, equals('Brasil'));
        expect(pt.regionKey, equals('Portugal'));
        expect(br.aiLanguageName, isNot(equals(pt.aiLanguageName)));
        expect(supported.where((l) => l.isRtl).map((l) => l.code).toList(), equals(['ar']));
      },
    );

    test(
      'F01-B4: NoesisL10n.tr handles missing keys, empty keys, unsupported overrideCode, null args, and unused args',
      () {
        const missingKey = '__missing_boundary_key_xyz__';
        for (final code in ['br', 'en', 'ar', 'jp']) {
          expect(
            NoesisL10n.tr(missingKey, null, code),
            equals(missingKey),
          );
        }

        expect(NoesisL10n.tr('', null, 'en'), equals(''));

        expect(
          NoesisL10n.tr('Idioma e Região', null, 'xx'),
          equals(NoesisL10n.translations['en']!['Idioma e Região']),
        );

        expect(
          NoesisL10n.tr(
            'Idioma: {name}',
            const {'name': null, 'extra': 123},
            'en',
          ),
          equals('Language: '),
        );
      },
    );

    testWidgets(
      'F01-B5: CountryFlagIcon renders gracefully for unknown, empty, uppercase, and extreme-size inputs',
      (tester) async {
        await LocalizationTestHelpers.pumpScreen(
          tester,
          const Center(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                CountryFlagIcon(code: ''),
                CountryFlagIcon(code: 'XX'),
                CountryFlagIcon(code: 'BR'),
                CountryFlagIcon(
                  code: 'PT',
                  width: 12,
                  height: 8,
                  borderRadius: 0,
                ),
                CountryFlagIcon(
                  code: 'AR',
                  width: 64,
                  height: 44,
                  borderRadius: 12,
                ),
              ],
            ),
          ),
        );

        expect(find.byType(CountryFlagIcon), findsNWidgets(5));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Feature 02: Auto-Detection & English Fallback — Boundary & Corner', () {
    test(
      'F02-B1: detectLanguageCodeFromLocales distinguishes pt-PT from pt-BR and Lusophone regional variants',
      () {
        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [Locale('pt', 'PT')],
          ),
          equals('pt'),
        );
        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [
              Locale.fromSubtags(
                languageCode: 'pt',
                scriptCode: 'Latn',
                countryCode: 'PT',
              ),
            ],
          ),
          equals('pt'),
        );

        for (final lusophone in const <Locale>[
          Locale('pt', 'BR'),
          Locale('pt'),
          Locale('pt', ''),
          Locale('pt', 'AO'),
          Locale('pt', 'MZ'),
          Locale('pt', 'CV'),
        ]) {
          expect(
            NoesisLocaleService.detectLanguageCodeFromLocales([lusophone]),
            equals('br'),
            reason: 'Expected $lusophone to resolve to br',
          );
        }

        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [Locale('pt', 'BR'), Locale('pt', 'PT')],
          ),
          equals('br'),
        );
        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [Locale('pt', 'PT'), Locale('pt', 'BR')],
          ),
          equals('pt'),
        );
      },
    );

    test(
      'F02-B2: detectLanguageCodeFromLocales resolves multi-script Chinese, LATAM Spanish, Arabic regions, and legacy Indonesian in',
      () {
        const cases = <(List<Locale>, String)>[
          (
            [
              Locale.fromSubtags(
                languageCode: 'zh',
                scriptCode: 'Hans',
                countryCode: 'SG',
              ),
            ],
            'cn',
          ),
          ([Locale('zh', 'HK')], 'cn'),
          ([Locale('zh', 'TW')], 'cn'),
          ([Locale('es', '419')], 'es'),
          ([Locale('es', 'AR')], 'es'),
          ([Locale('ar', 'MA')], 'ar'),
          ([Locale('ar', 'AE')], 'ar'),
          ([Locale('in', 'ID')], 'id'),
          ([Locale('in')], 'id'),
        ];

        for (final entry in cases) {
          expect(
            NoesisLocaleService.detectLanguageCodeFromLocales(entry.$1),
            equals(entry.$2),
            reason: 'Failed for locales ${entry.$1}',
          );
        }
      },
    );

    test(
      'F02-B3: detectLanguageCodeFromLocales falls back to en for unsupported, malformed, and empty lists while honoring priority order',
      () {
        const unsupportedLists = <List<Locale>>[
          [Locale('und')],
          [Locale('sv', 'SE')],
          [Locale('th', 'TH')],
          [Locale('he', 'IL')],
          [Locale('uk', 'UA')],
          [Locale('xx', 'YY')],
          <Locale>[],
        ];

        for (final locales in unsupportedLists) {
          expect(
            NoesisLocaleService.detectLanguageCodeFromLocales(locales),
            equals('en'),
            reason: 'Expected English fallback for $locales',
          );
        }

        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [
              Locale('und'),
              Locale('sv', 'SE'),
              Locale('th', 'TH'),
              Locale('vi', 'VN'),
            ],
          ),
          equals('vn'),
        );

        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [
              Locale('sv', 'SE'),
              Locale('en', 'US'),
              Locale('fr', 'FR'),
            ],
          ),
          equals('en'),
        );
      },
    );

    testWidgets(
      'F02-B4: NoesisApp didChangeLocales transitions dynamically across RTL, pt-PT, and unsupported English fallback when source is auto',
      (tester) async {
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('sv', 'SE')],
        );
        await LocalizationTestHelpers.pumpNoesisApp(tester);

        expect(NoesisLocaleService.currentCode, equals('en'));
        expect(NoesisLocaleService.selectionSource, equals(NoesisLocaleSource.auto));

        NoesisLocaleService.platformLocalesOverrideForTesting = null;
        addTearDown(() {
          NoesisLocaleService.platformLocalesOverrideForTesting = null;
          tester.platformDispatcher.clearLocalesTestValue();
        });
        addTearDown(
          () => tester.binding.setLocales(const [Locale('pt', 'BR')]),
        );

        tester.platformDispatcher.localesTestValue = const [Locale('ar', 'EG')];
        await tester.binding.setLocales(const [Locale('ar', 'EG')]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(NoesisLocaleService.currentCode, equals('ar'));
        expect(
          Directionality.of(tester.element(find.byType(RootScreen))),
          equals(TextDirection.rtl),
        );

        tester.platformDispatcher.localesTestValue = const [Locale('pt', 'PT')];
        await tester.binding.setLocales(const [Locale('pt', 'PT')]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(NoesisLocaleService.currentCode, equals('pt'));
        expect(
          Directionality.of(tester.element(find.byType(RootScreen))),
          equals(TextDirection.ltr),
        );

        tester.platformDispatcher.localesTestValue = const [Locale('th', 'TH')];
        await tester.binding.setLocales(const [Locale('th', 'TH')]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(NoesisLocaleService.currentCode, equals('en'));
        expect(
          Directionality.of(tester.element(find.byType(RootScreen))),
          equals(TextDirection.ltr),
        );

        NoesisLocaleService.platformLocalesOverrideForTesting = const <Locale>[];
        await NoesisLocaleService.handlePlatformLocalesChanged();
        await tester.pump();
        expect(NoesisLocaleService.currentCode, equals('en'));
      },
    );

    test(
      'F02-B5: detectLanguageCodeFromLocales handles duplicate and mixed-priority locale lists deterministically',
      () {
        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [Locale('ja', 'JP'), Locale('ja')],
          ),
          equals('jp'),
        );
        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [
              Locale('pt', 'PT'),
              Locale('en', 'US'),
              Locale('pt', 'BR'),
            ],
          ),
          equals('pt'),
        );
        expect(
          NoesisLocaleService.detectLanguageCodeFromLocales(
            const [
              Locale('nl', 'NL'),
              Locale('nl', 'BE'),
              Locale('de', 'DE'),
            ],
          ),
          equals('nl'),
        );
      },
    );
  });
}
