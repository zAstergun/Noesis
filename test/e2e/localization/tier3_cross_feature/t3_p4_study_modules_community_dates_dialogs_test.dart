import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/shop_service.dart';
import 'package:noesis/core/theme.dart';
import 'package:noesis/features/ai_agent/ai_assistant_screen.dart';
import 'package:noesis/features/calendar/calendar_screen.dart';
import 'package:noesis/features/flashcards/flashcards_screen.dart';
import 'package:noesis/features/notebooks/notebooks_screen.dart';
import 'package:noesis/features/performance/performance_screen.dart';
import 'package:noesis/features/profile/profile_screen.dart';
import 'package:noesis/features/quizzes/quiz_screen.dart';
import 'package:noesis/features/ranking/data/ranking_service.dart';
import 'package:noesis/features/ranking/ranking_screen.dart';
import 'package:noesis/features/roadmaps/roadmaps_screen.dart';
import 'package:noesis/features/settings/settings_screen.dart';
import 'package:noesis/features/shop/shop_screen.dart';
import 'package:noesis/features/study_groups/data/study_groups_service.dart';
import 'package:noesis/features/study_groups/study_groups_screen.dart';
import 'package:noesis/features/study_log/study_log_screen.dart';
import 'package:noesis/features/tracker/tracker_screen.dart';
import 'package:noesis/main.dart';
import 'package:noesis/widgets/profile_settings_dialog.dart';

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

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('Tier 3 Pairwise P4 — Study Modules × Community × Dynamic Dates × Dialogs', () {
    testWidgets(
      'T3-P4-T1: Dynamic DateFormat, TableCalendar, and showDatePicker synchronize across Japanese (jp), Arabic RTL (ar), and French (fr)',
      (tester) async {
        // Use default locale param in pumpScreen so TestAppHarness.wrapWidget
        // tracks NoesisLocaleService dynamically when switching languages mid-test.
        await LocalizationTestHelpers.resetState(initialCode: 'jp');
        await LocalizationTestHelpers.pumpScreen(tester, const CalendarScreen());
        await TestAppHarness.drainAsync(tester);

        expect(
          Directionality.of(tester.element(find.byType(CalendarScreen))),
          equals(TextDirection.ltr),
        );
        final jpMonthTitle = DateFormat.yMMMM('ja_JP').format(DateTime.now());
        final jpCalText = _extractAllTextUnder(
          tester,
          find.byType(CalendarScreen),
        );
        expect(jpCalText, contains(jpMonthTitle));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(jpCalText),
          isFalse,
        );

        // Switch mid-test to Arabic RTL.
        await NoesisLocaleService.setLanguage('ar');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        expect(
          Directionality.of(tester.element(find.byType(CalendarScreen))),
          equals(TextDirection.rtl),
        );
        final arMonthTitle = DateFormat.yMMMM('ar_SA').format(DateTime.now());
        final arCalText = _extractAllTextUnder(
          tester,
          find.byType(CalendarScreen),
        );
        expect(arCalText, contains(arMonthTitle));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(arCalText),
          isFalse,
        );

        // Switch to French and open StudyLogScreen showDatePicker.
        await NoesisLocaleService.setLanguage('fr');
        await LocalizationTestHelpers.pumpScreen(tester, const StudyLogScreen());
        await TestAppHarness.drainAsync(tester);

        final otherDateBtn = find.text(NoesisL10n.tr('Outra data...'));
        expect(otherDateBtn, findsOneWidget);
        await tester.ensureVisible(otherDateBtn);
        await tester.tap(otherDateBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        final pickerFinder = find.byType(DatePickerDialog);
        expect(pickerFinder, findsOneWidget);
        final pickerText = _extractAllTextUnder(tester, pickerFinder);
        expect(pickerText, isNot(contains('Cancelar')));
        expect(pickerText, isNot(contains('Selecionar')));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(pickerText),
          isFalse,
        );

        Navigator.of(tester.element(pickerFinder)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);
      },
    );

    testWidgets(
      'T3-P4-T2: WeeklyGoalDialog & ProfileSettingsDialog open/switch tabs/dismiss in Arabic RTL (ar) and TrackerScreen updates dynamically in German (de)',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        await LocalizationTestHelpers.pumpScreen(tester, const SettingsScreen());
        await TestAppHarness.drainAsync(tester);

        final editWeeklyBtn = find.byKey(
          const Key('settings_edit_weekly_goal_button'),
        );
        await tester.ensureVisible(editWeeklyBtn);
        await tester.pump();
        await tester.tap(editWeeklyBtn);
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

        await tester.tap(dailyTab);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          find.byKey(const Key('daily_goal_hours_field')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('daily_goal_minutes_field')),
          findsOneWidget,
        );

        Navigator.of(tester.element(weeklyTab)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        // Open ProfileSettingsDialog via Builder button in Arabic RTL.
        await LocalizationTestHelpers.pumpScreen(
          tester,
          Builder(
            builder: (context) => ElevatedButton(
              key: const Key('open_profile_btn'),
              onPressed: () => showProfileSettingsDialog(context),
              child: const Text('Open'),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_profile_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        final secTab = find.byKey(const Key('profile_tab_security'));
        expect(secTab, findsOneWidget);
        expect(
          Directionality.of(tester.element(secTab)),
          equals(TextDirection.rtl),
        );
        await tester.tap(secTab);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('profile_email_field')), findsOneWidget);
        expect(
          find.byKey(const Key('profile_update_password_button')),
          findsOneWidget,
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(Dialog)),
          ),
          isFalse,
        );

        Navigator.of(tester.element(secTab)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        // Switch to German and verify TrackerScreen KPIs update dynamically.
        await NoesisLocaleService.setLanguage('de');
        await LocalizationTestHelpers.pumpScreen(tester, const TrackerScreen());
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
        expect(trackerText, isNot(contains('Meta Semanal')));
        expect(trackerText, isNot(contains('Meta Diária')));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(trackerText),
          isFalse,
        );
      },
    );

    testWidgets(
      'T3-P4-T3: StudyGroupsScreen embedded study tabs (ar RTL) AND RootScreen Offstage tabs [0, 8, 4, 13] rebuild across de -> aurora dark + ar RTL',
      (tester) async {
        // Part A: StudyGroupsScreen workspace tabs in Arabic RTL.
        await LocalizationTestHelpers.resetState(initialCode: 'ar');
        final res = await StudyGroupsService.instance.createGroup(
          name: 'RTL Study Group',
          subject: 'Algorithms',
        );
        expect(res.ok, isTrue);

        await LocalizationTestHelpers.pumpScreen(
          tester,
          const StudyGroupsScreen(),
          locale: const Locale('ar', 'SA'),
        );
        await TestAppHarness.drainAsync(tester);

        final groupCard = find.byKey(Key('group_card_${res.group!.id}'));
        await tester.ensureVisible(groupCard);
        await tester.tap(groupCard);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        final workspace = find.byKey(const Key('group_workspace_view'));
        expect(workspace, findsOneWidget);
        expect(
          Directionality.of(tester.element(workspace)),
          equals(TextDirection.rtl),
        );

        for (final pair in const <(String, String)>[
          ('group_tab_exams', 'group_attach_exam_button'),
          ('group_tab_decks', 'group_attach_deck_button'),
          ('group_tab_notebooks', 'group_attach_notebook_button'),
          ('group_tab_roadmaps', 'group_attach_roadmap_button'),
          ('group_tab_settings', 'group_settings_panel'),
        ]) {
          final tab = find.byKey(Key(pair.$1));
          await tester.ensureVisible(tab);
          await tester.tap(tab);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          await TestAppHarness.drainAsync(tester);

          expect(find.byKey(Key(pair.$2)), findsOneWidget);
          final tabText = _extractAllTextUnder(tester, workspace);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(tabText),
            isFalse,
            reason: 'StudyGroups tab ${pair.$1} leaked Portuguese in Arabic',
          );
        }

        // Part B: RootScreen Offstage multi-tab preservation across de -> aurora dark + ar RTL.
        await LocalizationTestHelpers.resetState(initialCode: 'de');
        ShopService.instance.unlockedThemesNotifier.value = {
          ...ShopService.instance.unlockedThemesNotifier.value,
          'aurora',
        };
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        Future<void> verifyTab<T>(int tabIdx) async {
          RootScreen.switchTab(tabIdx);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          await TestAppHarness.drainAsync(tester);
          final finder = find.byType(T);
          expect(finder, findsOneWidget);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              _extractAllTextUnder(tester, finder),
            ),
            isFalse,
          );
        }

        await verifyTab<TrackerScreen>(0);
        await verifyTab<RoadmapsScreen>(8);
        await verifyTab<AiAssistantScreen>(4);
        await verifyTab<PerformanceScreen>(13);

        // Switch theme to aurora dark & language to Arabic RTL; verify all 4 tabs remain mounted (including offstage).
        AsterTheme.selectThemeOption('aurora');
        await NoesisLocaleService.setLanguage('ar');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        for (final type in const [
          TrackerScreen,
          RoadmapsScreen,
          AiAssistantScreen,
          PerformanceScreen,
        ]) {
          expect(find.byType(type, skipOffstage: false), findsOneWidget);
        }

        for (final tabIdx in const [0, 8, 4, 13]) {
          RootScreen.switchTab(tabIdx);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 150));
          await TestAppHarness.drainAsync(tester);
          expect(
            Directionality.of(tester.element(find.byType(RootScreen))),
            equals(TextDirection.rtl),
          );
        }
      },
    );

    testWidgets(
      'T3-P4-T4: ShopScreen + ShopService transactions + InsightGainToastOverlay + NotificationsPopover + RankingScreen localize in Italian (it) and Spanish (es)',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'it');
        await ShopService.instance.resetForTesting(
          initialBalance: 500,
          grantWelcomeBonus: true,
        );
        RankingService.allowSyntheticPeersForTesting = true;
        await RankingService.instance.resetForTesting();

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        RootScreen.switchTab(9);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        expect(find.byKey(const Key('shop_balance_badge')), findsOneWidget);

        // Claim an achievement reward so InsightGainToastOverlay fires and the
        // non-welcome ledger card (`shop_transactions_ledger_card`) is populated.
        ShopService.instance.claimAchievementReward(
          achievementId: 'p4_t4',
          title: 'Test',
          amount: 25,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final toastFinder = find.byKey(
          const Key('insight_gain_toast_container'),
        );
        expect(toastFinder, findsOneWidget);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, toastFinder),
          ),
          isFalse,
        );
        await tester.pump(const Duration(seconds: 4));
        await TestAppHarness.drainAsync(tester);

        final ledgerFinder = find.byKey(
          const Key('shop_transactions_ledger_card'),
        );
        await tester.ensureVisible(ledgerFinder);
        await tester.pump();
        expect(ledgerFinder, findsOneWidget);

        final itShopText = _extractAllTextUnder(
          tester,
          find.byType(ShopScreen),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(itShopText),
          isFalse,
        );

        // Open Notifications popover in Italian.
        await tester.tap(find.byKey(const Key('notifications_bell_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final popoverFinder = find.byWidgetPredicate(
          (w) =>
              w is ConstrainedBox &&
              w.constraints.maxWidth == 390 &&
              w.constraints.maxHeight == 520,
        );
        expect(popoverFinder, findsOneWidget);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, popoverFinder),
          ),
          isFalse,
        );
        Navigator.of(tester.element(popoverFinder)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        // Switch to Spanish (es) and verify ShopScreen + RankingScreen.
        await NoesisLocaleService.setLanguage('es');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        final esShopText = _extractAllTextUnder(
          tester,
          find.byType(ShopScreen),
        );
        expect(find.text('Saldo na loja'), findsNothing);
        expect(find.text('Protetor de Ofensiva'), findsNothing);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _stripSpanishCognates(esShopText),
          ),
          isFalse,
        );

        RootScreen.switchTab(11);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        expect(find.byKey(const Key('ranking_screen_root')), findsOneWidget);
        expect(find.text('Ligas semanais'), findsNothing);
        final esRankText = _extractAllTextUnder(
          tester,
          find.byType(RankingScreen),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _stripSpanishCognates(esRankText),
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'T3-P4-T5: ProfileScreen + RankingScreen + NotebooksScreen + RoadmapsScreen + FlashcardsScreen + QuizScreen parity in Vietnamese (vn) and Indonesian (id)',
      (tester) async {
        for (final locale in const [Locale('vi', 'VN'), Locale('id', 'ID')]) {
          await LocalizationTestHelpers.resetState();
          RankingService.allowSyntheticPeersForTesting = true;
          await RankingService.instance.resetForTesting();

          final screens = <(Widget, Key?)>[
            (const ProfileScreen(), const Key('profile_screen_root')),
            (const RankingScreen(), const Key('ranking_screen_root')),
            (const NotebooksScreen(), const Key('notebooks_filter_all')),
            (const RoadmapsScreen(), null),
            (const FlashcardsScreen(), const Key('filter_status_all')),
            (const QuizScreen(), const Key('quiz_official_model_mode_card')),
          ];

          for (final entry in screens) {
            await LocalizationTestHelpers.pumpScreen(
              tester,
              entry.$1,
              locale: locale,
            );
            await TestAppHarness.drainAsync(tester);

            if (entry.$2 != null) {
              expect(find.byKey(entry.$2!), findsOneWidget);
            }
            final screenText = _extractAllTextUnder(
              tester,
              find.byWidget(entry.$1),
            );
            expect(screenText.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(screenText),
              isFalse,
              reason: '${entry.$1.runtimeType} leaked Portuguese in $locale',
            );
          }
        }
      },
    );
  });
}
