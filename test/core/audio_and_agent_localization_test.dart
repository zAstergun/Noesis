import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/audio_service.dart';
import 'package:noesis/core/gemini_service.dart';
import 'package:noesis/core/localization/agent_intent_keywords.dart';
import 'package:noesis/core/localization/natural_date_keywords.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/noesis_agent_tools.dart';
import 'package:noesis/core/supabase_service.dart';
import 'package:noesis/features/flashcards/models/flashcard_model.dart';
import 'package:noesis/features/notebooks/models/notebook_model.dart';
import 'package:noesis/features/quizzes/data/saved_exams_repository.dart';
import 'package:noesis/features/study_groups/data/study_groups_service.dart';

import '../e2e/harness/mock_http_overrides.dart';
import '../e2e/harness/test_app_harness.dart';

class _RecordingHttpOverrides extends HttpOverrides {
  _RecordingHttpOverrides(this.capturedBodies);

  final List<String> capturedBodies;
  final HttpOverrides _delegate = MockHttpOverrides();

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _RecordingHttpClient(
      _delegate.createHttpClient(context),
      capturedBodies,
    );
  }
}

class _RecordingHttpClient implements HttpClient {
  _RecordingHttpClient(this._inner, this.capturedBodies);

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
  void addProxyCredentials(String host, int port, String realm, HttpClientCredentials credentials) =>
      _inner.addProxyCredentials(host, port, realm, credentials);
  @override
  set authenticate(Future<bool> Function(Uri url, String realm, String? account)? f) =>
      _inner.authenticate = f;
  @override
  set authenticateProxy(
          Future<bool> Function(String host, int port, String realm, String? account)? f) =>
      _inner.authenticateProxy = f;
  @override
  set badCertificateCallback(bool Function(X509Certificate cert, String host, int port)? cb) =>
      _inner.badCertificateCallback = cb;
  @override
  set findProxy(String Function(Uri url)? f) => _inner.findProxy = f;
  @override
  set connectionFactory(
          Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)? f) =>
      _inner.connectionFactory = f;
  @override
  set keyLog(Function(String line)? callback) => _inner.keyLog = callback;
  @override
  void close({bool force = false}) => _inner.close(force: force);

  @override
  Future<HttpClientRequest> open(String method, String host, int port, String path) =>
      openUrl(method, Uri(scheme: 'http', host: host, port: port, path: path));

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    final req = await _inner.openUrl(method, url);
    return _RecordingHttpClientRequest(req, capturedBodies);
  }

  @override
  Future<HttpClientRequest> get(String host, int port, String path) => open('GET', host, port, path);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      open('POST', host, port, path);
  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override
  Future<HttpClientRequest> put(String host, int port, String path) => open('PUT', host, port, path);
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

class _RecordingHttpClientRequest implements HttpClientRequest {
  _RecordingHttpClientRequest(this._inner, this.capturedBodies);

  final HttpClientRequest _inner;
  final List<String> capturedBodies;
  final List<int> _bytes = [];
  bool _flushed = false;

  void _record() {
    if (_flushed) return;
    _flushed = true;
    capturedBodies.add(utf8.decode(_bytes, allowMalformed: true));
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
    _bytes.addAll(data);
    _inner.add(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) => _inner.addError(error, stackTrace);

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    final chunks = <int>[];
    await for (final c in stream) {
      chunks.addAll(c);
    }
    _bytes.addAll(chunks);
    await _inner.addStream(Stream.value(chunks));
  }

  @override
  Future<HttpClientResponse> close() {
    _record();
    return _inner.close();
  }

  @override
  Future<HttpClientResponse> get done => _inner.done;
  @override
  Future<void> flush() => _inner.flush();
  @override
  void write(Object? obj) {
    _bytes.addAll(utf8.encode(obj.toString()));
    _inner.write(obj);
  }

  @override
  void writeAll(Iterable objects, [String separator = '']) {
    _bytes.addAll(utf8.encode(objects.join(separator)));
    _inner.writeAll(objects, separator);
  }

  @override
  void writeCharCode(int charCode) {
    _bytes.add(charCode);
    _inner.writeCharCode(charCode);
  }

  @override
  void writeln([Object? obj = '']) {
    _bytes.addAll(utf8.encode('$obj\n'));
    _inner.writeln(obj);
  }

  @override
  void abort([Object? exception, StackTrace? stackTrace]) => _inner.abort(exception, stackTrace);
}

void main() {
  setUpAll(() async {
    await TestAppHarness.setUpTestEnvironment();
  });

  tearDown(() async {
    MockHttpOverrides.reset();
    await NoesisLocaleService.setLanguage('br');
  });

  group('AudioService 15-language detection', () {
    test('detectLanguage returns valid vi-VN (never vn-VN) plus it-IT, nl-NL, id-ID, and active fallback', () async {
      expect(
        AudioService.detectLanguage('Học từ vựng và ngữ pháp tiếng Việt mỗi ngày'),
        equals('vi-VN'),
      );
      expect(
        AudioService.detectLanguage('Buongiorno, questo studio della crittografia è molto chiaro così'),
        equals('it-IT'),
      );
      expect(
        AudioService.detectLanguage('Goedemorgen, deze studie over beveiliging en netwerkgegevens is belangrijk'),
        equals('nl-NL'),
      );
      expect(
        AudioService.detectLanguage('Selamat pagi, belajar keamanan jaringan dan enkripsi untuk sistem ini'),
        equals('id-ID'),
      );

      // Neutral numeric string falls back to active locale
      await NoesisLocaleService.setLanguage('pt');
      expect(AudioService.detectLanguage('123456'), equals('pt-PT'));
      expect(
        AudioService.detectLanguage('A segurança de rede utiliza criptografia'),
        equals('pt-PT'),
      );
      await NoesisLocaleService.setLanguage('br');
      expect(
        AudioService.detectLanguage('A segurança de rede utiliza criptografia'),
        equals('pt-BR'),
      );
    });
  });

  group('GeminiService systemInstruction & difficulty localization', () {
    test('generateQuizBatch, generateFlashcards, splitFlashcardsIntoDecks, and generateStudyRoadmap inject active language and emit zero Portuguese leaks', () async {
      final prevProvider = GeminiService.provider;
      final prevKey = GeminiService.apiKey;
      final prevModel = GeminiService.model;
      final capturedBodies = <String>[];
      HttpOverrides.global = _RecordingHttpOverrides(capturedBodies);
      addTearDown(() {
        GeminiService.provider = prevProvider;
        GeminiService.apiKey = prevKey;
        GeminiService.model = prevModel;
        MockHttpOverrides.install();
      });

      GeminiService.provider = 'openai';
      GeminiService.apiKey = 'test-openai-key';
      GeminiService.model = 'gpt-4o-mini';

      final sampleCards = List.generate(
        25,
        (i) => Flashcard(id: 'c$i', front: 'Concept $i', back: 'Explanation $i'),
      );

      for (final entry in {'en': 'English', 'jp': 'Japanese', 'ar': 'Arabic'}.entries) {
        await NoesisLocaleService.setLanguage(entry.key);

        // 1. generateQuiz (exercises default difficulty 'médio/avançado' -> localized + systemInstruction)
        MockHttpOverrides.customResponseBody = jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {
                    'discipline': 'Math',
                    'supporting_text': '',
                    'source_citation': '',
                    'question': '2 + 2 = ?',
                    'code_snippet': '',
                    'options': ['3', '4', '5', '6'],
                    'correct_index': 1,
                    'explanation': '4.',
                    'rag_sources': ['Math'],
                  }
                ]),
              }
            }
          ]
        });
        capturedBodies.clear();
        await GeminiService.generateQuiz(
          subject: 'Mathematics',
          topic: 'Arithmetic',
          numberOfQuestions: 1,
        );
        expect(capturedBodies, isNotEmpty);
        final quizPayload = jsonDecode(capturedBodies.first) as Map<String, dynamic>;
        final quizSysMsg = (quizPayload['messages'] as List).first['content'].toString();
        expect(quizSysMsg, contains(entry.value));
        expect(quizSysMsg, isNot(contains('Retorne estritamente')));
        expect(capturedBodies.first, isNot(contains('médio/avançado')));

        // 2. generateFlashcards (exercises default difficulty 'Médio / Prático' -> localized + systemInstruction)
        MockHttpOverrides.customResponseBody = jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {'front': 'Q1', 'back': 'A1', 'tags': ['Math']}
                ]),
              }
            }
          ]
        });
        capturedBodies.clear();
        await GeminiService.generateFlashcards(
          subject: 'Mathematics',
          topic: 'Algebra',
          count: 1,
        );
        expect(capturedBodies, isNotEmpty);
        final fcPayload = jsonDecode(capturedBodies.first) as Map<String, dynamic>;
        final fcSysMsg = (fcPayload['messages'] as List).first['content'].toString();
        expect(fcSysMsg, contains(entry.value));
        expect(fcSysMsg, isNot(contains('Retorne estritamente')));
        expect(capturedBodies.first, isNot(contains('Médio / Prático')));

        // 3. splitFlashcardsIntoDecks (exercises systemInstruction + fallbackPartTitle when title is null)
        MockHttpOverrides.customResponseBody = jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {
                    'title': null,
                    'subject': 'Mathematics',
                    'description': 'Part 1',
                    'color_hex': '7C6CF0',
                    'card_indices': List.generate(25, (i) => i),
                  }
                ]),
              }
            }
          ]
        });
        capturedBodies.clear();
        final splitDecks = await GeminiService.splitFlashcardsIntoDecks(
          cards: sampleCards,
          baseTitle: 'Algebra Deck',
          baseSubject: 'Mathematics',
        );
        expect(capturedBodies, isNotEmpty);
        final splitPayload = jsonDecode(capturedBodies.first) as Map<String, dynamic>;
        final splitSysMsg = (splitPayload['messages'] as List).first['content'].toString();
        expect(splitSysMsg, contains(entry.value));
        expect(splitSysMsg, isNot(contains('Retorne estritamente')));
        expect(splitDecks.first.title, isNot(contains('Parte')));

        // 4. generateStudyRoadmap (exercises roadmap systemInstruction)
        MockHttpOverrides.customResponseBody = jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {
                    'title': 'Linear Algebra Path',
                    'steps': [
                      {
                        'title': 'Step 1',
                        'description': 'Vectors',
                        'estimated_hours': 4,
                        'learning_objectives': ['Learn vectors'],
                        'key_topics': ['Vectors'],
                        'practical_milestone': 'Solve 10 problems',
                        'subtopics': ['Dot product'],
                        'resources': ['Notes'],
                      }
                    ],
                  }
                ]),
              }
            }
          ]
        });
        capturedBodies.clear();
        await GeminiService.generateStudyRoadmap(
          goal: 'Master Linear Algebra',
          subject: 'Mathematics',
        );
        expect(capturedBodies, isNotEmpty);
        final rmPayload = jsonDecode(capturedBodies.first) as Map<String, dynamic>;
        final rmSysMsg = (rmPayload['messages'] as List).first['content'].toString();
        expect(rmSysMsg, contains(entry.value));
        expect(rmSysMsg, isNot(contains('Retorne estritamente')));
      }
    });
  });

  group('Model, Repository & Service default localizations', () {
    test('StudyNote, SavedExamAttempt, SupabaseService, and StudyGroupsService localize default title and difficulty', () async {
      await NoesisLocaleService.setLanguage('en');

      final note = StudyNote.fromMap({});
      expect(note.title, equals('Untitled'));

      final attempt = SavedExamAttempt.fromSupabaseRow({});
      expect(attempt.difficulty, equals('Medium / Practical'));

      final quizRec = await SupabaseService.saveGeneratedQuiz(
        title: 'Test Quiz',
        subject: 'Tech',
        questionsData: const [],
      );
      expect(quizRec['difficulty'], equals('Medium / Practical'));

      final groupsSvc = StudyGroupsService.instance;
      await groupsSvc.resetForTesting();
      addTearDown(() => groupsSvc.resetForTesting());
      final groupRes = await groupsSvc.createGroup(name: 'Test Group', subject: 'Tech');
      expect(groupRes.ok, isTrue);
      final examRes = await groupsSvc.createGroupExam(
        groupId: groupRes.group!.id,
        title: 'Group Mock',
        subject: 'Tech',
        questions: const [
          {
            'question': 'Q1',
            'options': ['A', 'B'],
            'correctIndex': 0,
          }
        ],
      );
      expect(examRes.ok, isTrue);
      expect(examRes.group!.sharedExams.first.data.difficulty, equals('Medium'));

      await NoesisLocaleService.setLanguage('ar');
      expect(StudyNote.fromMap({}).title, isNot('Sem título'));
      expect(SavedExamAttempt.fromSupabaseRow({}).difficulty, isNot('Médio / Prático'));
    });
  });

  group('Multilingual NaturalDateKeywords & AgentIntentKeywords', () {
    test('parseNaturalDateTime resolves dates and times across all script families without false positives', () {
      final base = DateTime(2026, 11, 25, 9, 0); // Wednesday

      // Japanese
      final jpTomorrow = NoesisAgentTools.parseNaturalDateTime('明日 15時30分', now: base);
      expect(jpTomorrow.day, equals(26));
      expect(jpTomorrow.hour, equals(15));
      expect(jpTomorrow.minute, equals(30));

      final jpDayAfter = NoesisAgentTools.parseNaturalDateTime('明後日 10時', now: base);
      expect(jpDayAfter.day, equals(27));
      expect(jpDayAfter.hour, equals(10));

      // Chinese
      final cnTomorrow = NoesisAgentTools.parseNaturalDateTime('明天 14点', now: base);
      expect(cnTomorrow.day, equals(26));
      expect(cnTomorrow.hour, equals(14));

      // Korean
      final krTomorrow = NoesisAgentTools.parseNaturalDateTime('내일 16시', now: base);
      expect(krTomorrow.day, equals(26));
      expect(krTomorrow.hour, equals(16));

      // Vietnamese
      final vnTomorrow = NoesisAgentTools.parseNaturalDateTime('ngày mai lúc 15 giờ', now: base);
      expect(vnTomorrow.day, equals(26));
      expect(vnTomorrow.hour, equals(15));

      // Indonesian
      final idTomorrow = NoesisAgentTools.parseNaturalDateTime('besok jam 10', now: base);
      expect(idTomorrow.day, equals(26));
      expect(idTomorrow.hour, equals(10));

      // Italian & Dutch & German
      final itTomorrow = NoesisAgentTools.parseNaturalDateTime('domani alle 15', now: base);
      expect(itTomorrow.day, equals(26));
      expect(itTomorrow.hour, equals(15));

      final nlTomorrow = NoesisAgentTools.parseNaturalDateTime('morgen om 11', now: base);
      expect(nlTomorrow.day, equals(26));
      expect(nlTomorrow.hour, equals(11));

      final deDayAfter = NoesisAgentTools.parseNaturalDateTime('übermorgen um 9 uhr', now: base);
      expect(deDayAfter.day, equals(27));
      expect(deDayAfter.hour, equals(9));

      // Russian & Arabic
      final ruTomorrow = NoesisAgentTools.parseNaturalDateTime('завтра в 18', now: base);
      expect(ruTomorrow.day, equals(26));
      expect(ruTomorrow.hour, equals(18));

      final arTomorrow = NoesisAgentTools.parseNaturalDateTime('غداً الساعة 14', now: base);
      expect(arTomorrow.day, equals(26));
      expect(arTomorrow.hour, equals(14));

      // Zero false positives on technical terms
      for (final neutral in ['domain model', 'python script', 'modelo de dados']) {
        expect(NaturalDateKeywords.tomorrowTokens.any(neutral.contains), isFalse);
        expect(NaturalDateKeywords.todayTokens.any(neutral.contains), isFalse);
        expect(AgentIntentKeywords.deleteTriggers.any(neutral.contains), isFalse);
      }
    });
  });
}
