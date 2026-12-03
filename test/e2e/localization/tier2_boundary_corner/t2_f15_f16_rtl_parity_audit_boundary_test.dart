import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:noesis/core/localization/agent_intent_keywords.dart';
import 'package:noesis/core/localization/natural_date_keywords.dart';
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/features/auth/auth_screen.dart';
import 'package:noesis/features/landing/landing_screen.dart';
import 'package:noesis/features/quizzes/data/exam_models_catalog.dart';
import 'package:noesis/features/settings/settings_screen.dart';
import 'package:noesis/main.dart';
import 'package:noesis/widgets/desktop_top_bar.dart';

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

List<String> _findUnconditionalLtrOverrides(
  String normalizedPath,
  String content,
) {
  final allowedPattern = RegExp(
    r'(\?\?\s*TextDirection\.ltr|\?[^;\n]*:\s*TextDirection\.ltr)',
  );
  final lines = content.split('\n');
  final violations = <String>[];

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (!line.contains('TextDirection.ltr')) continue;
    if (allowedPattern.hasMatch(line)) continue;

    if (normalizedPath.endsWith('/flashcards_screen.dart') &&
        line.trim() == 'textDirection: TextDirection.ltr,') {
      final startIdx = math.max(0, i - 15);
      final window = lines.sublist(startIdx, i + 1).join('\n');
      final lastPainterIdx = window.lastIndexOf('TextPainter(');
      final lastDirectionalityIdx = window.lastIndexOf('Directionality(');
      if (lastPainterIdx >= 0 && lastPainterIdx > lastDirectionalityIdx) {
        continue;
      }
    }

    violations.add('$normalizedPath:L${i + 1}: ${line.trim()}');
  }
  return violations;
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

  group('F15 — Arabic (ar) RTL Mirroring & Typography (Boundary)', () {
    testWidgets(
      'F15-T1: Dynamic locale switch from Arabic RTL (ar) to English LTR (en) and back via NoesisLocaleService updates NoesisApp Directionality immediately',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        await LocalizationTestHelpers.pumpNoesisApp(tester);

        final rootFinder = find.byType(RootScreen);
        expect(rootFinder, findsOneWidget);
        expect(
          Directionality.of(tester.element(rootFinder)),
          equals(TextDirection.rtl),
        );

        await NoesisLocaleService.setLanguage('en');
        await tester.pump();
        expect(
          Directionality.of(tester.element(rootFinder)),
          equals(TextDirection.ltr),
        );

        await NoesisLocaleService.setLanguage('ar');
        await tester.pump();
        expect(
          Directionality.of(tester.element(rootFinder)),
          equals(TextDirection.rtl),
        );
      },
    );

    testWidgets(
      'F15-T2: RootScreen narrow mobile shell (360x780) in Arabic (ar) renders RTL without RenderFlex overflow and places mobile_menu_button symmetrically vs LTR',
      (tester) async {
        const size = Size(360, 780);

        await LocalizationTestHelpers.resetState(initialCode: 'en');
        await LocalizationTestHelpers.pumpScreen(
          tester,
          const RootScreen(),
          screenSize: size,
        );
        await TestAppHarness.drainAsync(tester);
        final enMenuDx = tester
            .getCenter(find.byKey(const Key('mobile_menu_button')))
            .dx;

        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(tester, const RootScreen(), screenSize: size);
          await TestAppHarness.drainAsync(tester);

          final rootFinder = find.byType(RootScreen);
          expect(
            Directionality.of(tester.element(rootFinder)),
            equals(TextDirection.rtl),
          );

          final arMenuDx = tester
              .getCenter(find.byKey(const Key('mobile_menu_button')))
              .dx;
          expect(
            (enMenuDx + arMenuDx - 360.0).abs() < 40.0 ||
                (arMenuDx < 180.0 && enMenuDx > 180.0),
            isTrue,
            reason:
                'Expected RTL mobile menu mirroring: en=$enMenuDx, ar=$arMenuDx',
          );
        });

        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F15-T3: LandingScreen floating pill header mirrors landing_language_button, landing_theme_button, and landing_nav_login_button order in Arabic RTL and renders 360x780 without overflow',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        await LocalizationTestHelpers.pumpScreen(
          tester,
          LandingScreen(onOpenLogin: () {}),
          screenSize: const Size(1280, 800),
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
        expect(langRect.left, greaterThanOrEqualTo(themeRect.right));
        expect(themeRect.left, greaterThanOrEqualTo(loginRect.right));

        const mobileSize = Size(360, 780);
        final overflows = await _runUnmasked(tester, mobileSize, () async {
          await _pumpWrapped(
            tester,
            LandingScreen(onOpenLogin: () {}),
            screenSize: mobileSize,
          );
        });
        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F15-T4: DesktopTopBar theme picker popover anchors near top_bar_theme_toggle on the left side in Arabic RTL',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        const size = Size(1280, 800);
        await LocalizationTestHelpers.pumpScreen(
          tester,
          Scaffold(
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(DesktopTopBar.height),
              child: DesktopTopBar(onOpenNotifications: () {}),
            ),
            body: const SizedBox.shrink(),
          ),
          screenSize: size,
        );

        final toggleFinder = find.byKey(const Key('top_bar_theme_toggle'));
        final toggleCenter = tester.getCenter(toggleFinder);
        expect(
          toggleCenter.dx,
          lessThan(640),
          reason: 'Theme toggle must be on the left half in Arabic RTL',
        );

        await tester.tap(toggleFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        final itemFinder = find.byKey(
          const Key('theme_picker_item_soft_clay_nevoa'),
        );
        expect(itemFinder, findsOneWidget);
        final popoverCenter = tester.getCenter(itemFinder);
        expect(
          popoverCenter.dx,
          lessThan(640),
          reason:
              'Theme picker popover must mirror to the left half near top_bar_theme_toggle in RTL (got dx=${popoverCenter.dx})',
        );

        Navigator.of(tester.element(itemFinder)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);
      },
    );

    testWidgets(
      'F15-T5: AuthScreen and SettingsScreen render in Arabic (ar) RTL at 360x780 with TextDirection.rtl, Arabic glyphs, and zero RenderFlex overflow',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        const size = Size(360, 780);

        final authOverflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            AuthScreen(onAuthenticated: () {}),
            screenSize: size,
          );
          expect(
            Directionality.of(tester.element(find.byType(AuthScreen))),
            equals(TextDirection.rtl),
          );
          expect(
            find.textContaining(RegExp(r'[\u0600-\u06FF]')),
            findsWidgets,
          );
        });
        expect(authOverflows, isEmpty);

        final settingsOverflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            const SettingsScreen(),
            screenSize: size,
          );
          await TestAppHarness.drainAsync(tester);

          expect(
            Directionality.of(tester.element(find.byType(SettingsScreen))),
            equals(TextDirection.rtl),
          );
          final arOption = find.byKey(const Key('settings_lang_option_ar'));
          await tester.ensureVisible(arOption);
          expect(arOption, findsOneWidget);
        });
        expect(settingsOverflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'F15-T6: Static RTL hygiene scan across lib/features, lib/widgets, and lib/main.dart ensures zero unconditional TextDirection.ltr overrides',
      () {
        expect(
          _findUnconditionalLtrOverrides(
            'lib/widgets/hypothetical.dart',
            'return Directionality(textDirection: TextDirection.ltr, child: child);',
          ),
          hasLength(1),
        );
        expect(
          _findUnconditionalLtrOverrides(
            'lib/features/flashcards/flashcards_screen.dart',
            'return Directionality(textDirection: TextDirection.ltr, child: child);',
          ),
          hasLength(1),
        );

        final rootPath = LocalizationTestHelpers.projectRoot().path;
        final files = <File>[
          File('$rootPath${Platform.pathSeparator}lib${Platform.pathSeparator}main.dart'),
          ...LocalizationTestHelpers.listDartFilesUnder('lib/features'),
          ...LocalizationTestHelpers.listDartFilesUnder('lib/widgets'),
        ];

        final violations = <String>[];
        for (final file in files) {
          final normalized = file.path.replaceAll('\\', '/');
          violations.addAll(
            _findUnconditionalLtrOverrides(normalized, file.readAsStringSync()),
          );
        }

        expect(
          violations,
          isEmpty,
          reason: 'Unconditional TextDirection.ltr overrides found: $violations',
        );
      },
    );
  });

  group('F16 — Static Residue Audit & 15-Locale Parity (Boundary)', () {
    test(
      'F16-T1: All 15 translation maps contain zero whitespace-only values and balanced {param} braces, and NoesisL10n.tr handles null/extra/unknown arg boundaries',
      () {
        final maps = LocalizationTestHelpers.parseTranslationMaps();
        expect(maps.keys.toSet(), equals(LocalizationTestHelpers.all15LanguageCodes.toSet()));

        for (final langEntry in maps.entries) {
          final code = langEntry.key;
          for (final entry in langEntry.value.entries) {
            final value = entry.value;
            expect(
              value.trim(),
              isNotEmpty,
              reason: 'Whitespace-only value for "${entry.key}" in $code',
            );
            final openCount = '{'.allMatches(value).length;
            final closeCount = '}'.allMatches(value).length;
            expect(
              openCount,
              equals(closeCount),
              reason: 'Unbalanced braces in $code key "${entry.key}": "$value"',
            );
          }
        }

        expect(
          NoesisL10n.tr(
            'Idioma: {name}',
            const {'name': null, 'unused': 'x'},
            'en',
          ),
          equals('Language: '),
        );
        expect(
          NoesisL10n.tr('__unknown_boundary_key__', const {'a': 1}, 'ar'),
          equals('__unknown_boundary_key__'),
        );
      },
    );

    test(
      'F16-T2: All 13 non-Portuguese/non-Spanish translation maps have zero Portuguese leakage (0/3515), and Spanish (es) matches only the 5 documented shared cognates',
      () {
        final maps = LocalizationTestHelpers.parseTranslationMaps();
        const documentedEsCognates = <String>[
          'Meta Semanal',
          'Editar Perfil',
          'Mundo Árabe',
          'Saldo insuficiente',
          'IA, temas e idioma',
        ];
        final esCognatePatterns = <RegExp>[
          for (final c in documentedEsCognates)
            RegExp(RegExp.escape(c), caseSensitive: false),
        ];

        for (final code in LocalizationTestHelpers.all15LanguageCodes) {
          if (code == 'br' || code == 'pt') continue;
          final langMap = maps[code]!;
          final leaks = <String>[];

          for (final entry in langMap.entries) {
            if (!LocalizationTestHelpers.containsPortugueseLeakage(entry.value)) {
              continue;
            }
            if (code == 'es') {
              var remainder = entry.value;
              for (final pattern in esCognatePatterns) {
                remainder = remainder.replaceAll(pattern, ' ');
              }
              if (!LocalizationTestHelpers.containsPortugueseLeakage(remainder)) {
                continue;
              }
            }
            leaks.add('${entry.key} => ${entry.value}');
          }

          expect(
            leaks,
            isEmpty,
            reason:
                'Portuguese leakage detected in lang_$code (${leaks.length} entries): ${leaks.take(5).toList()}',
          );
        }
      },
    );

    test(
      'F16-T3: NoesisL10n.tr never leaks Portuguese fallback when active language is changed and rejects legacy dev warning banner key across all 15 languages',
      () {
        final maps = LocalizationTestHelpers.parseTranslationMaps();
        for (final code in LocalizationTestHelpers.all15LanguageCodes) {
          final joined = '${maps[code]!.keys.join('\n')}\n${maps[code]!.values.join('\n')}';
          expect(
            joined,
            isNot(contains('As traduções completas estão em desenvolvimento')),
          );
          expect(
            joined,
            isNot(contains('Sua seleção fica registrada no perfil')),
          );
        }

        const shellKeys = <String>[
          'Simulados',
          'Cadernos',
          'Configurações',
          'Desempenho',
          'Diário de Estudos',
          'Entrar na Aster Account',
        ];
        for (final code in LocalizationTestHelpers.all15LanguageCodes) {
          if (code == 'br' || code == 'pt') continue;
          for (final key in shellKeys) {
            final translated = NoesisL10n.tr(key, null, code);
            expect(translated.trim(), isNotEmpty);
            expect(
              translated,
              isNot(equals(NoesisL10n.tr(key, null, 'br'))),
              reason: 'Shell key "$key" fell back to br in $code',
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(translated),
              isFalse,
              reason: 'Shell key "$key" leaked PT in $code: $translated',
            );
          }
        }
      },
    );

    test(
      'F16-T4: Static scan across lib/ and localization domain lexicons verifies zero unlocalized Portuguese UI residue',
      () {
        final rootPath = LocalizationTestHelpers.projectRoot().path;
        final filesToScan = <File>[
          File('$rootPath${Platform.pathSeparator}lib${Platform.pathSeparator}main.dart'),
          ...LocalizationTestHelpers.listDartFilesUnder('lib/features'),
          ...LocalizationTestHelpers.listDartFilesUnder('lib/widgets'),
          ...LocalizationTestHelpers.listDartFilesUnder('lib/core'),
        ];

        final residue = <String>[];
        for (final file in filesToScan) {
          final normalized = file.path.replaceAll('\\', '/');
          if (normalized.contains('/lib/core/localization/') ||
              normalized.contains('/lib/core/l10n/') ||
              normalized.endsWith('/lib/core/locale_service.dart')) {
            continue;
          }
          final markers = LocalizationTestHelpers.findPortugueseUiMarkers(
            file.readAsStringSync(),
          );
          if (markers.isNotEmpty) {
            residue.add('$normalized -> ${markers.take(5).join("; ")}');
          }
        }
        expect(
          residue,
          isEmpty,
          reason: 'Portuguese UI residue found: ${residue.take(10).toList()}',
        );

        expect(
          NaturalDateKeywords.tomorrowTokens,
          containsAll(const ['tomorrow', 'mañana', 'demain', 'morgen']),
        );
        expect(
          AgentIntentKeywords.createActionVerbs,
          containsAll(const ['create', 'schedule', 'delete', 'remove']),
        );
      },
    );

    test(
      'F16-T5: Cross-check pubspec.yaml exam assets, all 15 lang_*.dart files, and ExamModelsCatalog assetPath integrity on disk',
      () {
        final rootPath = LocalizationTestHelpers.projectRoot().path;
        for (final model in ExamModelsCatalog.models) {
          final file = File(
            '$rootPath${Platform.pathSeparator}${model.assetPath.replaceAll('/', Platform.pathSeparator)}',
          );
          expect(
            file.existsSync(),
            isTrue,
            reason: 'Missing ExamModelsCatalog assetPath: ${file.path}',
          );
          expect(file.lengthSync(), greaterThan(0));
        }

        final pubspec = LocalizationTestHelpers.readProjectFile('pubspec.yaml');
        final declaredDirs = RegExp(r'exemplos_simulados/[^\s]+/')
            .allMatches(pubspec)
            .map((m) => m.group(0)!)
            .toSet();
        expect(declaredDirs, hasLength(38));

        for (final dirRel in declaredDirs) {
          final dir = Directory(
            '$rootPath${Platform.pathSeparator}${dirRel.replaceAll('/', Platform.pathSeparator)}',
          );
          expect(dir.existsSync(), isTrue, reason: 'Missing asset dir $dirRel');
        }

        for (final code in LocalizationTestHelpers.all15LanguageCodes) {
          final file = File(
            '$rootPath${Platform.pathSeparator}lib${Platform.pathSeparator}core'
            '${Platform.pathSeparator}localization${Platform.pathSeparator}translations'
            '${Platform.pathSeparator}lang_$code.dart',
          );
          expect(file.existsSync(), isTrue);
          final cap = '${code[0].toUpperCase()}${code.substring(1)}';
          expect(
            file.readAsStringSync(),
            contains('Map<String, String> lang$cap'),
          );
        }
      },
    );
  });
}
