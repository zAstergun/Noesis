import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/audio_service.dart';
import 'package:noesis/core/gemini_service.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/noesis_agent_tools.dart';
import 'package:noesis/core/tts/tts_helper.dart' as tts_helper;
import 'package:noesis/features/flashcards/models/flashcard_model.dart';
import 'package:noesis/features/quizzes/data/exam_models_catalog.dart';
import 'package:noesis/features/roadmaps/models/roadmap_model.dart';

import '../../harness/mock_http_overrides.dart';
import '../helpers/localization_test_helpers.dart';

class _CapturedHttpCall {
  const _CapturedHttpCall({required this.uri, required this.body});
  final Uri uri;
  final String body;
}

class _CapturingHttpOverrides extends HttpOverrides {
  _CapturingHttpOverrides(this.capturedCalls);

  final List<_CapturedHttpCall> capturedCalls;
  final HttpOverrides _delegate = MockHttpOverrides();

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _CapturingHttpClient(
      _delegate.createHttpClient(context),
      capturedCalls,
    );
  }
}

class _CapturingHttpClient implements HttpClient {
  _CapturingHttpClient(this._inner, this.capturedCalls);

  final HttpClient _inner;
  final List<_CapturedHttpCall> capturedCalls;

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
    return _CapturingHttpClientRequest(innerReq, url, capturedCalls);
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
  _CapturingHttpClientRequest(this._inner, this._url, this.capturedCalls);

  final HttpClientRequest _inner;
  final Uri _url;
  final List<_CapturedHttpCall> capturedCalls;
  final List<int> _buffer = [];
  bool _recorded = false;

  void _flushCapturedBody() {
    if (_recorded) return;
    _recorded = true;
    capturedCalls.add(
      _CapturedHttpCall(
        uri: _url,
        body: utf8.decode(_buffer, allowMalformed: true),
      ),
    );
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

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('Tier 3 Pairwise P3 — Catalogs × AI Prompts × TTS × Installer Independence', () {
    test(
      'T3-P3-T1: ExamModelsCatalog blueprint + formatBatchSectionDirective feeds GeminiService.generateQuizBatch in Japanese (jp) and Arabic (ar)',
      () async {
        final prevProvider = GeminiService.provider;
        final prevKey = GeminiService.apiKey;
        final prevModel = GeminiService.model;
        final captured = <_CapturedHttpCall>[];
        HttpOverrides.global = _CapturingHttpOverrides(captured);

        addTearDown(() {
          GeminiService.provider = prevProvider;
          GeminiService.apiKey = prevKey;
          GeminiService.model = prevModel;
          MockHttpOverrides.install();
        });

        GeminiService.provider = 'openai';
        GeminiService.apiKey = 'test-openai-key';
        GeminiService.model = 'gpt-4o-mini';
        MockHttpOverrides.customResponseBody = jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {
                    'question': 'Q1',
                    'options': ['A', 'B', 'C', 'D'],
                    'correctIndex': 0,
                    'explanation': 'Exp',
                    'discipline': 'Sec',
                  },
                ]),
              },
            },
          ],
        });

        final model = ExamModelsCatalog.models.firstWhere(
          (m) => m.id == 'comptia_security_plus',
        );

        for (final entry in const [('jp', 'Japanese'), ('ar', 'Arabic')]) {
          await NoesisLocaleService.setLanguage(entry.$1);
          captured.clear();

          final blueprint = await ExamModelsCatalog.loadBlueprint(model);
          expect(blueprint, isNotNull);
          expect(blueprint!.trim(), isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(blueprint),
            isFalse,
            reason: 'Blueprint leaked Portuguese for ${entry.$1}',
          );

          final directive = model.formatBatchSectionDirective(
            totalTarget: 10,
            startNumber: 1,
            batchCount: 2,
          );
          expect(directive.trim(), isNotEmpty);
          expect(directive, isNot(contains('ORDEM SEQUENCIAL OBRIGATÓRIA')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(directive),
            isFalse,
          );

          final quiz = await GeminiService.generateQuizBatch(
            subject: model.localizedSubject,
            topic: model.localizedTopic,
            batchCount: 2,
            totalTarget: 10,
            startNumber: 1,
            batchIndex: 0,
            difficulty: model.localizedDifficulty,
            examModelName: model.localizedName,
            examBlueprintText: blueprint,
          );
          expect(quiz, isNotEmpty);
          expect(captured, isNotEmpty);

          final body = captured.last.body;
          expect(
            body,
            contains(entry.$2),
            reason: 'Outbound quiz prompt must instruct ${entry.$2}',
          );
          expect(body.toLowerCase(), isNot(contains('português')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(body),
            isFalse,
            reason: 'Outbound quiz prompt leaked Portuguese for ${entry.$1}',
          );
        }
      },
    );

    test(
      'T3-P3-T2: Windows Inno Setup 15-language installer independence vs OS auto-detection (pt-PT vs pt-BR vs sv-SE -> en) & native platform config parity',
      () async {
        final iss = LocalizationTestHelpers.readProjectFile(
          'scripts/noesis_setup.iss',
        );
        expect(iss, contains('ShowLanguageDialog=yes'));
        expect(iss, contains('LanguageDetectionMethod=uilanguage'));

        final langSectionMatch = RegExp(
          r'\[Languages\]([\s\S]*?)(?:\r?\n\[|$)',
        ).firstMatch(iss);
        expect(langSectionMatch, isNotNull);
        final langLines = langSectionMatch!
            .group(1)!
            .split(RegExp(r'\r?\n'))
            .map((l) => l.trim())
            .where((l) => l.startsWith('Name:'))
            .toList();
        expect(langLines.length, equals(15));

        for (final islPath in const [
          'scripts/isl/ChineseSimplified.isl',
          'scripts/isl/Vietnamese.isl',
          'scripts/isl/Indonesian.isl',
        ]) {
          final content = LocalizationTestHelpers.readProjectFile(islPath);
          expect(content.length, greaterThan(1000));
          expect(content, contains('[LangOptions]'));
          expect(content, contains('[Messages]'));
        }

        // Installer must remain decoupled from app auto-detection (no registry/INI/CLI flag writes).
        expect(RegExp(r'^\[Registry\]', multiLine: true).hasMatch(iss), isFalse);
        expect(RegExp(r'^\[INI\]', multiLine: true).hasMatch(iss), isFalse);
        expect(RegExp(r'^\[Code\]', multiLine: true).hasMatch(iss), isFalse);
        expect(iss, isNot(contains('{language}')));

        final rootPath = LocalizationTestHelpers.projectRoot().path;
        expect(
          Directory(
            '$rootPath${Platform.pathSeparator}scripts${Platform.pathSeparator}installer_languages',
          ).existsSync(),
          isFalse,
        );

        // Verify native manifests declare 15 locales & RTL support.
        final androidManifest = LocalizationTestHelpers.readProjectFile(
          'android/app/src/main/AndroidManifest.xml',
        );
        expect(androidManifest, contains('android:supportsRtl="true"'));
        expect(androidManifest, contains('locale|layoutDirection'));

        final infoPlist = LocalizationTestHelpers.readProjectFile(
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
          expect(infoPlist, contains('<string>$tag</string>'));
        }

        final webIndex = LocalizationTestHelpers.readProjectFile('web/index.html');
        expect(webIndex, contains('<html lang="en">'));
        expect(webIndex, contains("'pt-PT'"));
        expect(webIndex, contains("'pt-BR'"));
        final ptPtCheckPos = webIndex.indexOf("tag === 'pt-pt'");
        final ptBrCheckPos = webIndex.indexOf("tag === 'pt'");
        expect(ptPtCheckPos, greaterThanOrEqualTo(0));
        expect(ptPtCheckPos, lessThan(ptBrCheckPos));

        final webManifest = LocalizationTestHelpers.readProjectFile(
          'web/manifest.json',
        );
        expect(webManifest, contains('"lang": "en"'));

        // Cross-check runtime OS auto-detection independence.
        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: true,
          platformLocalesOverride: const [Locale('pt', 'PT')],
        );
        expect(NoesisLocaleService.currentCode, equals('pt'));
        expect(
          NoesisLocaleService.selectionSource,
          equals(NoesisLocaleSource.auto),
        );

        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: true,
          platformLocalesOverride: const [Locale('pt', 'BR')],
        );
        expect(NoesisLocaleService.currentCode, equals('br'));

        await NoesisLocaleService.resetForTesting(
          clearStoredPreference: true,
          platformLocalesOverride: const [Locale('sv', 'SE')],
        );
        expect(NoesisLocaleService.currentCode, equals('en'));
      },
    );

    test(
      'T3-P3-T3: AudioService.detectLanguage -> AudioService.generateAiSpeech -> tts_web.dart routing parity across pt-PT, pt-BR, ja-JP, ar-SA, fr-FR',
      () async {
        final prevProvider = GeminiService.provider;
        final prevKey = GeminiService.apiKey;
        final captured = <_CapturedHttpCall>[];
        HttpOverrides.global = _CapturingHttpOverrides(captured);

        addTearDown(() {
          GeminiService.provider = prevProvider;
          GeminiService.apiKey = prevKey;
          MockHttpOverrides.install();
        });

        GeminiService.provider = 'google';
        GeminiService.apiKey = null;

        expect(
          AudioService.detectLanguage('日本語の勉強をしています'),
          equals('ja-JP'),
        );
        expect(AudioService.detectLanguage('مرحبا بكم في التعليم'), equals('ar-SA'));
        expect(
          AudioService.detectLanguage('Bonjour, comment allez-vous'),
          equals('fr-FR'),
        );
        expect(
          AudioService.detectLanguage('Guten Morgen, das ist ein Studium'),
          equals('de-DE'),
        );
        expect(AudioService.detectLanguage('Привет мир обучение'), equals('ru-RU'));

        // Neutral text inherits active NoesisLocaleService.bcp47 (distinguishing pt-PT).
        await NoesisLocaleService.setLanguage('pt');
        expect(AudioService.detectLanguage('12345'), equals('pt-PT'));

        MockHttpOverrides.customResponseBody = '';
        final ptSpeech = await AudioService.generateAiSpeech(text: '12345');
        expect(ptSpeech, equals('speech:pt-PT:12345'));

        final frSpeech = await AudioService.generateAiSpeech(
          text: 'Bonjour',
          language: 'fr-FR',
        );
        expect(frSpeech, equals('speech:fr-FR:Bonjour'));

        MockHttpOverrides.customResponseBody = 'FAKE_MP3';
        captured.clear();
        final arAudioUri = await AudioService.generateAiSpeech(text: 'مرحبا');
        expect(arAudioUri, startsWith('data:audio/mp3;base64,'));
        expect(captured, isNotEmpty);
        expect(captured.last.uri.toString(), contains('tl=ar-SA'));

        final ttsWeb = LocalizationTestHelpers.readProjectFile(
          'lib/core/tts/tts_web.dart',
        );
        expect(ttsWeb.indexOf('pt-PT'), lessThan(ttsWeb.indexOf('pt-BR')));
        for (final prefix in const [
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
        ]) {
          expect(ttsWeb, contains(prefix));
        }

        tts_helper.speakWeb('Teste', 'pt-PT');
        tts_helper.stopWeb();
      },
    );

    test(
      'T3-P3-T4: Offline AI fallback cascade across GeminiService (chat, quiz, flashcards, roadmap, study note) + NoesisAgentTools in German (de) and Korean (kr)',
      () async {
        final prevProvider = GeminiService.provider;
        final prevKey = GeminiService.apiKey;
        addTearDown(() {
          GeminiService.provider = prevProvider;
          GeminiService.apiKey = prevKey;
        });

        GeminiService.provider = 'google';
        GeminiService.apiKey = null;

        for (final code in const ['de', 'kr']) {
          await NoesisLocaleService.setLanguage(code);

          final chat = await GeminiService.executeAgentChat(
            userMessage: 'Study plan',
            history: const [],
          );
          expect(chat.trim(), isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(chat),
            isFalse,
            reason: 'Offline chat leaked PT in $code',
          );

          final quiz = await GeminiService.generateQuizBatch(
            subject: 'Algorithms',
            topic: 'Graphs',
            batchCount: 2,
            totalTarget: 2,
            startNumber: 1,
            batchIndex: 0,
            difficulty: 'Medium',
          );
          expect(quiz, isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(jsonEncode(quiz)),
            isFalse,
            reason: 'Offline quiz leaked PT in $code',
          );

          final cards = await GeminiService.generateFlashcards(
            subject: 'Algorithms',
            topic: 'Graphs',
            count: 2,
          );
          expect(cards, isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(jsonEncode(cards)),
            isFalse,
            reason: 'Offline flashcards leaked PT in $code',
          );

          final roadmap = await GeminiService.generateStudyRoadmap(
            goal: 'Master Algorithms',
            subject: 'Computer Science',
          );
          expect(roadmap.steps, isNotEmpty);
          final roadmapText =
              '${roadmap.title} ${roadmap.steps.map((s) => '${s.title} ${s.description}').join(' ')}';
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(roadmapText),
            isFalse,
            reason: 'Offline roadmap leaked PT in $code',
          );

          final note = await GeminiService.formatStudyNote(
            rawText: 'Binary search runs in O(log n) time.',
          );
          expect(note.trim(), isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(note),
            isFalse,
            reason: 'Offline study note leaked PT in $code',
          );

          final declarations = NoesisAgentTools.googleRestFunctionDeclarations;
          expect(declarations.length, equals(20));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              jsonEncode(declarations),
            ),
            isFalse,
            reason: 'Agent tool declarations leaked PT in $code',
          );

          final suggestions =
              await NoesisAgentTools.buildContextualQuickSuggestions();
          expect(suggestions, isNotEmpty);
          final sugText = suggestions
              .map((s) => '${s.label} ${s.prompt} ${s.tooltip ?? ''}')
              .join(' ');
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(sugText),
            isFalse,
            reason: 'Quick suggestions leaked PT in $code',
          );

          final recs = await NoesisAgentTools.buildCalendarRecommendations(
            calendarEvents: const [],
            now: DateTime(2026, 11, 27, 9),
          );
          expect(recs, isNotEmpty);
          final recText = recs
              .map((r) => '${r.message} ${r.eventTitle} ${r.eventDescription}')
              .join(' ');
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(recText),
            isFalse,
            reason: 'Calendar recommendations leaked PT in $code',
          );
        }

        final deDate = NoesisAgentTools.parseNaturalDateTime(
          'morgen 15:00',
          now: DateTime(2026, 11, 27, 9),
        );
        expect(deDate.day, equals(28));
        expect(deDate.hour, equals(15));

        final enDate = NoesisAgentTools.parseNaturalDateTime(
          'tomorrow at 9am',
          now: DateTime(2026, 11, 27, 9),
        );
        expect(enDate.day, equals(28));
        expect(enDate.hour, equals(9));
      },
    );

    test(
      'T3-P3-T5: Full 39 ExamModelsCatalog templates, 8 categories, blueprints & default Roadmap/Flashcard models localize in French (fr) and Russian (ru)',
      () async {
        expect(ExamCategory.values.length, equals(8));
        expect(ExamModelsCatalog.models.length, equals(39));

        for (final code in const ['fr', 'ru']) {
          await NoesisLocaleService.setLanguage(code);

          for (final cat in ExamCategory.values) {
            expect(cat.localizedLabel.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(
                cat.localizedLabel,
              ),
              isFalse,
              reason: 'Category ${cat.name} leaked PT in $code: ${cat.localizedLabel}',
            );
          }

          for (final model in ExamModelsCatalog.models) {
            final fields = <String>[
              model.localizedName,
              model.localizedSubject,
              model.localizedTopic,
              model.localizedSummary,
              model.localizedOptionsFormat,
              model.localizedDifficulty,
              for (final s in model.sections) s.localizedName,
            ];
            for (final field in fields) {
              expect(field.trim(), isNotEmpty);
              expect(
                LocalizationTestHelpers.containsPortugueseLeakage(field),
                isFalse,
                reason: 'Model ${model.id} field "$field" leaked PT in $code',
              );
            }
          }

          for (final modelId in const [
            'enem',
            'comptia_security_plus',
            'jlpt',
            'usmle',
            'anpec',
          ]) {
            final model = ExamModelsCatalog.models.firstWhere(
              (m) => m.id == modelId,
            );
            final bp = await ExamModelsCatalog.loadBlueprint(model);
            expect(bp, isNotNull);
            expect(bp!.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(bp),
              isFalse,
              reason: 'Blueprint $modelId leaked PT in $code',
            );
          }

          final emptyRoadmap = StudyRoadmap.fromJson({});
          final emptyStep = RoadmapStep.fromJson({}, fallbackIndex: 0);
          final emptyDeck = FlashcardDeck.fromMap({});
          final hardCard = Flashcard(
            id: '1',
            front: 'Q',
            back: 'A',
            difficulty: 'hard',
          );
          final combinedDefaults =
              '${emptyRoadmap.title} ${emptyStep.title} ${emptyDeck.title} '
              '${hardCard.reviewReason()} ${RoadmapStepStatus.todo.label}';
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(combinedDefaults),
            isFalse,
            reason: 'Default model labels leaked PT in $code: $combinedDefaults',
          );
        }
      },
    );
  });
}
