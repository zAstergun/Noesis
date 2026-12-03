import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/audio_service.dart';
import 'package:noesis/core/gemini_service.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/noesis_agent_tools.dart';
import 'package:noesis/features/flashcards/models/flashcard_model.dart';
import 'package:noesis/features/flashcards/utils/deck_file_importer.dart';
import 'package:noesis/features/quizzes/data/exam_models_catalog.dart';
import 'package:noesis/features/roadmaps/models/roadmap_model.dart';

import '../../harness/mock_http_overrides.dart';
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
    Future<ConnectionTask<Socket>> Function(
      Uri url,
      String? proxyHost,
      int? proxyPort,
    )? f,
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

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('F13 — Static Catalogs, Offline Templates & TTS (Boundary)', () {
    test(
      'F13-T1: All 39 ExamModelsCatalog models localize name/subject/topic/summary/format/difficulty/sections across en, de, jp, and ar with zero PT leakage',
      () async {
        for (final code in const ['en', 'de', 'jp', 'ar']) {
          await NoesisLocaleService.setLanguage(code);

          for (final category in ExamCategory.values) {
            expect(category.label.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(category.label),
              isFalse,
              reason:
                  'ExamCategory.${category.name} leaked PT in $code: ${category.label}',
            );
          }

          final models = ExamModelsCatalog.models;
          expect(models, hasLength(39));
          for (final model in models) {
            for (final field in <String>[
              model.localizedName,
              model.localizedSubject,
              model.localizedTopic,
              model.localizedSummary,
              model.localizedOptionsFormat,
              model.localizedDifficulty,
              for (final s in model.sections) s.localizedName,
            ]) {
              expect(field.trim(), isNotEmpty);
              expect(
                LocalizationTestHelpers.containsPortugueseLeakage(field),
                isFalse,
                reason: 'Model ${model.id} leaked PT in $code: "$field"',
              );
            }
          }
        }

        expect(ExamModelsCatalog.findByName(null), isNull);
        expect(ExamModelsCatalog.findByName(''), isNull);
        expect(ExamModelsCatalog.findByName('enem'), isNotNull);
      },
    );

    test(
      'F13-T2: ExamModelsCatalog.loadBlueprint loads all 39 blueprints in non-br locales (en, ar) and handles section weight boundary (totalTarget = 0, 1, 180)',
      () async {
        await NoesisLocaleService.setLanguage('en');
        for (final model in ExamModelsCatalog.models) {
          final blueprint = await ExamModelsCatalog.loadBlueprint(model);
          expect(
            blueprint,
            isNotNull,
            reason: 'Missing blueprint for ${model.id}',
          );
          expect(blueprint!.trim(), isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(blueprint),
            isFalse,
            reason: 'Blueprint for ${model.id} leaked PT in en',
          );
        }

        await NoesisLocaleService.setLanguage('ar');
        final firstModel = ExamModelsCatalog.models.first;
        final arBlueprint = await ExamModelsCatalog.loadBlueprint(firstModel);
        expect(arBlueprint, isNotNull);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(arBlueprint!),
          isFalse,
        );

        expect(firstModel.resolveSectionPerQuestion(0), isEmpty);
        expect(firstModel.resolveSectionPerQuestion(1), hasLength(1));
        expect(firstModel.resolveSectionPerQuestion(180), hasLength(180));

        final singularDirective = firstModel.formatBatchSectionDirective(
          totalTarget: 10,
          startNumber: 1,
          batchCount: 1,
        );
        final pluralDirective = firstModel.formatBatchSectionDirective(
          totalTarget: 10,
          startNumber: 1,
          batchCount: 4,
        );
        expect(singularDirective.trim(), isNotEmpty);
        expect(pluralDirective.trim(), isNotEmpty);
        expect(singularDirective, isNot(equals(pluralDirective)));
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(singularDirective),
          isFalse,
        );
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(pluralDirective),
          isFalse,
        );
      },
    );

    test(
      'F13-T3: DeckFileImporter.parse handles empty bytes, extensionless/dot-only filenames, malformed ZIP headers, and partial Markdown Q/A across locales',
      () async {
        for (final code in const ['fr', 'jp']) {
          await NoesisLocaleService.setLanguage(code);

          final emptyDeck = DeckFileImporter.parse('.txt', const []);
          expect(emptyDeck.parsedCards, isEmpty);
          expect(emptyDeck.suggestedTitle.trim(), isNotEmpty);
          expect(emptyDeck.suggestedTitle, isNot(equals('Novo Baralho')));
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              '${emptyDeck.suggestedTitle} ${emptyDeck.suggestedSubject}',
            ),
            isFalse,
          );

          final badZip = DeckFileImporter.parse(
            'broken.apkg',
            const [0x50, 0x4B, 0x03, 0x04, 0x00, 0xFF],
          );
          expect(badZip.isAnkiFormat, isFalse);

          final partialMd = DeckFileImporter.parse(
            'partial.md',
            utf8.encode('Q: What is TCP?'),
          );
          expect(partialMd.parsedCards, isEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              partialMd.suggestedSubject,
            ),
            isFalse,
          );
        }
      },
    );

    test(
      'F13-T4: RoadmapStepStatus.fromString and Flashcard.reviewReason handle unknown/null/legacy PT/localized statuses across locales',
      () async {
        for (final code in const ['en', 'de']) {
          await NoesisLocaleService.setLanguage(code);

          expect(
            RoadmapStepStatus.fromString(null),
            equals(RoadmapStepStatus.todo),
          );
          expect(
            RoadmapStepStatus.fromString(''),
            equals(RoadmapStepStatus.todo),
          );
          expect(
            RoadmapStepStatus.fromString('invalid'),
            equals(RoadmapStepStatus.todo),
          );
          expect(
            RoadmapStepStatus.fromString('Concluída'),
            equals(RoadmapStepStatus.done),
          );
          expect(
            RoadmapStepStatus.fromString('Em andamento'),
            equals(RoadmapStepStatus.doing),
          );

          for (final status in RoadmapStepStatus.values) {
            expect(status.label.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(status.label),
              isFalse,
            );
          }

          final samples = <Flashcard>[
            Flashcard(
              id: '1',
              front: 'Q',
              back: 'A',
              difficulty: 'hard',
            ),
            Flashcard(
              id: '2',
              front: 'Q',
              back: 'A',
              difficulty: 'unreviewed',
            ),
            Flashcard(
              id: '3',
              front: 'Q',
              back: 'A',
              difficulty: 'good',
              lastReviewed: DateTime.now().subtract(const Duration(hours: 6)),
            ),
            Flashcard(
              id: '4',
              front: 'Q',
              back: 'A',
              difficulty: 'good',
              lastReviewed: DateTime.now().subtract(const Duration(days: 3)),
            ),
            Flashcard(
              id: '5',
              front: 'Q',
              back: 'A',
              difficulty: 'easy',
            ),
            Flashcard(
              id: '6',
              front: 'Q',
              back: 'A',
              difficulty: 'xyz',
            ),
          ];

          for (final card in samples) {
            final reason = card.reviewReason();
            expect(reason.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(reason),
              isFalse,
              reason:
                  'Flashcard(${card.difficulty}) reviewReason leaked PT in $code: $reason',
            );
          }
        }
      },
    );

    test(
      'F13-T5: AudioService.detectLanguage handles empty, whitespace, digits/punctuation, mixed scripts, and pt-PT vs pt-BR disambiguation',
      () async {
        await NoesisLocaleService.setLanguage('fr');
        expect(AudioService.detectLanguage(''), equals('fr-FR'));
        expect(AudioService.detectLanguage('   '), equals('fr-FR'));
        expect(AudioService.detectLanguage('12345 !!!'), equals('fr-FR'));

        expect(AudioService.detectLanguage('Hello مرحبا'), equals('ar-SA'));
        expect(AudioService.detectLanguage('Test 日本語の勉強'), equals('ja-JP'));

        final viDetected = AudioService.detectLanguage(
          'Học lập trình tiếng Việt',
        );
        expect(
          viDetected.startsWith('vi') || viDetected.startsWith('vn'),
          isTrue,
        );

        await NoesisLocaleService.setLanguage('pt');
        expect(
          AudioService.detectLanguage('Segurança de rede e criptografia'),
          equals('pt-PT'),
        );
        await NoesisLocaleService.setLanguage('br');
        expect(
          AudioService.detectLanguage('Segurança de rede e criptografia'),
          equals('pt-BR'),
        );
      },
    );

    test(
      'F13-T6: AudioService.generateAiSpeech ignores empty/HTML-only text, strips HTML tags, and handles HTTP 500 fallback',
      () async {
        final prevProvider = GeminiService.provider;
        final prevKey = GeminiService.apiKey;
        addTearDown(() {
          GeminiService.provider = prevProvider;
          GeminiService.apiKey = prevKey;
          MockHttpOverrides.customStatusCode = 200;
          MockHttpOverrides.customResponseBody = '';
        });

        GeminiService.provider = 'google';
        GeminiService.apiKey = null;

        expect(
          await AudioService.generateAiSpeech(text: '', language: 'fr-FR'),
          isNull,
        );
        expect(
          await AudioService.generateAiSpeech(
            text: '<b>   </b>',
            language: 'fr-FR',
          ),
          isNull,
        );

        MockHttpOverrides.customStatusCode = 500;
        MockHttpOverrides.customResponseBody = '';
        final fallback = await AudioService.generateAiSpeech(
          text: '<p>Bonjour <b>monde</b></p>',
          language: 'fr-FR',
        );
        expect(fallback, equals('speech:fr-FR:Bonjour monde'));
      },
    );
  });

  group('F14 — AI Prompts & Agent Tools (Boundary)', () {
    test(
      'F14-T1: GeminiService outbound payloads for generateQuizBatch, generateFlashcards, generateStudyRoadmap, and generateQuizPerformanceReview inject active language with zero PT leakage',
      () async {
        final prevProvider = GeminiService.provider;
        final prevKey = GeminiService.apiKey;
        final prevModel = GeminiService.model;
        final capturedBodies = <String>[];
        HttpOverrides.global = _CapturingHttpOverrides(capturedBodies);
        addTearDown(() {
          GeminiService.provider = prevProvider;
          GeminiService.apiKey = prevKey;
          GeminiService.model = prevModel;
          MockHttpOverrides.install();
        });

        GeminiService.provider = 'openai';
        GeminiService.apiKey = 'test-openai-key';
        GeminiService.model = 'gpt-4o-mini';

        for (final entry in {'en': 'English', 'de': 'German'}.entries) {
          await NoesisLocaleService.setLanguage(entry.key);

          // 1. generateQuizBatch
          capturedBodies.clear();
          MockHttpOverrides.customResponseBody = jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode([
                    {
                      'discipline': 'Networks',
                      'supporting_text': '',
                      'source_citation': '',
                      'question': 'What is TCP?',
                      'code_snippet': '',
                      'options': ['Protocol', 'Cable', 'Switch', 'Frame'],
                      'correct_index': 0,
                      'explanation': 'TCP is a transport protocol.',
                      'rag_sources': ['Networks'],
                    },
                  ]),
                },
              },
            ],
          });
          await GeminiService.generateQuizBatch(
            subject: 'Networks',
            topic: 'TCP',
            batchCount: 1,
            totalTarget: 1,
            startNumber: 1,
            batchIndex: 0,
            difficulty: 'Medium',
          );
          expect(capturedBodies, isNotEmpty);
          for (final body in capturedBodies) {
            expect(body, contains(entry.value));
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(body),
              isFalse,
              reason:
                  'generateQuizBatch outbound body leaked PT in ${entry.key}: $body',
            );
          }

          // 2. generateFlashcards
          capturedBodies.clear();
          MockHttpOverrides.customResponseBody = jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode([
                    {
                      'front': 'SYN-ACK',
                      'back': 'Handshake step 2',
                      'tags': ['TCP'],
                    },
                  ]),
                },
              },
            ],
          });
          await GeminiService.generateFlashcards(
            subject: 'Networks',
            topic: 'TCP',
            count: 1,
          );
          expect(capturedBodies, isNotEmpty);
          for (final body in capturedBodies) {
            expect(body, contains(entry.value));
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(body),
              isFalse,
              reason:
                  'generateFlashcards outbound body leaked PT in ${entry.key}: $body',
            );
          }

          // 3. generateStudyRoadmap
          capturedBodies.clear();
          MockHttpOverrides.customResponseBody = jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode([
                    {
                      'title': 'Networks Path',
                      'steps': [
                        {
                          'title': 'Step 1',
                          'description': 'Basics',
                          'estimatedHours': 4,
                        },
                      ],
                    },
                  ]),
                },
              },
            ],
          });
          await GeminiService.generateStudyRoadmap(
            goal: 'Learn TCP',
            subject: 'Networks',
          );
          expect(capturedBodies, isNotEmpty);
          for (final body in capturedBodies) {
            expect(body, contains(entry.value));
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(body),
              isFalse,
              reason:
                  'generateStudyRoadmap outbound body leaked PT in ${entry.key}: $body',
            );
          }

          // 4. generateQuizPerformanceReview
          capturedBodies.clear();
          MockHttpOverrides.customResponseBody = jsonEncode({
            'choices': [
              {
                'message': {'content': '### Review\nGood effort.'},
              },
            ],
          });
          await GeminiService.generateQuizPerformanceReview(
            subject: 'Networks',
            topic: 'TCP',
            questions: [
              {
                'question': 'What is TCP?',
                'options': ['Protocol', 'Cable'],
                'correct_index': 0,
                'discipline': 'Networks',
              },
            ],
            userAnswers: const {0: 1},
            elapsedSeconds: 90,
          );
          expect(capturedBodies, isNotEmpty);
          for (final body in capturedBodies) {
            expect(body, contains(entry.value));
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(body),
              isFalse,
              reason:
                  'generateQuizPerformanceReview outbound body leaked PT in ${entry.key}: $body',
            );
          }
        }
      },
    );

    test(
      'F14-T2: GeminiService autonomous offline fallbacks localize cleanly across en, de, jp, and ar when API key is missing and goal/subject are empty',
      () async {
        final prevProvider = GeminiService.provider;
        final prevKey = GeminiService.apiKey;
        addTearDown(() {
          GeminiService.provider = prevProvider;
          GeminiService.apiKey = prevKey;
        });

        GeminiService.provider = 'google';
        GeminiService.apiKey = null;

        for (final code in const ['en', 'de', 'jp', 'ar']) {
          await NoesisLocaleService.setLanguage(code);

          expect(
            await GeminiService.formatStudyNote(rawText: '   '),
            equals('   '),
          );

          final roadmap = await GeminiService.generateStudyRoadmap(
            goal: '',
            subject: '',
          );
          final roadmapCombined =
              '${roadmap.title} ${roadmap.steps.map((s) => '${s.title} ${s.description}').join(' ')}';
          expect(roadmapCombined.trim(), isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(roadmapCombined),
            isFalse,
            reason: 'Offline roadmap leaked PT in $code',
          );

          final quiz = await GeminiService.generateQuizBatch(
            subject: 'Algebra',
            topic: 'Matrices',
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

          final flashcards = await GeminiService.generateFlashcards(
            subject: 'Algebra',
            topic: 'Matrices',
            count: 2,
          );
          expect(flashcards, isNotEmpty);
          expect(
            LocalizationTestHelpers.containsPortugueseLeakage(
              jsonEncode(flashcards),
            ),
            isFalse,
            reason: 'Offline flashcards leaked PT in $code',
          );
        }
      },
    );

    test(
      'F14-T3: NoesisAgentTools.googleRestFunctionDeclarations (20 tools) preserve non-empty localized descriptions and valid schema parameters across en, es, fr, de, jp, ar',
      () async {
        await NoesisLocaleService.setLanguage('en');
        final canonicalNames = NoesisAgentTools.googleRestFunctionDeclarations
            .map((d) => d['name'] as String)
            .toSet();
        expect(canonicalNames, hasLength(20));

        for (final code in const ['en', 'fr', 'de', 'jp', 'ar']) {
          await NoesisLocaleService.setLanguage(code);
          final declarations = NoesisAgentTools.googleRestFunctionDeclarations;
          expect(declarations, hasLength(20));
          for (final decl in declarations) {
            final name = (decl['name'] ?? '').toString().trim();
            final desc = (decl['description'] ?? '').toString().trim();
            expect(name, isNotEmpty);
            expect(desc, isNotEmpty);
            expect(decl['parameters'], isA<Map>());
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(desc),
              isFalse,
              reason: 'Tool $name leaked PT in $code: $desc',
            );
          }
        }

        await NoesisLocaleService.setLanguage('es');
        final esDeclarations = NoesisAgentTools.googleRestFunctionDeclarations;
        expect(
          esDeclarations.map((d) => d['name'] as String).toSet(),
          equals(canonicalNames),
        );
        expect(
          jsonEncode(esDeclarations),
          isNot(contains('Lê e revisa itens reais da conta')),
        );
      },
    );

    test(
      'F14-T4: NoesisAgentTools.parseNaturalDateTime handles boundary inputs (empty, noon/midnight, 12am/12pm, multilingual day-after-tomorrow)',
      () {
        final now = DateTime(2026, 11, 27, 9, 0);

        final emptyParsed = NoesisAgentTools.parseNaturalDateTime('', now: now);
        expect(emptyParsed, equals(DateTime(2026, 11, 27, 14, 0)));

        final noonParsed = NoesisAgentTools.parseNaturalDateTime(
          'noon',
          now: now,
        );
        expect(noonParsed.hour, equals(12));
        expect(noonParsed.minute, equals(0));

        final midnightParsed = NoesisAgentTools.parseNaturalDateTime(
          'midnight',
          now: now,
        );
        expect(midnightParsed.hour, equals(0));
        expect(midnightParsed.minute, equals(0));

        expect(
          NoesisAgentTools.parseNaturalDateTime(
            'tomorrow at 12am',
            now: now,
          ),
          equals(DateTime(2026, 11, 28, 0, 0)),
        );
        expect(
          NoesisAgentTools.parseNaturalDateTime(
            'tomorrow at 12pm',
            now: now,
          ),
          equals(DateTime(2026, 11, 28, 12, 0)),
        );
        expect(
          NoesisAgentTools.parseNaturalDateTime(
            'day after tomorrow at 09:45',
            now: now,
          ),
          equals(DateTime(2026, 11, 29, 9, 45)),
        );
        expect(
          NoesisAgentTools.parseNaturalDateTime(
            'pasado mañana a las 8pm',
            now: now,
          ),
          equals(DateTime(2026, 11, 29, 20, 0)),
        );
        expect(
          NoesisAgentTools.parseNaturalDateTime('demain 14h30', now: now),
          equals(DateTime(2026, 11, 28, 14, 30)),
        );
      },
    );

    test(
      'F14-T5: NoesisAgentTools.buildCalendarRecommendations and NoesisAttachment.iconLabel handle all 7 attachment kinds and late-night / empty-calendar boundaries across locales',
      () async {
        const kinds = <String>[
          'file',
          'quiz',
          'notebook',
          'flashcard_deck',
          'roadmap',
          'study_log',
          'calendar',
          'unknown',
        ];
        final lateNow = DateTime(2026, 11, 27, 23, 30);

        for (final code in const ['de', 'ar']) {
          await NoesisLocaleService.setLanguage(code);

          for (final kind in kinds) {
            final att = NoesisAttachment(
              id: 'att-$kind',
              kind: kind,
              title: 'Title',
              subtitle: 'Sub',
              content: 'Body',
            );
            expect(att.iconLabel.trim(), isNotEmpty);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(att.iconLabel),
              isFalse,
              reason: 'Attachment $kind iconLabel leaked PT in $code',
            );
          }

          final recs = await NoesisAgentTools.buildCalendarRecommendations(
            calendarEvents: const [],
            now: lateNow,
          );
          expect(recs, isNotEmpty);
          for (final r in recs) {
            expect(r.startTime.isAfter(lateNow), isTrue);
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(
                '${r.message} ${r.eventTitle} ${r.eventDescription}',
              ),
              isFalse,
              reason: 'Recommendation ${r.id} leaked PT in $code',
            );
          }
        }
      },
    );
  });
}
