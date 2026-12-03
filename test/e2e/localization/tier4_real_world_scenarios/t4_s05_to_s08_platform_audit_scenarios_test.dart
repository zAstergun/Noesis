import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:noesis/core/gemini_service.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/noesis_agent_tools.dart';
import 'package:noesis/core/notifications_service.dart';
import 'package:noesis/core/supabase_service.dart';
import 'package:noesis/features/calendar/calendar_screen.dart';
import 'package:noesis/features/flashcards/flashcards_screen.dart';
import 'package:noesis/features/landing/landing_screen.dart';
import 'package:noesis/features/quizzes/data/exam_models_catalog.dart';
import 'package:noesis/features/quizzes/quiz_screen.dart';
import 'package:noesis/features/settings/settings_screen.dart';
import 'package:noesis/main.dart';

import '../../harness/test_app_harness.dart';
import '../helpers/localization_test_helpers.dart';

const List<String> _kSpanishSharedCognates = <String>[
  'Meta Semanal',
  'Editar Perfil',
  'Mundo Árabe',
  'Saldo insuficiente',
  'IA, temas e idioma',
];

String _stripSpanishCognates(String text) {
  var result = text;
  for (final cognate in _kSpanishSharedCognates) {
    result = result.replaceAll(
      RegExp(RegExp.escape(cognate), caseSensitive: false),
      ' ',
    );
  }
  return result;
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

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('Tier 4 Real-World Scenarios 5–8', () {
    testWidgets(
      'Scenario 5 (F3, F5, F6, F10): Signed-in profile locale (ko) overridden by manual Landing switch (es) & persisted across relaunch',
      (tester) async {
        // Step 1: OS is de-DE, signed-in profile is 'ko' -> resolves to 'kr' (profile).
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        expect(NoesisLocaleService.currentCode, equals('de'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );

        await SupabaseService.saveUserLanguagePreference('ko');
        await NoesisLocaleService.applyProfileLanguageIfNoManualOverride(const {
          'stats': {'noesis_language': 'ko'},
        });
        expect(NoesisLocaleService.currentCode, equals('kr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.profile),
        );
        expect(NoesisLocaleService.bcp47, equals('ko-KR'));

        final authErr = SupabaseService.translateAuthError(
          'Invalid login credentials',
        );
        expect(authErr.trim(), isNotEmpty);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(authErr),
          isFalse,
        );

        final krNotifs = NotificationsService.buildNotificationsFromData(
          now: DateTime(2026, 11, 27, 9),
          events: const [],
          sessions: const [],
          weeklyGoalMinutes: 300,
          decks: const [],
          notebooks: const [],
          exams: const [],
          roadmaps: const [],
          hasConfiguredAiKey: false,
          hasWelcomeBonus: true,
        );
        for (final n in krNotifs) {
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              '${n.title} ${n.message}',
            ),
            isFalse,
          );
        }

        // Step 2: Explicit manual switch to Spanish (es) on LandingScreen.
        await LocalizationTestHelpers.pumpScreen(
          tester,
          LandingScreen(onOpenLogin: () {}),
        );
        await TestAppHarness.drainAsync(tester);

        await tester.tap(find.byKey(const Key('landing_language_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final esLandingOpt = find.byKey(const Key('landing_lang_option_es'));
        await tester.ensureVisible(esLandingOpt);
        await tester.tap(esLandingOpt);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('es'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        final ctaText = _extractAllTextUnder(
          tester,
          find.byKey(const Key('landing_nav_login_button')),
        );
        expect(ctaText.trim(), isNot('Acessar ferramenta'));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _stripSpanishCognates(ctaText),
          ),
          isFalse,
        );

        // Step 3: Verify in SettingsScreen & relaunch precedence (manual es > profile ko > OS de-DE).
        await LocalizationTestHelpers.pumpScreen(tester, const SettingsScreen());
        await TestAppHarness.drainAsync(tester);

        final esSettingsOpt = find.byKey(const Key('settings_lang_option_es'));
        await tester.ensureVisible(esSettingsOpt);
        await tester.pump();
        expect(esSettingsOpt, findsOneWidget);
        expect(
          find.textContaining('As traduções completas estão em desenvolvimento'),
          findsNothing,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('de', 'DE')],
        );
        await NoesisLocaleService.applyProfileLanguageIfNoManualOverride(const {
          'stats': {'noesis_language': 'ko'},
        });
        expect(NoesisLocaleService.currentCode, equals('es'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        final materialApp = tester.widget<MaterialApp>(
          find.byType(MaterialApp),
        );
        expect(materialApp.locale, equals(const Locale('es', 'ES')));

        final rootText = _extractAllTextUnder(tester, find.byType(RootScreen));
        expect(rootText, isNot(contains('Configurações')));
        expect(rootText, isNot(contains('Simulados')));
        expect(rootText, isNot(contains('Diário de Estudos')));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _stripSpanishCognates(rootText),
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'Scenario 6 (F2, F7, F8, F16): Windows Desktop 15-language installer independence vs app OS auto-detection & multiplatform config parity',
      (tester) async {
        // Step 1: Installer validation.
        final iss = LocalizationTestHelpers.readProjectFile(
          'scripts/noesis_setup.iss',
        );
        expect(iss, contains('ShowLanguageDialog=yes'));
        expect(iss, contains('LanguageDetectionMethod=uilanguage'));

        final langMatch = RegExp(
          r'\[Languages\]([\s\S]*?)(?:\r?\n\[|$)',
        ).firstMatch(iss);
        expect(langMatch, isNotNull);
        final langEntries = langMatch!
            .group(1)!
            .split(RegExp(r'\r?\n'))
            .map((l) => l.trim())
            .where((l) => l.startsWith('Name:'))
            .toList();
        expect(langEntries.length, equals(15));

        for (final isl in const [
          'scripts/isl/ChineseSimplified.isl',
          'scripts/isl/Vietnamese.isl',
          'scripts/isl/Indonesian.isl',
        ]) {
          final content = LocalizationTestHelpers.readProjectFile(isl);
          expect(content.length, greaterThan(1000));
          expect(content, contains('[LangOptions]'));
          expect(content, contains('[Messages]'));
          expect(content, contains('[CustomMessages]'));
          expect(content.startsWith('\uFEFF'), isFalse);
        }

        final rootPath = LocalizationTestHelpers.projectRoot().path;
        expect(
          Directory(
            '$rootPath${Platform.pathSeparator}scripts${Platform.pathSeparator}installer_languages',
          ).existsSync(),
          isFalse,
        );
        expect(RegExp(r'^\[Registry\]', multiLine: true).hasMatch(iss), isFalse);
        expect(RegExp(r'^\[INI\]', multiLine: true).hasMatch(iss), isFalse);
        expect(RegExp(r'^\[Code\]', multiLine: true).hasMatch(iss), isFalse);
        expect(iss, isNot(contains('{language}')));
        expect(iss, isNot(contains('--locale')));
        expect(iss, isNot(contains('--lang')));

        // Step 2: Native configs & pubspec parity.
        final manifest = LocalizationTestHelpers.readProjectFile(
          'android/app/src/main/AndroidManifest.xml',
        );
        expect(manifest, contains('android:supportsRtl="true"'));
        expect(manifest, contains('locale|layoutDirection'));

        final plist = LocalizationTestHelpers.readProjectFile(
          'ios/Runner/Info.plist',
        );
        for (final tag in const [
          'pt-BR',
          'en',
          'es',
          'ja',
          'zh',
          'ko',
          'vi',
          'id',
          'fr',
          'de',
          'it',
          'nl',
          'ru',
          'ar',
          'pt-PT',
        ]) {
          expect(plist, contains('<string>$tag</string>'));
        }

        final webIndex = LocalizationTestHelpers.readProjectFile(
          'web/index.html',
        );
        expect(webIndex, contains('<html lang="en">'));
        expect(webIndex, contains("'pt-PT'"));
        expect(webIndex, contains("'pt-BR'"));
        expect(
          webIndex.indexOf("tag === 'pt-pt'"),
          lessThan(webIndex.indexOf("tag === 'pt'")),
        );
        expect(
          LocalizationTestHelpers.readProjectFile('web/manifest.json'),
          contains('"lang": "en"'),
        );
        final pubspec = LocalizationTestHelpers.readProjectFile('pubspec.yaml');
        expect(pubspec, contains('flutter_localizations:'));
        expect(
          RegExp(r'exemplos_simulados/[^\s]+/').allMatches(pubspec).length,
          equals(38),
        );

        // Step 3: Runtime app auto-detection independence.
        final localeServiceSrc = LocalizationTestHelpers.readProjectFile(
          'lib/core/localization/noesis_locale_service.dart',
        );
        expect(localeServiceSrc, isNot(contains('Inno Setup')));
        expect(localeServiceSrc, isNot(contains('HKEY_')));

        for (final check in const <(Locale, String, Locale)>[
          (Locale('pt', 'PT'), 'pt', Locale('pt', 'PT')),
          (Locale('pt', 'BR'), 'br', Locale('pt', 'BR')),
          (Locale('sv', 'SE'), 'en', Locale('en', 'GB')),
          (Locale('ja', 'JP'), 'jp', Locale('ja', 'JP')),
        ]) {
          await NoesisLocaleService.resetForTesting(
            clearStoredPreference: true,
            platformLocalesOverride: [check.$1],
          );
          await LocalizationTestHelpers.pumpNoesisApp(tester);
          await TestAppHarness.drainAsync(tester);

          expect(NoesisLocaleService.currentCode, equals(check.$2));
          expect(
            NoesisLocaleService.selectionSource,
            equals(NoesisLocaleSource.auto),
          );
          final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
          expect(app.locale, equals(check.$3));

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
      },
    );

    testWidgets(
      'Scenario 7 (F4, F5, F9, F12, F15): Multi-script mobile (360x780) Arabic RTL (ar) & Japanese CJK (jp) Landing + Shell Navigation + Dialogs without overflow',
      (tester) async {
        final overflows = await _runWithOverflowCapture(
          tester,
          const Size(360, 780),
          () async {
            // Phase A: Arabic RTL mobile LandingScreen & dialog.
            await LocalizationTestHelpers.resetState(initialCode: 'ar');
            await tester.pumpWidget(
              TestAppHarness.wrapWidget(
                LandingScreen(onOpenLogin: () {}),
                screenSize: const Size(360, 780),
              ),
            );
            await tester.pump();
            await tester.runAsync(
              () => Future.delayed(const Duration(milliseconds: 30)),
            );
            await tester.pump();
            await GoogleFonts.pendingFonts();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 50));

            expect(
              Directionality.of(tester.element(find.byType(LandingScreen))),
              equals(TextDirection.rtl),
            );

            await tester.tap(find.byKey(const Key('landing_language_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(
              find.byKey(const Key('landing_language_dialog')),
              findsOneWidget,
            );
            for (final code in LocalizationTestHelpers.all15LanguageCodes) {
              expect(
                find.byKey(Key('landing_lang_option_$code')),
                findsOneWidget,
              );
            }
            Navigator.of(
              tester.element(find.byKey(const Key('landing_language_dialog'))),
            ).pop();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            await TestAppHarness.drainAsync(tester);

            // Arabic RTL mobile RootScreen + Hub + WeeklyGoalDialog + Flashcards + Calendar.
            await _pumpNoesisAppDirect(tester);
            await TestAppHarness.drainAsync(tester);
            expect(
              Directionality.of(tester.element(find.byType(RootScreen))),
              equals(TextDirection.rtl),
            );

            await tester.tap(find.byKey(const Key('mobile_menu_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(
              find.byKey(const Key('mobile_menu_hub_sheet')),
              findsOneWidget,
            );

            final goalCard = find.byKey(
              const Key('mobile_menu_weekly_goal_card'),
            );
            await tester.ensureVisible(goalCard);
            await tester.tap(goalCard);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            await TestAppHarness.drainAsync(tester);

            final weeklyTab = find.byKey(const Key('goal_mode_weekly_tab'));
            expect(weeklyTab, findsOneWidget);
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

            // Navigate to Flashcards (2).
            await tester.tap(find.byKey(const Key('mobile_menu_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            final fcItem = find.byKey(const Key('mobile_menu_item_2'));
            await tester.ensureVisible(fcItem);
            await tester.tap(fcItem);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);
            expect(find.byType(FlashcardsScreen), findsOneWidget);
            expect(
              Directionality.of(tester.element(find.byType(FlashcardsScreen))),
              equals(TextDirection.rtl),
            );

            // Navigate to Calendar (5).
            await tester.tap(find.byKey(const Key('mobile_menu_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            final calItem = find.byKey(const Key('mobile_menu_item_5'));
            await tester.ensureVisible(calItem);
            await tester.tap(calItem);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);
            expect(find.byType(CalendarScreen), findsOneWidget);
            expect(
              Directionality.of(tester.element(find.byType(CalendarScreen))),
              equals(TextDirection.rtl),
            );
            expect(
              _extractAllTextUnder(tester, find.byType(CalendarScreen)),
              contains(DateFormat.yMMMM('ar_SA').format(DateTime.now())),
            );

            // Phase B: Switch to Japanese CJK on 360x780 mobile.
            await NoesisLocaleService.setLanguage('jp');
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
            await TestAppHarness.drainAsync(tester);

            expect(
              Directionality.of(tester.element(find.byType(RootScreen))),
              equals(TextDirection.ltr),
            );
            expect(
              tester.widget<MaterialApp>(find.byType(MaterialApp)).locale,
              equals(const Locale('ja', 'JP')),
            );

            await tester.tap(find.byKey(const Key('mobile_menu_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            final settingsItem = find.byKey(const Key('mobile_menu_item_6'));
            await tester.ensureVisible(settingsItem);
            await tester.tap(settingsItem);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);
            expect(find.byType(SettingsScreen), findsOneWidget);

            await tester.tap(find.byKey(const Key('mobile_menu_button')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            final quizItem = find.byKey(const Key('mobile_menu_item_1'));
            await tester.ensureVisible(quizItem);
            await tester.tap(quizItem);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);
            expect(
              find.byKey(const Key('quiz_official_model_mode_card')),
              findsOneWidget,
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(
                _extractAllTextUnder(tester, find.byType(QuizScreen)),
              ),
              isFalse,
            );
          },
        );

        expect(
          overflows,
          isEmpty,
          reason: 'Mobile 360x780 Arabic RTL & CJK navigation must not overflow: $overflows',
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'Scenario 8 (F1, F13, F14, F16): Cross-module static & runtime audit — zero Portuguese residue & full 15-locale parity',
      () async {
        // Part 1: Full 15-language map parity, placeholder integrity, zero PT leaks.
        final maps = LocalizationTestHelpers.parseTranslationMaps();
        expect(maps.keys.length, equals(15));
        final brMap = maps['br']!;
        final brKeys = brMap.keys.toSet();
        final tokenRegex = RegExp(r'\{[a-zA-Z0-9_]+\}');

        for (final code in LocalizationTestHelpers.all15LanguageCodes) {
          final langMap = maps[code]!;
          expect(langMap.length, equals(brMap.length));
          expect(brKeys.difference(langMap.keys.toSet()), isEmpty);
          expect(langMap.keys.toSet().difference(brKeys), isEmpty);

          for (final entry in langMap.entries) {
            expect(
              entry.value.trim(),
              isNotEmpty,
              reason: 'Empty translation in $code for key ${entry.key}',
            );
            final expectedTokens = tokenRegex
                .allMatches(brMap[entry.key]!)
                .map((m) => m.group(0)!)
                .toSet();
            final actualTokens = tokenRegex
                .allMatches(entry.value)
                .map((m) => m.group(0)!)
                .toSet();
            expect(
              actualTokens,
              equals(expectedTokens),
              reason: 'Token mismatch in $code for key ${entry.key}',
            );

            if (code != 'br' && code != 'pt') {
              final textToCheck =
                  code == 'es' ? _stripSpanishCognates(entry.value) : entry.value;
              expect(
                LocalizationTestHelpers.containsPortugueseLeakage(textToCheck),
                isFalse,
                reason:
                    'Portuguese leakage in lang_$code for key "${entry.key}": ${entry.value}',
              );
            }
          }
        }

        // Part 2: Static residue & hardcoded pt_BR / LTR scan across lib/.
        final rootPath = LocalizationTestHelpers.projectRoot().path;
        final filesToScan = <File>[
          File(
            '$rootPath${Platform.pathSeparator}lib${Platform.pathSeparator}main.dart',
          ),
          ...LocalizationTestHelpers.listDartFilesUnder('lib/features'),
          ...LocalizationTestHelpers.listDartFilesUnder('lib/widgets'),
          ...LocalizationTestHelpers.listDartFilesUnder('lib/core'),
        ];

        final ptBrLiteral = RegExp(r'''['"]pt_BR['"]''');
        for (final file in filesToScan) {
          final normPath = file.path.replaceAll('\\', '/');
          if (normPath.contains('/lib/core/localization/') ||
              normPath.contains('/lib/core/l10n/') ||
              normPath.endsWith('/lib/core/locale_service.dart')) {
            continue;
          }
          final source = file.readAsStringSync();
          expect(
            ptBrLiteral.hasMatch(source),
            isFalse,
            reason: 'Hardcoded pt_BR literal in $normPath',
          );
          expect(
            LocalizationTestHelpers.findPortugueseUiMarkers(source),
            isEmpty,
            reason: 'Portuguese UI residue markers in $normPath',
          );
        }

        final allowedLtr = RegExp(
          r'(\?\?\s*TextDirection\.ltr|:\s*TextDirection\.ltr)',
        );
        for (final target in const [
          'lib/main.dart',
          'lib/features/flashcards/flashcards_screen.dart',
        ]) {
          final lines = LocalizationTestHelpers.readProjectFile(target).split('\n');
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i];
            if (line.contains('TextDirection.ltr')) {
              expect(
                allowedLtr.hasMatch(line),
                isTrue,
                reason: 'Unconditional TextDirection.ltr in $target:${i + 1}',
              );
            }
          }
        }

        // Part 3: Runtime 15-locale sweep across DateFormat, Catalogs, AI & Notifications.
        final prevProvider = GeminiService.provider;
        final prevKey = GeminiService.apiKey;
        addTearDown(() {
          GeminiService.provider = prevProvider;
          GeminiService.apiKey = prevKey;
        });
        GeminiService.provider = 'google';
        GeminiService.apiKey = null;

        final sampleModel = ExamModelsCatalog.models.first;
        for (final lang in NoesisLocaleService.supportedLanguages) {
          await NoesisLocaleService.setLanguage(lang.code);

          final formattedDate = DateFormat.yMMMMd(
            lang.intlLocale,
          ).format(DateTime(2026, 11, 27));
          expect(formattedDate.trim(), isNotEmpty);

          final directive = sampleModel.formatBatchSectionDirective(
            totalTarget: 5,
            startNumber: 1,
            batchCount: 2,
          );
          expect(directive.trim(), isNotEmpty);

          final chat = await GeminiService.executeAgentChat(
            userMessage: 'Study plan',
            history: const [],
          );
          final cards = await GeminiService.generateFlashcards(
            subject: 'CS',
            topic: 'Graphs',
            count: 1,
          );
          final declarations = NoesisAgentTools.googleRestFunctionDeclarations;
          final notifs = NotificationsService.buildNotificationsFromData(
            now: DateTime(2026, 11, 27, 9),
            events: const [],
            sessions: const [],
            weeklyGoalMinutes: 300,
            decks: const [],
            notebooks: const [],
            exams: const [],
            roadmaps: const [],
            hasConfiguredAiKey: false,
            hasWelcomeBonus: true,
          );

          if (lang.code != 'br' && lang.code != 'pt') {
            final combined = <String>[
              directive,
              chat,
              jsonEncode(cards),
              jsonEncode(declarations),
              for (final n in notifs) '${n.title} ${n.message}',
            ].join('\n');

            final sanitized =
                lang.code == 'es' ? _stripSpanishCognates(combined) : combined;
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(sanitized),
              isFalse,
              reason: 'Runtime 15-locale sweep leaked PT in ${lang.code}',
            );
          }
        }
      },
    );
  });
}
