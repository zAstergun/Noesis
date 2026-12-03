import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/shop_service.dart';
import 'package:noesis/core/supabase_service.dart';
import 'package:noesis/features/ai_agent/ai_assistant_screen.dart';
import 'package:noesis/features/calendar/calendar_screen.dart';
import 'package:noesis/features/flashcards/flashcards_screen.dart';
import 'package:noesis/features/notebooks/notebooks_screen.dart';
import 'package:noesis/features/performance/performance_screen.dart';
import 'package:noesis/features/profile/models/profile_achievements.dart';
import 'package:noesis/features/profile/models/profile_cosmetics.dart';
import 'package:noesis/features/profile/models/user_profile_model.dart';
import 'package:noesis/features/profile/profile_screen.dart';
import 'package:noesis/features/quizzes/quiz_screen.dart';
import 'package:noesis/features/ranking/data/ranking_service.dart';
import 'package:noesis/features/ranking/models/ranking_league_model.dart';
import 'package:noesis/features/ranking/ranking_screen.dart';
import 'package:noesis/features/roadmaps/roadmaps_screen.dart';
import 'package:noesis/features/shop/shop_screen.dart';
import 'package:noesis/features/study_groups/study_groups_screen.dart';
import 'package:noesis/features/study_log/study_log_screen.dart';
import 'package:noesis/features/tracker/tracker_screen.dart';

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

  group('F11 — Community, Ranking, Profile & Shop (Boundary)', () {
    testWidgets(
      'F11-T1: ProfileScreen narrow viewport (360x780) and empty search query (@nonexistent_handle_xyz) localize in German (de) without RenderFlex overflow',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'de');
        const size = Size(360, 780);

        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(tester, const ProfileScreen(), screenSize: size);
          await TestAppHarness.drainAsync(tester);

          final rootFinder = find.byKey(const Key('profile_screen_root'));
          expect(rootFinder, findsOneWidget);
          final profileText = _extractAllTextUnder(tester, rootFinder);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(profileText),
            isFalse,
          );

          final searchField = find.byKey(const Key('profile_search_field'));
          await tester.ensureVisible(searchField);
          await tester.enterText(searchField, 'nonexistent_handle_xyz');
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));

          final popover = find.byKey(const Key('profile_search_popover_menu'));
          expect(popover, findsOneWidget);
          final popoverText = _extractAllTextUnder(tester, popover);
          expect(popoverText, contains('nonexistent_handle_xyz'));
          expect(popoverText, isNot(contains('Nenhum perfil encontrado')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(popoverText),
            isFalse,
          );
        });

        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'F11-T2: ProfileAchievementsCatalog locked-zero vs maxed-VIP boundary states and all 29 ProfileCosmeticsCatalog items localize across fr/jp/ar',
      () async {
        const zeroProfile = PublicUserProfile(
          userId: 'u-zero',
          username: 'zero',
          displayName: 'Zero',
          weeklyMinutes: 0,
          streakDays: 0,
          eloIndex: 0,
        );
        const maxProfile = PublicUserProfile(
          userId: 'u-max',
          username: 'max',
          displayName: 'Max',
          weeklyMinutes: 9999,
          streakDays: 365,
          eloIndex: 7,
          isVip: true,
        );

        for (final code in const ['fr', 'jp', 'ar']) {
          await NoesisLocaleService.setLanguage(code);

          final locked = ProfileAchievementsCatalog.evaluateForAccount(
            me: zeroProfile,
            totalQuizQuestionsAnswered: 0,
            totalBestEloIndex: 0,
            top3Finishes: 0,
            joinedGroupsCount: 0,
            mutualConnectionsCount: 0,
            equippedBannerId: ProfileCosmeticsCatalog.defaultBannerId,
            equippedFrameId: ProfileCosmeticsCatalog.defaultFrameId,
            equippedTitleId: ProfileCosmeticsCatalog.defaultTitleId,
            report: null,
            primaryCol: const Color(0xFF7C6CF0),
          );
          final maxed = ProfileAchievementsCatalog.evaluateForAccount(
            me: maxProfile,
            totalQuizQuestionsAnswered: 5000,
            totalBestEloIndex: 7,
            top3Finishes: 10,
            joinedGroupsCount: 3,
            mutualConnectionsCount: 5,
            equippedBannerId: ProfileCosmeticsCatalog.all.last.id,
            equippedFrameId: ProfileCosmeticsCatalog.defaultFrameId,
            equippedTitleId: ProfileCosmeticsCatalog.defaultTitleId,
            report: null,
            primaryCol: const Color(0xFF7C6CF0),
          );

          expect(locked, hasLength(12));
          expect(maxed, hasLength(12));
          for (final a in [...locked, ...maxed]) {
            expect(a.title.trim(), isNotEmpty);
            expect(a.description.trim(), isNotEmpty);
            expect(a.statusLabel.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(
                '${a.title} ${a.description} ${a.statusLabel}',
              ),
              isFalse,
              reason: 'Achievement ${a.id} leaked PT in $code',
            );
          }

          final cosmetics = ProfileCosmeticsCatalog.all;
          expect(cosmetics, hasLength(29));
          for (final c in cosmetics) {
            expect(c.name.trim(), isNotEmpty);
            expect(c.subtitle.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(
                '${c.name} ${c.subtitle}',
              ),
              isFalse,
              reason: 'Cosmetic ${c.id} leaked PT in $code',
            );
          }
        }
      },
    );

    testWidgets(
      'F11-T3: RankingScreen empty-peers state (allowSyntheticPeers = false) and Elo catalog extremes localize at 360x780 in Russian (ru)',
      (tester) async {
        RankingService.allowSyntheticPeersForTesting = false;
        await RankingService.instance.resetForTesting();
        await LocalizationTestHelpers.resetState(initialCode: 'ru');
        const size = Size(360, 780);

        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(tester, const RankingScreen(), screenSize: size);
          await TestAppHarness.drainAsync(tester);

          final lastTier = RankingEloCatalog.tiers.last;
          final lastTierFinder = find.byKey(Key('ranking_elo_tier_${lastTier.id}'));
          expect(lastTierFinder, findsOneWidget);
          await tester.ensureVisible(lastTierFinder);
          await tester.pump();
          await tester.tap(lastTierFinder);
          await tester.pump();

          final rankingText = _extractAllTextUnder(
            tester,
            find.byKey(const Key('ranking_screen_root')),
          );
          expect(rankingText.trim(), isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(rankingText),
            isFalse,
          );
        });

        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F11-T4: StudyGroupsScreen empty state, Create Group modal, and Join Group modal render at 360x780 in French (fr) without overflow or PT leakage',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'fr');
        const size = Size(360, 780);

        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            const StudyGroupsScreen(),
            screenSize: size,
          );
          await TestAppHarness.drainAsync(tester);

          expect(find.byKey(const Key('groups_empty_state')), findsOneWidget);
          final rootText = _extractAllTextUnder(
            tester,
            find.byType(StudyGroupsScreen),
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(rootText),
            isFalse,
          );

          // Open Create Group modal
          await tester.tap(find.byKey(const Key('groups_create_button')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          final createDialog = find.byType(Dialog);
          expect(createDialog, findsOneWidget);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              _extractAllTextUnder(tester, createDialog),
            ),
            isFalse,
          );
          Navigator.of(tester.element(createDialog)).pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          // Open Join Group modal
          await tester.tap(find.byKey(const Key('groups_join_button')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          final joinDialog = find.byType(Dialog);
          expect(joinDialog, findsOneWidget);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              _extractAllTextUnder(tester, joinDialog),
            ),
            isFalse,
          );
          Navigator.of(tester.element(joinDialog)).pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);
        });

        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F11-T5: ShopScreen zero-balance purchase attempt, identity tabs (banners/frames/titles), and 360x780 layout localize in German (de) without overflow',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'de');
        await ShopService.instance.resetForTesting(initialBalance: 0);
        const size = Size(360, 780);

        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(tester, const ShopScreen(), screenSize: size);
          await TestAppHarness.drainAsync(tester);

          final idSection = find.byKey(const Key('shop_section_identity'));
          await tester.ensureVisible(idSection);
          await tester.tap(idSection);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          for (final tabKey in const [
            Key('shop_identity_tab_frame'),
            Key('shop_identity_tab_title'),
          ]) {
            final tab = find.byKey(tabKey);
            await tester.ensureVisible(tab);
            await tester.tap(tab);
            await tester.pump();
          }

          final shopText = _extractAllTextUnder(tester, find.byType(ShopScreen));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(shopText),
            isFalse,
          );

          final themesTab = find.byKey(const Key('shop_section_themes'));
          await tester.ensureVisible(themesTab);
          await tester.tap(themesTab);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          final buyFinder = find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('shop_buy_'),
          );
          expect(buyFinder, findsWidgets);
          await tester.ensureVisible(buyFinder.first);
          await tester.pump();
          await tester.tap(buyFinder.first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(find.byType(SnackBar), findsOneWidget);
          final snackText = _extractAllTextUnder(
            tester,
            find.byType(SnackBar),
          );
          expect(snackText.trim(), isNotEmpty);
          expect(snackText, isNot(contains('Saldo insuficiente')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(snackText),
            isFalse,
          );
          await tester.pump(const Duration(seconds: 4));
          await TestAppHarness.drainAsync(tester);
        });

        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('F12 — Study Modules UI & Dynamic Dates (Boundary)', () {
    testWidgets(
      'F12-T1: CalendarScreen renders TableCalendar in leap-year Feb 29, year-end Dec 31, and Arabic RTL / Japanese / Korean without LocaleDataException or overflow',
      (tester) async {
        for (final lang in NoesisLocaleService.supportedLanguages) {
          expect(
            DateFormat.MMMMEEEEd(lang.intlLocale)
                .format(DateTime(2024, 2, 29))
                .trim(),
            isNotEmpty,
          );
          expect(
            DateFormat.MMMMEEEEd(lang.intlLocale)
                .format(DateTime(2026, 12, 31))
                .trim(),
            isNotEmpty,
          );
        }

        const size = Size(360, 780);
        for (final code in const ['ar', 'jp', 'kr']) {
          await LocalizationTestHelpers.resetState(initialCode: code);
          final intlLoc = NoesisLocaleService.optionForCode(code).intlLocale;

          final overflows = await _runUnmasked(tester, size, () async {
            await _pumpWrapped(
              tester,
              const CalendarScreen(),
              screenSize: size,
            );
            await TestAppHarness.drainAsync(tester);

            final calText = _extractAllTextUnder(
              tester,
              find.byType(CalendarScreen),
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(calText),
              isFalse,
              reason: 'CalendarScreen leaked PT in $code',
            );
            final expectedMonth = DateFormat.MMMM(intlLoc).format(DateTime.now());
            expect(calText, contains(expectedMonth));
          });

          expect(
            overflows,
            isEmpty,
            reason: 'CalendarScreen 360x780 overflowed in "$code": $overflows',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'F12-T2: TrackerScreen and PerformanceScreen empty-account states and period filter tabs render at 360x780 in German (de) without RenderFlex overflow or PT leakage',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'de');
        const size = Size(360, 780);

        final trackerOverflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(tester, const TrackerScreen(), screenSize: size);
          await TestAppHarness.drainAsync(tester);

          expect(
            find.byKey(const Key('dashboard_kpi_weekly_goal')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('dashboard_kpi_daily_goal')),
            findsOneWidget,
          );
          final trackerText = _extractAllTextUnder(
            tester,
            find.byType(TrackerScreen),
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(trackerText),
            isFalse,
          );
        });
        expect(trackerOverflows, isEmpty);

        final perfOverflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            const PerformanceScreen(),
            screenSize: size,
          );
          await TestAppHarness.drainAsync(tester);

          for (final key in const [
            Key('perf_period_7d'),
            Key('perf_period_all'),
          ]) {
            final chip = find.byKey(key);
            await tester.ensureVisible(chip);
            await tester.tap(chip);
            await tester.pump();
          }

          final perfText = _extractAllTextUnder(
            tester,
            find.byKey(const Key('performance_screen_root')),
          );
          expect(perfText, isNot(contains('7 dias')));
          expect(perfText, isNot(contains('Todo o histórico')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(perfText),
            isFalse,
          );
        });
        expect(perfOverflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F12-T3: StudyLogScreen empty state and quick-duration pills render at 360x780 in Arabic (ar) RTL and French (fr) without overflow or PT leakage',
      (tester) async {
        const size = Size(360, 780);
        for (final code in const ['ar', 'fr']) {
          await LocalizationTestHelpers.resetState(initialCode: code);

          final overflows = await _runUnmasked(tester, size, () async {
            await _pumpWrapped(
              tester,
              const StudyLogScreen(),
              screenSize: size,
            );
            await TestAppHarness.drainAsync(tester);

            expect(
              find.byKey(const Key('study_log_daily_goal_kpi')),
              findsOneWidget,
            );
            expect(find.byKey(const ValueKey('quick_dur_30')), findsOneWidget);

            final studyText = _extractAllTextUnder(
              tester,
              find.byType(StudyLogScreen),
            );
            expect(studyText, isNot(contains('ESTUDADO HOJE')));
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(studyText),
              isFalse,
              reason: 'StudyLogScreen leaked PT in "$code"',
            );
          });

          expect(
            overflows,
            isEmpty,
            reason: 'StudyLogScreen 360x780 overflowed in "$code": $overflows',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'F12-T4: NotebooksScreen and RoadmapsScreen empty states and filter toggles render at 360x780 in Russian (ru) without overflow or PT leakage',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ru');
        const size = Size(360, 780);

        final nbOverflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            const NotebooksScreen(),
            screenSize: size,
          );
          await TestAppHarness.drainAsync(tester);

          for (final key in const [
            Key('notebooks_filter_to_review'),
            Key('notebooks_filter_up_to_date'),
          ]) {
            final f = find.byKey(key);
            await tester.ensureVisible(f);
            await tester.tap(f);
            await tester.pump();
          }

          final nbText = _extractAllTextUnder(
            tester,
            find.byType(NotebooksScreen),
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(nbText),
            isFalse,
          );
        });
        expect(nbOverflows, isEmpty);

        final rmOverflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(tester, const RoadmapsScreen(), screenSize: size);
          await TestAppHarness.drainAsync(tester);

          final rmText = _extractAllTextUnder(
            tester,
            find.byType(RoadmapsScreen),
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(rmText),
            isFalse,
          );
        });
        expect(rmOverflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F12-T5: FlashcardsScreen empty state and QuizScreen mode toggle (official vs free) render at 360x780 in Japanese (ja) and Korean (ko) without overflow or PT leakage',
      (tester) async {
        const size = Size(360, 780);

        await LocalizationTestHelpers.resetState(initialCode: 'jp');
        final fcOverflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            const FlashcardsScreen(),
            screenSize: size,
          );
          await TestAppHarness.drainAsync(tester);

          for (final key in const [
            Key('filter_status_to_review'),
            Key('filter_status_completed'),
          ]) {
            final f = find.byKey(key);
            await tester.ensureVisible(f);
            await tester.tap(f);
            await tester.pump();
          }

          final fcText = _extractAllTextUnder(
            tester,
            find.byType(FlashcardsScreen),
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(fcText),
            isFalse,
          );
        });
        expect(fcOverflows, isEmpty);

        await LocalizationTestHelpers.resetState(initialCode: 'kr');
        final qzOverflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(tester, const QuizScreen(), screenSize: size);
          await TestAppHarness.drainAsync(tester);

          final freeCard = find.byKey(const Key('quiz_free_mode_card'));
          await tester.ensureVisible(freeCard);
          await tester.tap(freeCard);
          await tester.pump();

          expect(
            find.byKey(const Key('quiz_free_mode_active_banner')),
            findsOneWidget,
          );

          final qzText = _extractAllTextUnder(tester, find.byType(QuizScreen));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(qzText),
            isFalse,
          );
        });
        expect(qzOverflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F12-T6: AiAssistantScreen empty chat, attach popover, and history dialog render at 360x780 in Arabic (ar) RTL without overflow or PT leakage',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        SupabaseService.isVipOverrideForTesting = true;
        addTearDown(() => SupabaseService.isVipOverrideForTesting = null);
        const size = Size(360, 780);

        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            const AiAssistantScreen(),
            screenSize: size,
          );
          await TestAppHarness.drainAsync(tester);

          final attachBtn = find.byKey(const Key('ai_attach_button'));
          await tester.ensureVisible(attachBtn);
          await tester.tap(attachBtn);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          final attachPopover = find.byKey(const Key('ai_attach_popover_menu'));
          expect(attachPopover, findsOneWidget);
          expect(
            find.byKey(const Key('attach_file_option')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('attach_noesis_item_option')),
            findsOneWidget,
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              _extractAllTextUnder(tester, attachPopover),
            ),
            isFalse,
          );

          // Dismiss attach popover cleanly
          Navigator.of(tester.element(attachPopover)).pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          final historyBtn = find.byKey(const Key('ai_history_button'));
          await tester.ensureVisible(historyBtn);
          await tester.tap(historyBtn);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          final historyDialog = find.byKey(const Key('ai_history_dialog'));
          expect(historyDialog, findsOneWidget);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              _extractAllTextUnder(tester, historyDialog),
            ),
            isFalse,
          );

          Navigator.of(tester.element(historyDialog)).pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);
        });

        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
