import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/gemini_service.dart';
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/supabase_service.dart';
import 'package:noesis/features/auth/auth_screen.dart';
import 'package:noesis/features/flashcards/flashcards_screen.dart';
import 'package:noesis/features/flashcards/models/flashcard_model.dart';
import 'package:noesis/features/landing/landing_screen.dart';
import 'package:noesis/features/profile/profile_screen.dart';
import 'package:noesis/features/quizzes/data/exam_models_catalog.dart';
import 'package:noesis/features/quizzes/quiz_screen.dart';
import 'package:noesis/features/ranking/data/ranking_service.dart';
import 'package:noesis/features/ranking/ranking_screen.dart';
import 'package:noesis/features/settings/settings_screen.dart';
import 'package:noesis/main.dart';
import 'package:noesis/widgets/country_flag_icon.dart';

import '../../harness/mock_http_overrides.dart';
import '../../harness/test_app_harness.dart';
import '../helpers/localization_test_helpers.dart';

class _CapturingHttpOverrides extends HttpOverrides {
  _CapturingHttpOverrides(this.capturedBodies);

  final List<String> capturedBodies;
  final HttpOverrides _delegate = MockHttpOverrides();

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _CapturingHttpClient(
      _delegate.createHttpClient(context),
      capturedBodies,
    );
  }
}

class _CapturingHttpClient implements HttpClient {
  _CapturingHttpClient(this._inner, this.capturedBodies);

  final HttpClient _inner;
  final List<String> capturedBodies;

  @override
  bool get autoUncompress => _inner.autoUncompress;
  @override
  set autoUncompress(bool value) => _inner.autoUncompress = value;
  @override
  Duration? get connectionTimeout => _inner.connectionTimeout;
  @override
  set connectionTimeout(Duration? value) => _inner.connectionTimeout = value;
  @override
  Duration get idleTimeout => _inner.idleTimeout;
  @override
  set idleTimeout(Duration value) => _inner.idleTimeout = value;
  @override
  int? get maxConnectionsPerHost => _inner.maxConnectionsPerHost;
  @override
  set maxConnectionsPerHost(int? value) => _inner.maxConnectionsPerHost = value;
  @override
  String? get userAgent => _inner.userAgent;
  @override
  set userAgent(String? value) => _inner.userAgent = value;

  @override
  void addCredentials(Uri url, String realm, HttpClientCredentials credentials) =>
      _inner.addCredentials(url, realm, credentials);
  @override
  void addProxyCredentials(
    String host,
    int port,
    String realm,
    HttpClientCredentials credentials,
  ) =>
      _inner.addProxyCredentials(host, port, realm, credentials);
  @override
  set authenticate(
    Future<bool> Function(Uri url, String realm, String? account)? f,
  ) =>
      _inner.authenticate = f;
  @override
  set authenticateProxy(
    Future<bool> Function(String host, int port, String realm, String? account)?
        f,
  ) =>
      _inner.authenticateProxy = f;
  @override
  set badCertificateCallback(
    bool Function(X509Certificate cert, String host, int port)? callback,
  ) =>
      _inner.badCertificateCallback = callback;
  @override
  set findProxy(String Function(Uri url)? f) => _inner.findProxy = f;
  @override
  set connectionFactory(
    Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)?
        f,
  ) =>
      _inner.connectionFactory = f;
  @override
  set keyLog(Function(String line)? callback) => _inner.keyLog = callback;
  @override
  void close({bool force = false}) => _inner.close(force: force);

  @override
  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  ) =>
      openUrl(method, Uri(scheme: 'http', host: host, port: port, path: path));

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    final innerReq = await _inner.openUrl(method, url);
    return _CapturingHttpClientRequest(innerReq, capturedBodies);
  }

  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      open('GET', host, port, path);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      open('POST', host, port, path);
  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      open('PUT', host, port, path);
  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);
  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      open('DELETE', host, port, path);
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);
  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      open('PATCH', host, port, path);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);
  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      open('HEAD', host, port, path);
  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);
}

class _CapturingHttpClientRequest implements HttpClientRequest {
  _CapturingHttpClientRequest(this._inner, this.capturedBodies);

  final HttpClientRequest _inner;
  final List<String> capturedBodies;
  final List<int> _buffer = [];
  bool _recorded = false;

  void _flushCapturedBody() {
    if (_recorded) return;
    _recorded = true;
    capturedBodies.add(utf8.decode(_buffer, allowMalformed: true));
  }

  @override
  bool get bufferOutput => _inner.bufferOutput;
  @override
  set bufferOutput(bool value) => _inner.bufferOutput = value;
  @override
  int get contentLength => _inner.contentLength;
  @override
  set contentLength(int value) => _inner.contentLength = value;
  @override
  Encoding get encoding => _inner.encoding;
  @override
  set encoding(Encoding value) => _inner.encoding = value;
  @override
  bool get followRedirects => _inner.followRedirects;
  @override
  set followRedirects(bool value) => _inner.followRedirects = value;
  @override
  int get maxRedirects => _inner.maxRedirects;
  @override
  set maxRedirects(int value) => _inner.maxRedirects = value;
  @override
  bool get persistentConnection => _inner.persistentConnection;
  @override
  set persistentConnection(bool value) => _inner.persistentConnection = value;
  @override
  HttpHeaders get headers => _inner.headers;
  @override
  HttpConnectionInfo? get connectionInfo => _inner.connectionInfo;
  @override
  List<Cookie> get cookies => _inner.cookies;
  @override
  String get method => _inner.method;
  @override
  Uri get uri => _inner.uri;

  @override
  void add(List<int> data) {
    _buffer.addAll(data);
    _inner.add(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _inner.addError(error, stackTrace);

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    final chunks = <int>[];
    await for (final chunk in stream) {
      chunks.addAll(chunk);
    }
    _buffer.addAll(chunks);
    await _inner.addStream(Stream.value(chunks));
  }

  @override
  Future<HttpClientResponse> close() {
    _flushCapturedBody();
    return _inner.close();
  }

  @override
  Future<HttpClientResponse> get done => _inner.done;
  @override
  Future<void> flush() => _inner.flush();
  @override
  void write(Object? obj) {
    _buffer.addAll(utf8.encode(obj.toString()));
    _inner.write(obj);
  }

  @override
  void writeAll(Iterable objects, [String separator = '']) {
    _buffer.addAll(utf8.encode(objects.join(separator)));
    _inner.writeAll(objects, separator);
  }

  @override
  void writeCharCode(int charCode) {
    _buffer.add(charCode);
    _inner.writeCharCode(charCode);
  }

  @override
  void writeln([Object? obj = '']) {
    _buffer.addAll(utf8.encode('$obj\n'));
    _inner.writeln(obj);
  }

  @override
  void abort([Object? exception, StackTrace? stackTrace]) =>
      _inner.abort(exception, stackTrace);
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

  group('Tier 4 Real-World Scenarios 1–4', () {
    testWidgets(
      'Scenario 1 (F1, F4, F5, F6, F9, F12, F15): Arabic (ar) RTL Full Study Session (Landing -> RootScreen -> Flashcards -> Quizzes -> Settings)',
      (tester) async {
        await LocalizationTestHelpers.resetState(initialCode: 'en');
        RootScreen.bypassAuthForTesting = false;
        RootScreen.isWebOverrideForTesting = true;

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(find.byType(LandingScreen), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(LandingScreen))),
          equals(TextDirection.ltr),
        );

        await tester.tap(find.byKey(const Key('landing_language_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final arLandingOpt = find.byKey(const Key('landing_lang_option_ar'));
        await tester.ensureVisible(arLandingOpt);
        await tester.tap(arLandingOpt);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('ar'));
        expect(
          Directionality.of(tester.element(find.byType(LandingScreen))),
          equals(TextDirection.rtl),
        );
        expect(
          tester.getCenter(find.byKey(const Key('landing_language_button'))).dx,
          lessThan(640),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(
              tester,
              find.byKey(const Key('landing_nav_login_button')),
            ),
          ),
          isFalse,
        );

        // Transition to authenticated RootScreen preserving Arabic RTL.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        RootScreen.bypassAuthForTesting = true;
        RootScreen.isWebOverrideForTesting = null;
        await NoesisLocaleService.resetForTesting(clearStoredPreference: false);
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(find.byType(RootScreen), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(RootScreen))),
          equals(TextDirection.rtl),
        );
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('sidebar_expanded_panel')))
              .dx,
          greaterThan(800),
        );
        expect(
          tester
              .getCenter(find.byKey(const Key('notifications_bell_button')))
              .dx,
          lessThan(400),
        );

        // Study session tabs: Flashcards (2) -> Quizzes (1) -> Settings (6).
        RootScreen.switchTab(2);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);
        expect(find.byType(FlashcardsScreen), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(FlashcardsScreen))),
          equals(TextDirection.rtl),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(FlashcardsScreen)),
          ),
          isFalse,
        );

        RootScreen.switchTab(1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);
        expect(find.byType(QuizScreen), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(QuizScreen))),
          equals(TextDirection.rtl),
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(QuizScreen)),
          ),
          isFalse,
        );

        RootScreen.switchTab(6);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(SettingsScreen))),
          equals(TextDirection.rtl),
        );
        final arSettingsOpt = find.byKey(const Key('settings_lang_option_ar'));
        await tester.ensureVisible(arSettingsOpt);
        await tester.pump();
        expect(arSettingsOpt, findsOneWidget);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(SettingsScreen)),
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'Scenario 2 (F1, F4, F12, F13, F14): Japanese (ja) Exam Model Catalog, JLPT Blueprint Preview, AI Quiz/Flashcards & Flashcard Deck Workflow',
      (tester) async {
        final prevProvider = GeminiService.provider;
        final prevKey = GeminiService.apiKey;
        final prevModel = GeminiService.model;
        final capturedBodies = <String>[];

        addTearDown(() {
          GeminiService.provider = prevProvider;
          GeminiService.apiKey = prevKey;
          GeminiService.model = prevModel;
          MockHttpOverrides.install();
        });

        await LocalizationTestHelpers.resetState(initialCode: 'jp');
        HttpOverrides.global = _CapturingHttpOverrides(capturedBodies);
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        RootScreen.switchTab(1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        expect(find.byType(QuizScreen), findsOneWidget);
        final quizText = _extractAllTextUnder(tester, find.byType(QuizScreen));
        expect(quizText, isNot(contains('Simulado Oficial')));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(quizText),
          isFalse,
        );

        final jlpt = ExamModelsCatalog.models.firstWhere(
          (m) => m.id == 'jlpt',
        );
        final jlptCard = find.text(jlpt.localizedName).first;
        await tester.ensureVisible(jlptCard);
        await tester.tap(jlptCard);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        expect(find.text(jlpt.localizedSummary), findsOneWidget);

        // Locate "Ver Parâmetros (.md)" by localized text (Icons.menu_book_outlined appears twice).
        final previewBtn = find.text(NoesisL10n.tr('Ver Parâmetros (.md)'));
        expect(previewBtn, findsOneWidget);
        await tester.ensureVisible(previewBtn);
        await tester.tap(previewBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        final blueprintDialog = find.byType(Dialog);
        expect(blueprintDialog, findsOneWidget);
        final dialogHeaderText = _extractAllTextUnder(tester, blueprintDialog);
        expect(dialogHeaderText, isNot(contains('Guia Oficial (.md)')));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(dialogHeaderText),
          isFalse,
        );

        final closeBtn = find.descendant(
          of: blueprintDialog,
          matching: find.byIcon(Icons.close_rounded),
        );
        await tester.tap(closeBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        // Run blueprint load, AI quiz & flashcard generation under tester.runAsync
        // because GeminiService parses payloads with compute(...) isolates.
        GeminiService.provider = 'openai';
        GeminiService.apiKey = 'test-openai-key';
        GeminiService.model = 'gpt-4o-mini';

        final blueprint = await tester.runAsync(
          () => ExamModelsCatalog.loadBlueprint(jlpt),
        );
        expect(blueprint, isNotNull);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(blueprint!),
          isFalse,
        );

        MockHttpOverrides.customResponseBody = jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {
                    'question': '「食べる」の丁寧形はどれですか。',
                    'options': ['食べます', '食べない', '食べた', '食べろ'],
                    'correctIndex': 0,
                    'explanation': 'ます形が丁寧形です。',
                    'discipline': '文法',
                  },
                ]),
              },
            },
          ],
        });

        final generatedQuiz = await tester.runAsync(
          () => GeminiService.generateQuizBatch(
            subject: jlpt.localizedSubject,
            topic: jlpt.localizedTopic,
            batchCount: 1,
            totalTarget: 1,
            startNumber: 1,
            batchIndex: 0,
            difficulty: jlpt.localizedDifficulty,
            examModelName: jlpt.localizedName,
            examBlueprintText: blueprint,
          ),
        );
        expect(generatedQuiz, isNotEmpty);

        MockHttpOverrides.customResponseBody = jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {'front': '勉強', 'back': 'Study / 学習'},
                ]),
              },
            },
          ],
        });

        final generatedCards = await tester.runAsync(
          () => GeminiService.generateFlashcards(
            subject: jlpt.localizedSubject,
            topic: 'JLPT N3',
            count: 1,
          ),
        );
        expect(generatedCards, isNotEmpty);

        expect(capturedBodies.length, greaterThanOrEqualTo(2));
        for (final body in capturedBodies) {
          expect(body, contains('Japanese'));
          expect(body.toLowerCase(), isNot(contains('português')));
        }

        // Save a Japanese deck and inspect it in FlashcardsScreen.
        const deckId = 'scenario2-jlpt-n3-deck';
        addTearDown(() async {
          await tester.runAsync(
            () => SupabaseService.deleteFlashcardDeck(deckId),
          );
        });
        await tester.runAsync(
          () => SupabaseService.saveFlashcardDeck(
            FlashcardDeck(
              id: deckId,
              title: 'JLPT N3 文法デッキ',
              subject: '日本語',
              description: '文法・語彙',
              createdAt: DateTime(2026, 11, 27),
              cards: [
                Flashcard(
                  id: 'jlpt-c1',
                  front: '勉強',
                  back: 'Study',
                  difficulty: 'unreviewed',
                ),
              ],
            ),
          ),
        );

        RootScreen.switchTab(2);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        expect(find.text('JLPT N3 文法デッキ'), findsOneWidget);
        expect(
          find.byKey(const Key('filter_status_to_review')),
          findsOneWidget,
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(FlashcardsScreen)),
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'Scenario 3 (F2, F3, F5, F9, F10): First-time pt-PT browser visitor switches to French (fr) and persists across relaunch over pt-PT OS',
      (tester) async {
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('pt', 'PT')],
        );
        RootScreen.bypassAuthForTesting = false;
        RootScreen.isWebOverrideForTesting = true;

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('pt'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );
        var materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.locale, equals(const Locale('pt', 'PT')));

        final ptLoginText = _extractAllTextUnder(
          tester,
          find.byKey(const Key('landing_nav_login_button')),
        );
        expect(ptLoginText.trim(), isNot('Acessar ferramenta'));

        // Switch via Landing top-bar switcher to French (fr).
        await tester.tap(find.byKey(const Key('landing_language_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final frOpt = find.byKey(const Key('landing_lang_option_fr'));
        await tester.ensureVisible(frOpt);
        await tester.tap(frOpt);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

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

        // Open AuthScreen and verify French UI with zero PT leakage.
        await tester.tap(find.byKey(const Key('landing_nav_login_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await TestAppHarness.drainAsync(tester);

        expect(find.byType(AuthScreen), findsOneWidget);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(AuthScreen)),
          ),
          isFalse,
        );

        // Relaunch under pt-PT OS locale and verify French persists.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        RootScreen.bypassAuthForTesting = true;
        RootScreen.isWebOverrideForTesting = null;
        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('pt', 'PT')],
        );
        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('fr'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.manual),
        );
        materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.locale, equals(const Locale('fr', 'FR')));

        final settingsTooltip = tester.widget<Tooltip>(
          find.descendant(
            of: find.byKey(const Key('top_bar_settings_button')),
            matching: find.byType(Tooltip),
          ),
        );
        expect(settingsTooltip.message, isNot('Configurações'));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(RootScreen)),
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'Scenario 4 (F2, F4, F9, F10, F11): Unsupported sv-SE locale falls back to English (en) across Auth, Notifications popover, ProfileDialog, Ranking & Profile',
      (tester) async {
        await LocalizationTestHelpers.resetState(
          platformLocalesOverride: const [Locale('sv', 'SE')],
        );
        RootScreen.bypassAuthForTesting = false;
        RootScreen.isWebOverrideForTesting = false;

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);

        expect(NoesisLocaleService.currentCode, equals('en'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );
        expect(find.byType(AuthScreen), findsOneWidget);

        await tester.tap(find.text(NoesisL10n.tr('Criar Conta', null, 'en')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(AuthScreen)),
          ),
          isFalse,
        );

        // Complete sign-in -> RootScreen onboarding.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        RootScreen.bypassAuthForTesting = true;
        RankingService.allowSyntheticPeersForTesting = true;
        await RankingService.instance.resetForTesting();
        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: false,
          platformLocalesOverride: const [Locale('sv', 'SE')],
        );

        await LocalizationTestHelpers.pumpNoesisApp(tester);
        await TestAppHarness.drainAsync(tester);
        expect(NoesisLocaleService.currentCode, equals('en'));

        // Open Notifications popover (rendered via Stack + ConstrainedBox(390, 520), not Dialog).
        await tester.tap(find.byKey(const Key('notifications_bell_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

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

        // Open ProfileSettingsDialog from sidebar.
        final profileBtn = find.byKey(const Key('sidebar_profile_button'));
        await tester.ensureVisible(profileBtn);
        await tester.tap(profileBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);

        final profileDialog = find.byType(Dialog);
        expect(profileDialog, findsOneWidget);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, profileDialog),
          ),
          isFalse,
        );

        Navigator.of(tester.element(profileDialog)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await TestAppHarness.drainAsync(tester);

        // Navigate to Ranking (11) & Profile (12).
        RootScreen.switchTab(11);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);
        expect(find.byKey(const Key('ranking_screen_root')), findsOneWidget);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(RankingScreen)),
          ),
          isFalse,
        );

        RootScreen.switchTab(12);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await TestAppHarness.drainAsync(tester);
        expect(find.byKey(const Key('profile_screen_root')), findsOneWidget);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            _extractAllTextUnder(tester, find.byType(ProfileScreen)),
          ),
          isFalse,
        );
      },
    );
  });
}
