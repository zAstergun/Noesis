import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/noesis_crm_service.dart';
import 'package:noesis/core/notifications_service.dart';
import 'package:noesis/core/oauth_loopback_io.dart' as oauth_loopback;
import 'package:noesis/core/shop_service.dart';
import 'package:noesis/core/supabase_service.dart';
import 'package:noesis/core/theme.dart';
import 'package:noesis/features/auth/auth_screen.dart';
import 'package:noesis/features/flashcards/models/flashcard_model.dart';
import 'package:noesis/features/landing/landing_screen.dart';
import 'package:noesis/main.dart';
import 'package:noesis/widgets/insight_gain_toast_overlay.dart';
import 'package:noesis/widgets/profile_settings_dialog.dart';
import 'package:noesis/widgets/weekly_goal_dialog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  group('F09 — App Shell, Landing Sections & Shared Dialogs (Boundary)', () {
    testWidgets(
      'F09-T1: RootScreen narrow mobile shell (360x780) opens mobile_menu_hub_sheet without RenderFlex overflow or Portuguese leakage in German (de) and Russian (ru)',
      (tester) async {
        const size = Size(360, 780);
        for (final code in const ['de', 'ru']) {
          await LocalizationTestHelpers.resetState(initialCode: code);

          final overflows = await _runUnmasked(tester, size, () async {
            await _pumpWrapped(tester, const RootScreen(), screenSize: size);
            await TestAppHarness.drainAsync(tester);

            final menuBtn = find.byKey(const Key('mobile_menu_button'));
            expect(menuBtn, findsOneWidget);
            await tester.tap(menuBtn);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);

            final hubSheet = find.byKey(const Key('mobile_menu_hub_sheet'));
            expect(hubSheet, findsOneWidget);
            expect(
              find.byKey(const Key('mobile_menu_daily_goal_card')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('mobile_menu_weekly_goal_card')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('mobile_menu_item_6')),
              findsOneWidget,
            );

            final sheetText = _extractAllTextUnder(tester, hubSheet);
            expect(sheetText.trim(), isNotEmpty);
            expect(sheetText, isNot(contains('META DIÁRIA')));
            expect(sheetText, isNot(contains('Configurações')));
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(sheetText),
              isFalse,
              reason: 'Mobile menu hub leaked Portuguese in "$code": $sheetText',
            );

            Navigator.of(tester.element(hubSheet)).pop();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            await TestAppHarness.drainAsync(tester);
          });

          expect(
            overflows,
            isEmpty,
            reason: 'RootScreen 360x780 overflowed in "$code": $overflows',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'F09-T2: RootScreen CRM remote announcement banner and collapsed desktop sidebar rail localize edge states without Portuguese leakage',
      (tester) async {
        final prevConfig = NoesisCrmService.instance.configNotifier.value;
        addTearDown(() {
          NoesisCrmService.instance.configNotifier.value = prevConfig;
        });

        await LocalizationTestHelpers.resetState(initialCode: 'fr');
        await LocalizationTestHelpers.pumpScreen(
          tester,
          const RootScreen(),
          screenSize: const Size(1280, 800),
        );
        await TestAppHarness.drainAsync(tester);

        await tester.tap(find.byKey(const Key('top_bar_sidebar_toggle')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byKey(const ValueKey('sidebar_collapsed_rail')), findsOneWidget);
        expect(find.byKey(const ValueKey('sidebar_expanded_panel')), findsNothing);

        NoesisCrmService.instance.configNotifier.value =
            const NoesisRemotePlatformConfig(
          announcement: NoesisAnnouncement(
            enabled: true,
            title: 'Nouvelle mise à jour',
            message: 'Nouveaux examens disponibles.',
            type: 'release',
            ctaLabel: 'Voir',
            ctaUrl: 'https://aster.app',
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final bannerFinder = find.byKey(const Key('crm_remote_announcement_banner'));
        expect(bannerFinder, findsOneWidget);
        final bannerText = _extractAllTextUnder(tester, bannerFinder);
        expect(bannerText, contains('Nouvelle mise à jour'));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(bannerText),
          isFalse,
        );

        // Mobile empty notifications sheet at 360x780
        await LocalizationTestHelpers.pumpScreen(
          tester,
          const RootScreen(),
          screenSize: const Size(360, 780),
        );
        await TestAppHarness.drainAsync(tester);

        await tester.tap(find.byKey(const Key('notifications_bell_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        NotificationsService.instance.notificationsNotifier.value = const [];
        await tester.pump();

        expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
        final sheetText = _extractAllTextUnder(
          tester,
          find.ancestor(
            of: find.byIcon(Icons.done_all_rounded),
            matching: find.byType(Column),
          ).first,
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(sheetText),
          isFalse,
        );

        Navigator.of(
          tester.element(find.byIcon(Icons.done_all_rounded)),
          rootNavigator: true,
        ).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);
      },
    );

    testWidgets(
      'F09-T3: WeeklyGoalDialog rejects out-of-range inputs (0m, 169h, invalid minutes 75) and localizes validation errors and disabled-goal SnackBar in English (en) and Japanese (jp)',
      (tester) async {
        for (final code in const ['en', 'jp']) {
          await LocalizationTestHelpers.resetState(initialCode: code);
          await LocalizationTestHelpers.pumpScreen(
            tester,
            Builder(
              builder: (context) => ElevatedButton(
                key: const Key('open_goal_btn'),
                onPressed: () => showWeeklyGoalEditorDialog(context),
                child: const Text('Goal'),
              ),
            ),
            screenSize: const Size(1280, 800),
          );

          await tester.tap(find.byKey(const Key('open_goal_btn')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          // Enable weekly goal switch so hours/minutes fields are visible
          final weeklySwitch = find.byKey(const Key('goal_weekly_enabled_switch'));
          if (!tester.widget<Switch>(weeklySwitch).value) {
            await tester.tap(weeklySwitch);
            await tester.pump();
          }

          // Out-of-range < 30m
          await tester.enterText(
            find.byKey(const Key('weekly_goal_hours_field')),
            '0',
          );
          await tester.enterText(
            find.byKey(const Key('weekly_goal_minutes_field')),
            '10',
          );
          await tester.tap(find.byType(SoftClayPillButton));
          await tester.pump();

          expect(find.byType(Dialog), findsOneWidget);
          var dialogText = _extractAllTextUnder(tester, find.byType(Dialog));
          expect(dialogText, isNot(contains('30 minutos')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(dialogText),
            isFalse,
          );

          // Out-of-range > 168h
          await tester.enterText(
            find.byKey(const Key('weekly_goal_hours_field')),
            '169',
          );
          await tester.enterText(
            find.byKey(const Key('weekly_goal_minutes_field')),
            '0',
          );
          await tester.tap(find.byType(SoftClayPillButton));
          await tester.pump();

          expect(find.byType(Dialog), findsOneWidget);
          dialogText = _extractAllTextUnder(tester, find.byType(Dialog));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(dialogText),
            isFalse,
          );

          // Invalid minutes >= 60
          await tester.enterText(
            find.byKey(const Key('weekly_goal_hours_field')),
            '10',
          );
          await tester.enterText(
            find.byKey(const Key('weekly_goal_minutes_field')),
            '75',
          );
          await tester.tap(find.byType(SoftClayPillButton));
          await tester.pump();

          expect(find.byType(Dialog), findsOneWidget);
          dialogText = _extractAllTextUnder(tester, find.byType(Dialog));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(dialogText),
            isFalse,
          );

          // Toggle weekly goal off and save -> disabled-goal SnackBar
          await tester.tap(weeklySwitch);
          await tester.pump();
          await tester.tap(find.byType(SoftClayPillButton));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(find.byType(Dialog), findsNothing);
          expect(find.byType(SnackBar), findsOneWidget);
          final snackText = _extractAllTextUnder(tester, find.byType(SnackBar));
          expect(snackText, isNot(contains('Modo livre')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(snackText),
            isFalse,
          );

          await tester.pump(const Duration(seconds: 4));
          await TestAppHarness.drainAsync(tester);
        }
      },
    );

    testWidgets(
      'F09-T4: ProfileSettingsDialog Security tab validation errors (short password, mismatched confirm, invalid email) localize in German (de) without overflow at 360x780',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'de');
        const size = Size(360, 780);

        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            Builder(
              builder: (context) => ElevatedButton(
                key: const Key('open_profile_btn'),
                onPressed: () => showProfileSettingsDialog(context),
                child: const Text('Profile'),
              ),
            ),
            screenSize: size,
          );

          await tester.tap(find.byKey(const Key('open_profile_btn')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);

          await tester.tap(find.byKey(const Key('profile_tab_security')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          final dialogScroll = find
              .descendant(
                of: find.byType(Dialog),
                matching: find.byType(Scrollable),
              )
              .first;

          // Invalid email error
          final emailField = find.byKey(const Key('profile_email_field'));
          await tester.dragUntilVisible(
            emailField,
            dialogScroll,
            const Offset(0, -120),
          );
          await tester.pump();
          await tester.enterText(emailField, 'bad-email');
          await tester.pump();
          final emailBtn = find.byKey(const Key('profile_update_email_button'));
          await tester.dragUntilVisible(
            emailBtn,
            dialogScroll,
            const Offset(0, -120),
          );
          await tester.pump();
          await tester.tap(emailBtn);
          await tester.pump();

          var dialogText = _extractAllTextUnder(tester, find.byType(Dialog));
          expect(
            dialogText,
            contains(NoesisL10n.tr('Erro no E-mail', null, 'de')),
          );
          expect(
            dialogText,
            contains(NoesisL10n.tr('E-mail inválido.', null, 'de')),
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(dialogText),
            isFalse,
          );

          // Mismatched confirm password error
          final currentPassField = find.byKey(
            const Key('profile_current_password_field'),
          );
          await tester.dragUntilVisible(
            currentPassField,
            dialogScroll,
            const Offset(0, -120),
          );
          await tester.pump();
          await tester.enterText(currentPassField, 'oldpass123');
          await tester.pump();

          final newPassField = find.byKey(const Key('profile_new_password_field'));
          await tester.dragUntilVisible(
            newPassField,
            dialogScroll,
            const Offset(0, -120),
          );
          await tester.pump();
          await tester.enterText(newPassField, '123');
          await tester.pump();

          final confirmField = find.byKey(
            const Key('profile_confirm_password_field'),
          );
          await tester.dragUntilVisible(
            confirmField,
            dialogScroll,
            const Offset(0, -120),
          );
          await tester.pump();
          await tester.enterText(confirmField, '1234');
          await tester.pump();

          final passBtn = find.byKey(const Key('profile_update_password_button'));
          await tester.dragUntilVisible(
            passBtn,
            dialogScroll,
            const Offset(0, -120),
          );
          await tester.pump();
          await tester.tap(passBtn);
          await tester.pump();

          dialogText = _extractAllTextUnder(tester, find.byType(Dialog));
          expect(
            dialogText,
            contains(NoesisL10n.tr('Erro ao Alterar Senha', null, 'de')),
          );
          expect(
            dialogText,
            contains(
              NoesisL10n.tr(
                'As novas senhas digitadas não coincidem ou estão vazias.',
                null,
                'de',
              ),
            ),
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(dialogText),
            isFalse,
          );

          // Short password (< 8 chars) error when confirm matches
          await tester.dragUntilVisible(
            confirmField,
            dialogScroll,
            const Offset(0, 120),
          );
          await tester.pump();
          await tester.enterText(confirmField, '123');
          await tester.pump();
          await tester.dragUntilVisible(
            passBtn,
            dialogScroll,
            const Offset(0, -120),
          );
          await tester.pump();
          await tester.tap(passBtn);
          await tester.pump();

          dialogText = _extractAllTextUnder(tester, find.byType(Dialog));
          expect(
            dialogText,
            contains(NoesisL10n.tr('Erro ao Alterar Senha', null, 'de')),
          );
          expect(
            dialogText,
            contains(
              NoesisL10n.tr(
                'A nova senha deve ter no mínimo 8 caracteres para sua segurança.',
                null,
                'de',
              ),
            ),
          );
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(dialogText),
            isFalse,
          );

          Navigator.of(tester.element(find.byType(Dialog))).pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await TestAppHarness.drainAsync(tester);
        });

        expect(overflows, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'F09-T5: InsightGainToastOverlay enforces max 2 visible toasts, ignores non-positive amounts, handles singular/unknown source, and fits 360px mobile width',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'fr');
        const size = Size(360, 640);

        final overflows = await _runUnmasked(tester, size, () async {
          await _pumpWrapped(
            tester,
            const InsightGainToastOverlay(
              child: SizedBox(width: 360, height: 640),
            ),
            screenSize: size,
          );

          // Ignored amount <= 0
          ShopService.instance.latestGainNotifier.value = InsightGainEvent(
            id: 'zero',
            amount: 0,
            reason: 'Ignored',
            source: 'study_session',
            isVipBoosted: false,
            createdAt: DateTime(2026, 11, 29, 12),
          );
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.byKey(const Key('insight_gain_toast_zero')), findsNothing);

          // Push 3 positive events -> max 2 visible, oldest evicted
          ShopService.instance.latestGainNotifier.value = InsightGainEvent(
            id: 'e1',
            amount: 1,
            reason: 'First',
            source: 'custom_unknown',
            isVipBoosted: false,
            createdAt: DateTime(2026, 11, 29, 12, 1),
          );
          await tester.pump(const Duration(milliseconds: 50));

          ShopService.instance.latestGainNotifier.value = InsightGainEvent(
            id: 'e2',
            amount: 1,
            reason: 'Second',
            source: 'custom_unknown',
            isVipBoosted: false,
            createdAt: DateTime(2026, 11, 29, 12, 2),
          );
          await tester.pump(const Duration(milliseconds: 50));

          ShopService.instance.latestGainNotifier.value = InsightGainEvent(
            id: 'e3',
            amount: 15,
            reason: 'Third',
            source: 'quiz_question',
            isVipBoosted: false,
            createdAt: DateTime(2026, 11, 29, 12, 3),
          );
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.byKey(const Key('insight_gain_toast_e1')), findsNothing);
          expect(find.byKey(const Key('insight_gain_toast_e2')), findsOneWidget);
          expect(find.byKey(const Key('insight_gain_toast_e3')), findsOneWidget);

          final containerText = _extractAllTextUnder(
            tester,
            find.byKey(const Key('insight_gain_toast_container')),
          );
          expect(containerText, isNot(contains('Estudo')));
          expect(containerText, isNot(contains('Simulado')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(containerText),
            isFalse,
          );

          await tester.pump(const Duration(seconds: 4));
          expect(find.byKey(const Key('insight_gain_toast_e2')), findsNothing);
          expect(find.byKey(const Key('insight_gain_toast_e3')), findsNothing);
          await TestAppHarness.drainAsync(tester);
        });

        expect(overflows, isEmpty);
      },
    );

    testWidgets(
      'F09-T6: LandingScreen full page and all 4 landing sections render at narrow mobile (360x780) in verbose German (de) and Russian (ru) without RenderFlex overflow or PT leakage',
      (tester) async {
        const size = Size(360, 780);
        for (final code in const ['de', 'ru']) {
          await LocalizationTestHelpers.resetState(initialCode: code);

          final overflows = await _runUnmasked(tester, size, () async {
            await _pumpWrapped(
              tester,
              LandingScreen(onOpenLogin: () {}),
              screenSize: size,
            );

            final scrollFinder = find.byKey(const Key('landing_scroll_view'));
            expect(scrollFinder, findsOneWidget);
            for (var i = 0; i < 4; i++) {
              await tester.drag(scrollFinder, const Offset(0, -600));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 100));
            }

            final landingText = _extractAllTextUnder(
              tester,
              find.byType(LandingScreen),
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(landingText),
              isFalse,
              reason: 'LandingScreen leaked PT in "$code"',
            );

            final ctaText = _extractAllTextUnder(
              tester,
              find.byKey(const Key('landing_open_login_button')),
            ).trim();
            expect(ctaText, isNotEmpty);
            expect(ctaText, isNot(equals('Acessar ferramenta')));
          });

          expect(
            overflows,
            isEmpty,
            reason: 'Full LandingScreen 360x780 overflowed in "$code": $overflows',
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('F10 — Auth, System Services & OAuth Loopback HTML (Boundary)', () {
    testWidgets(
      'F10-T1: AuthScreen client-side validation boundaries (empty fields, malformed email, short password, disabled registration, forgot-password empty email) localize in German (de)',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'de');

        // Disabled registration notice
        await LocalizationTestHelpers.pumpScreen(
          tester,
          AuthScreen(onAuthenticated: () {}, allowRegistration: false),
          screenSize: const Size(1280, 800),
        );

        await tester.tap(find.text(NoesisL10n.tr('Criar Conta', null, 'de')));
        await tester.pump();
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
        var authText = _extractAllTextUnder(tester, find.byType(AuthScreen));
        expect(
          authText,
          contains(
            NoesisL10n.tr(
              'Novos cadastros estão temporariamente pausados pela administração.',
              null,
              'de',
            ),
          ),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(authText),
          isFalse,
        );

        // Standard AuthScreen validation errors
        await LocalizationTestHelpers.pumpScreen(
          tester,
          AuthScreen(onAuthenticated: () {}),
          screenSize: const Size(1280, 800),
        );

        final submitFinder = find.text(
          NoesisL10n.tr('Entrar na Aster Account', null, 'de'),
        );
        await tester.ensureVisible(submitFinder);
        // Empty email
        await tester.tap(submitFinder);
        await tester.pump();
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
        authText = _extractAllTextUnder(tester, find.byType(AuthScreen));
        expect(
          authText,
          contains(NoesisL10n.tr('Por favor, informe seu e-mail.', null, 'de')),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(authText),
          isFalse,
        );

        // Malformed email
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'abc');
        await tester.ensureVisible(submitFinder);
        await tester.tap(submitFinder);
        await tester.pump();
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
        authText = _extractAllTextUnder(tester, find.byType(AuthScreen));
        expect(
          authText,
          contains(
            NoesisL10n.tr('Por favor, informe um e-mail válido.', null, 'de'),
          ),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(authText),
          isFalse,
        );

        // Sign Up short password < 6
        await tester.tap(find.text(NoesisL10n.tr('Criar Conta', null, 'de')));
        await tester.pump();
        final signUpFields = find.byType(TextField);
        await tester.enterText(signUpFields.at(0), 'Tester');
        await tester.enterText(signUpFields.at(1), 'valid@example.com');
        await tester.enterText(signUpFields.at(2), '123');
        await tester.tap(
          find.text(NoesisL10n.tr('Criar Conta Aster', null, 'de')),
        );
        await tester.pump();
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
        authText = _extractAllTextUnder(tester, find.byType(AuthScreen));
        expect(
          authText,
          contains(
            NoesisL10n.tr(
              'A senha precisa ter pelo menos 6 caracteres.',
              null,
              'de',
            ),
          ),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(authText),
          isFalse,
        );

        // Forgot password dialog empty email
        await tester.tap(find.text(NoesisL10n.tr('Entrar', null, 'de')));
        await tester.pump();
        await tester.tap(
          find.text(NoesisL10n.tr('Esqueceu a senha?', null, 'de')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        expect(find.byType(Dialog), findsOneWidget);
        final resetEmailField = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        );
        expect(resetEmailField, findsOneWidget);
        await tester.enterText(resetEmailField, '');
        await tester.pump();

        final sendResetBtn = find.descendant(
          of: find.byType(Dialog),
          matching: find.text(
            NoesisL10n.tr('Enviar Link de Recuperação', null, 'de'),
          ),
        );
        expect(sendResetBtn, findsOneWidget);
        await tester.tap(sendResetBtn);
        await tester.pump();

        final expectedResetError = NoesisL10n.tr('Digite seu e-mail.', null, 'de');
        expect(expectedResetError, isNot(equals('Digite seu e-mail.')));
        final dialogText = _extractAllTextUnder(tester, find.byType(Dialog));
        expect(dialogText, contains(expectedResetError));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(dialogText),
          isFalse,
        );
        Navigator.of(tester.element(find.byType(Dialog))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);
      },
    );

    testWidgets(
      'F10-T2: AuthScreen renders localized OAuth callback error from initialCallbackUri fragment and query params across locales',
      (tester) async {
        for (final entry in <String, Uri>{
          'fr': Uri.parse(
            'http://localhost/#error=access_denied&error_description=User%20denied',
          ),
          'jp': Uri.parse('http://localhost/?error=server_error'),
        }.entries) {
          await LocalizationTestHelpers.resetState(initialCode: entry.key);
          await LocalizationTestHelpers.pumpScreen(
            tester,
            AuthScreen(
              onAuthenticated: () {},
              initialCallbackUri: entry.value,
            ),
            screenSize: const Size(1280, 800),
          );

          expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
          final expectedError = SupabaseService.extractOAuthCallbackError(
            entry.value,
          );
          expect(expectedError, isNotNull);
          final authText = _extractAllTextUnder(tester, find.byType(AuthScreen));
          expect(authText.trim(), isNotEmpty);
          expect(authText, contains(expectedError!));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(authText),
            isFalse,
            reason: 'AuthScreen OAuth error leaked PT in ${entry.key}',
          );
        }
      },
    );

    test(
      'F10-T3: SupabaseService.translateAuthError and extractOAuthCallbackError handle all 10 error branches, Exception prefixes, unknown fallback, and clean URIs across en/fr/jp/ar',
      () async {
        const errorInputs = <String>[
          'Exception: AuthException: Invalid login credentials',
          'Email not confirmed',
          'User already registered',
          'Password should be at least 6 characters',
          'New password should be different from old',
          'Too many requests rate limit exceeded',
          'Invalid email address',
          'SocketException: network unreachable',
          'Provider is not enabled',
          'Manual linking is disabled',
        ];

        await NoesisLocaleService.setLanguage('br');
        final brOutputs = <String>[
          for (final err in errorInputs) SupabaseService.translateAuthError(err),
        ];

        for (final code in const ['en', 'fr', 'jp', 'ar']) {
          await NoesisLocaleService.setLanguage(code);
          for (var i = 0; i < errorInputs.length; i++) {
            final translated = SupabaseService.translateAuthError(errorInputs[i]);
            expect(translated.trim(), isNotEmpty);
            expect(
              translated,
              isNot(equals(brOutputs[i])),
              reason: 'Auth error #$i remained identical to br in $code',
            );
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(translated),
              isFalse,
              reason: 'Auth error #$i leaked PT in $code: $translated',
            );
          }

          expect(
            SupabaseService.extractOAuthCallbackError(
              Uri.parse('https://app.noesis/?code=ok'),
            ),
            isNull,
          );
        }
      },
    );

    test(
      'F10-T4: NotificationsService.buildNotificationsFromData handles all-clear empty state vs maximal multi-alert state and NoesisRemotePlatformConfig overrides across locales',
      () async {
        for (final code in const ['de', 'ar']) {
          await NoesisLocaleService.setLanguage(code);

          final emptyAlerts = NotificationsService.buildNotificationsFromData(
            now: DateTime(2026, 11, 29, 10),
            events: const [],
            sessions: const [],
            weeklyGoalMinutes: 0,
            dailyGoalMinutes: 0,
            decks: const [],
            notebooks: const [],
            exams: const [],
            roadmaps: const [],
            hasConfiguredAiKey: true,
            hasWelcomeBonus: false,
            isEmailConfirmed: true,
          );
          expect(emptyAlerts, hasLength(1));
          expect(emptyAlerts.single.id, startsWith('study_today_'));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              '${emptyAlerts.single.title} ${emptyAlerts.single.message} ${emptyAlerts.single.timeLabel}',
            ),
            isFalse,
          );

          final maximalAlerts = NotificationsService.buildNotificationsFromData(
            now: DateTime(2026, 11, 29, 10),
            events: [
              {
                'id': 'ev1',
                'title': 'Review Math',
                'start_time':
                    DateTime(2026, 11, 29, 12).toIso8601String(),
              },
            ],
            sessions: const [],
            weeklyGoalMinutes: 600,
            dailyGoalMinutes: 60,
            decks: [
              FlashcardDeck(
                id: 'd1',
                title: 'Algorithms',
                subject: 'CS',
                description: 'Deck',
                createdAt: DateTime(2026, 11, 29),
                cards: [
                  Flashcard(
                    id: 'c1',
                    front: 'Q',
                    back: 'A',
                    difficulty: 'hard',
                    lastReviewed: DateTime(2026, 11, 28, 10),
                  ),
                ],
              ),
            ],
            notebooks: const [],
            exams: const [],
            roadmaps: const [],
            hasConfiguredAiKey: false,
            hasWelcomeBonus: true,
            isEmailConfirmed: false,
          );
          expect(maximalAlerts.length, greaterThanOrEqualTo(3));
          for (final n in maximalAlerts) {
            expect(n.title.trim(), isNotEmpty);
            expect(n.message.trim(), isNotEmpty);
            expect(n.timeLabel.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(
                '${n.title} ${n.message} ${n.timeLabel}',
              ),
              isFalse,
              reason: 'Notification ${n.id} leaked PT in $code',
            );
          }

          final defaultCfg = NoesisRemotePlatformConfig.fromRow(
            const {'maintenance_mode': true},
          );
          expect(defaultCfg.maintenanceMessage.trim(), isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              defaultCfg.maintenanceMessage,
            ),
            isFalse,
          );

          final customCfg = NoesisRemotePlatformConfig.fromRow(
            const {'maintenance_message': 'Custom outage'},
          );
          expect(customCfg.maintenanceMessage, equals('Custom outage'));
        }
      },
    );

    test(
      'F10-T5: Desktop OAuth loopback HTML handles missing-code fragment bridge and error callback HTML with escaped localized text and RTL dir across jp/ar',
      () async {
        for (final code in const ['jp', 'ar']) {
          await NoesisLocaleService.setLanguage(code);
          final expectedBcp47 = NoesisLocaleService.bcp47;
          final expectedDir = code == 'ar' ? 'rtl' : 'ltr';
          String? capturedRedirectUrl;
          var bridgeHtml = '';
          var errorHtml = '';

          final ok = await oauth_loopback.runDesktopOAuthLoopback(
            client: SupabaseService.client,
            startAuthFlow: (redirectUrl) async {
              capturedRedirectUrl = redirectUrl;
              return OAuthResponse(
                provider: OAuthProvider.google,
                url:
                    'https://accounts.google.com/o/oauth2/v2/auth?redirect_to=${Uri.encodeComponent(redirectUrl)}',
              );
            },
            launchBrowserOverride: (authUri) async {
              final callbackBase = Uri.parse(capturedRedirectUrl!);

              final bridgeSocket = await Socket.connect(
                InternetAddress.loopbackIPv4,
                callbackBase.port,
              );
              bridgeSocket.write(
                'GET / HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n',
              );
              await bridgeSocket.flush();
              bridgeHtml = await utf8.decoder.bind(bridgeSocket).join();
              await bridgeSocket.close();

              final errorSocket = await Socket.connect(
                InternetAddress.loopbackIPv4,
                callbackBase.port,
              );
              errorSocket.write(
                'GET /?error=access_denied HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n',
              );
              await errorSocket.flush();
              errorHtml = await utf8.decoder.bind(errorSocket).join();
              await errorSocket.close();
              return true;
            },
            sessionFromUrlOverride: (_) async {},
          );

          expect(ok, isTrue);
          for (final html in [bridgeHtml, errorHtml]) {
            expect(html, contains('lang="$expectedBcp47"'));
            expect(html.toLowerCase(), contains('dir="$expectedDir"'));
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(html),
              isFalse,
              reason: 'OAuth HTML leaked PT in $code',
            );
          }
          expect(errorHtml, contains('#FF7A90'));
        }
      },
    );
  });
}
