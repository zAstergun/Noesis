import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/audio_service.dart';
import 'package:noesis/core/gemini_service.dart';
import 'package:noesis/core/localization/agent_intent_keywords.dart';
import 'package:noesis/core/localization/natural_date_keywords.dart';
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';
import 'package:noesis/core/noesis_agent_tools.dart';
import 'package:noesis/core/supabase_service.dart';
import 'package:noesis/features/flashcards/models/flashcard_model.dart';
import 'package:noesis/features/flashcards/utils/deck_file_importer.dart';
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
  Future<HttpClientResponse> get done {
    _record();
    return _inner.done;
  }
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

class _GoogleCapturedCall {
  _GoogleCapturedCall({
    required this.method,
    required this.uri,
    required this.isSdk,
    required this.body,
  });

  final String method;
  final Uri uri;
  final bool isSdk;
  final String body;
}

class _GoogleRoutingHttpOverrides extends HttpOverrides {
  _GoogleRoutingHttpOverrides({required this.failSdkCalls});

  bool failSdkCalls;
  String jsonPayloadText = '[]';
  final List<_GoogleCapturedCall> capturedCalls = [];

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _GoogleRoutingHttpClient(this);
}

class _GoogleRoutingHttpClient implements HttpClient {
  _GoogleRoutingHttpClient(this._owner);

  final _GoogleRoutingHttpOverrides _owner;

  @override
  bool autoUncompress = true;
  @override
  Duration? connectionTimeout;
  @override
  Duration idleTimeout = const Duration(seconds: 15);
  @override
  int? maxConnectionsPerHost;
  @override
  String? userAgent;

  @override
  void addCredentials(Uri url, String realm, HttpClientCredentials credentials) {}
  @override
  void addProxyCredentials(String host, int port, String realm, HttpClientCredentials credentials) {}
  @override
  set authenticate(Future<bool> Function(Uri url, String realm, String? account)? f) {}
  @override
  set authenticateProxy(Future<bool> Function(String host, int port, String realm, String? account)? f) {}
  @override
  set badCertificateCallback(bool Function(X509Certificate cert, String host, int port)? cb) {}
  @override
  set findProxy(String Function(Uri url)? f) {}
  @override
  set connectionFactory(Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)? f) {}
  @override
  set keyLog(Function(String line)? callback) {}
  @override
  void close({bool force = false}) {}

  @override
  Future<HttpClientRequest> open(String method, String host, int port, String path) =>
      openUrl(method, Uri(scheme: 'https', host: host, port: port, path: path));

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _GoogleRoutingHttpRequest(_owner, method, url);

  @override
  Future<HttpClientRequest> get(String host, int port, String path) => open('GET', host, port, path);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  Future<HttpClientRequest> post(String host, int port, String path) => open('POST', host, port, path);
  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override
  Future<HttpClientRequest> put(String host, int port, String path) => open('PUT', host, port, path);
  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);
  @override
  Future<HttpClientRequest> delete(String host, int port, String path) => open('DELETE', host, port, path);
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);
  @override
  Future<HttpClientRequest> patch(String host, int port, String path) => open('PATCH', host, port, path);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);
  @override
  Future<HttpClientRequest> head(String host, int port, String path) => open('HEAD', host, port, path);
  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);
}

class _GoogleRoutingHeaders implements HttpHeaders {
  final Map<String, List<String>> _map = {
    'content-type': ['application/json; charset=utf-8'],
  };

  @override
  List<String>? operator [](String name) => _map[name.toLowerCase()];
  @override
  void add(String name, Object value, {bool? preserveHeaderCase}) {
    _map.putIfAbsent(name.toLowerCase(), () => []).add(value.toString());
  }
  @override
  void set(String name, Object value, {bool? preserveHeaderCase}) {
    _map[name.toLowerCase()] = [value.toString()];
  }
  @override
  void remove(String name, Object value) => _map[name.toLowerCase()]?.remove(value.toString());
  @override
  void removeAll(String name) => _map.remove(name.toLowerCase());
  @override
  void forEach(void Function(String name, List<String> values) action) => _map.forEach(action);
  @override
  void noFolding(String name) {}
  @override
  String? value(String name) => _map[name.toLowerCase()]?.firstOrNull;
  @override
  bool chunkedTransferEncoding = false;
  @override
  int contentLength = -1;
  @override
  ContentType? contentType = ContentType.json;
  @override
  DateTime? date;
  @override
  DateTime? expires;
  @override
  String? host = 'generativelanguage.googleapis.com';
  @override
  DateTime? ifModifiedSince;
  @override
  bool persistentConnection = true;
  @override
  int? port;
  @override
  void clear() => _map.clear();
}

class _GoogleRoutingHttpRequest implements HttpClientRequest {
  _GoogleRoutingHttpRequest(this._owner, this.method, this.uri);

  final _GoogleRoutingHttpOverrides _owner;
  @override
  final String method;
  @override
  final Uri uri;
  @override
  final HttpHeaders headers = _GoogleRoutingHeaders();
  final List<int> _bytes = [];

  @override
  bool bufferOutput = true;
  @override
  int contentLength = -1;
  @override
  Encoding encoding = utf8;
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  bool persistentConnection = true;
  @override
  HttpConnectionInfo? get connectionInfo => null;
  @override
  List<Cookie> get cookies => [];

  @override
  void add(List<int> data) => _bytes.addAll(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      _bytes.addAll(chunk);
    }
  }
  @override
  Future<void> flush() async {}
  @override
  void write(Object? obj) => _bytes.addAll(utf8.encode(obj.toString()));
  @override
  void writeAll(Iterable objects, [String separator = '']) => write(objects.join(separator));
  @override
  void writeCharCode(int charCode) => _bytes.add(charCode);
  @override
  void writeln([Object? obj = '']) => write('$obj\n');
  @override
  void abort([Object? exception, StackTrace? stackTrace]) {}

  @override
  Future<HttpClientResponse> get done => close();

  @override
  Future<HttpClientResponse> close() async {
    final bodyStr = utf8.decode(_bytes, allowMalformed: true);
    final isSdk = headers.value('x-goog-api-client') != null;

    if (method.toUpperCase() == 'GET' && uri.path.endsWith('/models')) {
      return _GoogleRoutingHttpResponse(
        200,
        jsonEncode({
          'models': [
            {
              'name': 'models/gemini-2.5-flash',
              'supportedGenerationMethods': ['generateContent'],
            }
          ]
        }),
      );
    }

    if (bodyStr.contains('"maxOutputTokens":5') && bodyStr.contains('"OK"')) {
      return _GoogleRoutingHttpResponse(
        200,
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'OK'}
                ]
              }
            }
          ]
        }),
      );
    }

    _owner.capturedCalls.add(
      _GoogleCapturedCall(
        method: method,
        uri: uri,
        isSdk: isSdk,
        body: bodyStr,
      ),
    );

    if (isSdk && _owner.failSdkCalls) {
      return _GoogleRoutingHttpResponse(
        500,
        jsonEncode({
          'error': {'code': 500, 'message': 'Simulated SDK outage'}
        }),
      );
    }

    return _GoogleRoutingHttpResponse(
      200,
      jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': _owner.jsonPayloadText}
              ]
            }
          }
        ]
      }),
    );
  }
}

class _GoogleRoutingHttpResponse extends Stream<List<int>> implements HttpClientResponse {
  _GoogleRoutingHttpResponse(this.statusCode, this._body);

  @override
  final int statusCode;
  final String _body;

  @override
  int get contentLength => utf8.encode(_body).length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  final HttpHeaders headers = _GoogleRoutingHeaders();
  @override
  final List<Cookie> cookies = [];
  @override
  String get reasonPhrase => statusCode == 200 ? 'OK' : 'Error';
  @override
  X509Certificate? get certificate => null;
  @override
  HttpConnectionInfo? get connectionInfo => null;
  @override
  bool get isRedirect => false;
  @override
  bool get persistentConnection => false;
  @override
  final List<RedirectInfo> redirects = const [];

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream.value(utf8.encode(_body)).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  Future<HttpClientResponse> redirect([String? method, Uri? url, bool? followLoops]) async => this;
  @override
  Future<Socket> detachSocket() => throw UnsupportedError('detachSocket not supported');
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

      // M_FIX_1 Iteration 2 regressions: Italian c'è, Vietnamese without đ/ơ/ư, French guard
      expect(AudioService.detectLanguage("Non c'è problema, grazie"), equals('it-IT'));
      expect(AudioService.detectLanguage("Non c'è male"), equals('it-IT'));
      expect(AudioService.detectLanguage('Tôi tên là Minh'), equals('vi-VN'));
      expect(AudioService.detectLanguage('Xin chào, tôi là sinh viên'), equals('vi-VN'));
      expect(
        AudioService.detectLanguage("C'est là, voilà, déjà la sécurité, merci beaucoup"),
        equals('fr-FR'),
      );
      expect(
        AudioService.detectLanguage("Bonjour, comment allez-vous aujourd'hui?"),
        equals('fr-FR'),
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
        expect(capturedBodies.first, isNot(contains('Intermediário')));
      }
    });

    test('Google provider passes localized systemInstruction in SDK branch and _executeGoogleRest fallback', () async {
      final prevProvider = GeminiService.provider;
      final prevKey = GeminiService.apiKey;
      final prevModel = GeminiService.model;
      final prevOps = List<String>.from(GeminiService.operationalGoogleModels);

      final router = _GoogleRoutingHttpOverrides(failSdkCalls: false);
      HttpOverrides.global = router;
      addTearDown(() {
        GeminiService.provider = prevProvider;
        GeminiService.apiKey = prevKey;
        GeminiService.model = prevModel;
        GeminiService.operationalGoogleModels = prevOps;
        MockHttpOverrides.install();
      });

      GeminiService.provider = 'google';
      GeminiService.apiKey = 'test-google-key';
      GeminiService.model = 'gemini-2.5-flash';
      GeminiService.operationalGoogleModels = ['gemini-2.5-flash'];

      final sampleCards = List.generate(
        25,
        (i) => Flashcard(id: 'gc$i', front: 'Concept $i', back: 'Explanation $i'),
      );

      for (final failSdk in [false, true]) {
        router.failSdkCalls = failSdk;
        for (final entry in {'en': 'English', 'jp': 'Japanese', 'ar': 'Arabic'}.entries) {
          await NoesisLocaleService.setLanguage(entry.key);

          // 1. generateQuiz
          router.capturedCalls.clear();
          router.jsonPayloadText = jsonEncode([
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
          ]);
          await GeminiService.generateQuiz(
            subject: 'Mathematics',
            topic: 'Arithmetic',
            numberOfQuestions: 1,
          );
          final quizCalls = router.capturedCalls.where((c) => c.isSdk != failSdk).toList();
          expect(quizCalls, isNotEmpty, reason: 'quiz failSdk=$failSdk lang=${entry.key}');
          final quizDecoded = jsonDecode(quizCalls.first.body) as Map<String, dynamic>;
          final quizText = failSdk
              ? (quizDecoded['contents'] as List).first['parts'][0]['text'].toString()
              : (quizDecoded['systemInstruction']['parts'] as List).first['text'].toString();
          expect(quizText, contains(entry.value));
          expect(quizText, isNot(contains('Retorne estritamente')));
          expect(quizCalls.first.body, isNot(contains('médio/avançado')));

          // 2. generateFlashcards
          router.capturedCalls.clear();
          router.jsonPayloadText = jsonEncode([
            {'front': 'Q1', 'back': 'A1', 'tags': ['Math']}
          ]);
          await GeminiService.generateFlashcards(
            subject: 'Mathematics',
            topic: 'Algebra',
            count: 1,
          );
          final fcCalls = router.capturedCalls.where((c) => c.isSdk != failSdk).toList();
          expect(fcCalls, isNotEmpty, reason: 'flashcards failSdk=$failSdk lang=${entry.key}');
          final fcDecoded = jsonDecode(fcCalls.first.body) as Map<String, dynamic>;
          final fcText = failSdk
              ? (fcDecoded['contents'] as List).first['parts'][0]['text'].toString()
              : (fcDecoded['systemInstruction']['parts'] as List).first['text'].toString();
          expect(fcText, contains(entry.value));
          expect(fcText, isNot(contains('Retorne estritamente')));
          expect(fcCalls.first.body, isNot(contains('Médio / Prático')));

          // 3. splitFlashcardsIntoDecks
          router.capturedCalls.clear();
          router.jsonPayloadText = jsonEncode([
            {
              'title': 'Split 1',
              'subject': 'Mathematics',
              'description': 'Part 1',
              'color_hex': '7C6CF0',
              'card_indices': List.generate(25, (i) => i),
            }
          ]);
          await GeminiService.splitFlashcardsIntoDecks(
            cards: sampleCards,
            baseTitle: 'Algebra Deck',
            baseSubject: 'Mathematics',
          );
          final splitCalls = router.capturedCalls.where((c) => c.isSdk != failSdk).toList();
          expect(splitCalls, isNotEmpty, reason: 'split failSdk=$failSdk lang=${entry.key}');
          final splitDecoded = jsonDecode(splitCalls.first.body) as Map<String, dynamic>;
          final splitText = failSdk
              ? (splitDecoded['contents'] as List).first['parts'][0]['text'].toString()
              : (splitDecoded['systemInstruction']['parts'] as List).first['text'].toString();
          expect(splitText, contains(entry.value));
          expect(splitText, isNot(contains('Retorne estritamente')));

          // 4. generateStudyRoadmap
          router.capturedCalls.clear();
          router.jsonPayloadText = jsonEncode([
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
          ]);
          await GeminiService.generateStudyRoadmap(
            goal: 'Master Linear Algebra',
            subject: 'Mathematics',
          );
          final rmCalls = router.capturedCalls.where((c) => c.isSdk != failSdk).toList();
          expect(rmCalls, isNotEmpty, reason: 'roadmap failSdk=$failSdk lang=${entry.key}');
          final rmDecoded = jsonDecode(rmCalls.first.body) as Map<String, dynamic>;
          final rmText = failSdk
              ? (rmDecoded['contents'] as List).first['parts'][0]['text'].toString()
              : (rmDecoded['systemInstruction']['parts'] as List).first['text'].toString();
          expect(rmText, contains(entry.value));
          expect(rmText, isNot(contains('Retorne estritamente')));
          expect(rmCalls.first.body, isNot(contains('Intermediário')));
        }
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
        expect(NaturalDateKeywords.matchesAny(neutral, NaturalDateKeywords.tomorrowTokens), isFalse);
        expect(NaturalDateKeywords.matchesAny(neutral, NaturalDateKeywords.todayTokens), isFalse);
        expect(AgentIntentKeywords.matchesAny(neutral, AgentIntentKeywords.deleteTriggers), isFalse);
      }

      // M_FIX_1 Iteration 2 boundary & precedence regressions for parseNaturalDateTime
      final ptLeadingBoundary = NoesisAgentTools.parseNaturalDateTime(
        'agendar simulado com 10 questões às 18',
        now: base,
      );
      expect(ptLeadingBoundary.hour, equals(18));

      final ptNotasBoundary = NoesisAgentTools.parseNaturalDateTime(
        'revisar notas 5 e 6 amanhã',
        now: base,
      );
      expect(ptNotasBoundary.day, equals(26));
      expect(ptNotasBoundary.hour, equals(14));

      for (final phrase in [
        'review format 10 today',
        'study cat 5 today',
        'clean room 10 today',
        'check datum 5 today',
      ]) {
        final parsed = NoesisAgentTools.parseNaturalDateTime(phrase, now: base);
        expect(parsed.day, equals(25), reason: phrase);
        expect(parsed.hour, equals(14), reason: phrase);
      }

      final deNachmittag15 = NoesisAgentTools.parseNaturalDateTime(
        'morgen nachmittag um 15 uhr',
        now: base,
      );
      expect(deNachmittag15.day, equals(26));
      expect(deNachmittag15.hour, equals(15));

      final deNachmittag3 = NoesisAgentTools.parseNaturalDateTime(
        'morgen nachmittag um 3 uhr',
        now: base,
      );
      expect(deNachmittag3.day, equals(26));
      expect(deNachmittag3.hour, equals(15));

      final nlMorgenmiddag = NoesisAgentTools.parseNaturalDateTime(
        'morgenmiddag om 15 uur',
        now: base,
      );
      expect(nlMorgenmiddag.day, equals(26));
      expect(nlMorgenmiddag.hour, equals(15));

      final nlVanmiddag = NoesisAgentTools.parseNaturalDateTime(
        'vanmiddag om 16 uur',
        now: base,
      );
      expect(nlVanmiddag.day, equals(25));
      expect(nlVanmiddag.hour, equals(16));

      final enAfternoon = NoesisAgentTools.parseNaturalDateTime(
        'tomorrow afternoon at 3pm',
        now: base,
      );
      expect(enAfternoon.day, equals(26));
      expect(enAfternoon.hour, equals(15));

      final idSoreTrap = NoesisAgentTools.parseNaturalDateTime(
        'besok jam 9 dengan professore',
        now: base,
      );
      expect(idSoreTrap.day, equals(26));
      expect(idSoreTrap.hour, equals(9));

      final ptBlusaTrap = NoesisAgentTools.parseNaturalDateTime(
        'comprar blusa amanhã',
        now: base,
      );
      expect(ptBlusaTrap.day, equals(26));
    });

    test('AgentIntentKeywords & offline agent routing avoid substring collisions while preserving multilingual triggers', () async {
      // Negative collision cases
      expect(AgentIntentKeywords.matchesAny('qual minha meta agora?', AgentIntentKeywords.goalTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('qual minha meta agora?', AgentIntentKeywords.hourTrigger), isFalse);
      expect(AgentIntentKeywords.matchesAny('objetivo de melhorar em redes', AgentIntentKeywords.goalTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('objetivo de melhorar em redes', AgentIntentKeywords.hourTrigger), isFalse);
      expect(AgentIntentKeywords.matchesAny('metadata oracle storage', AgentIntentKeywords.goalTrigger), isFalse);
      expect(AgentIntentKeywords.matchesAny('metadata oracle storage', AgentIntentKeywords.hourTrigger), isFalse);
      expect(AgentIntentKeywords.matchesAny('estudei às 11h', AgentIntentKeywords.durationOneHour), isFalse);
      expect(AgentIntentKeywords.matchesAny('estudei às 12h', AgentIntentKeywords.durationTwoHours), isFalse);
      expect(AgentIntentKeywords.matchesAny('resumo de criptografia no caderno', AgentIntentKeywords.createNotebookVerbs), isFalse);
      expect(AgentIntentKeywords.matchesAny('latest contest results', AgentIntentKeywords.quizTokens), isFalse);
      expect(AgentIntentKeywords.matchesAny('leitura de arquitetura', AgentIntentKeywords.lawSubjectMarkers), isFalse);
      expect(AgentIntentKeywords.matchesAny('discrete math', AgentIntentKeywords.networkTokens), isFalse);
      expect(AgentIntentKeywords.matchesAny('example review', AgentIntentKeywords.examWords), isFalse);

      // Positive multilingual cases
      expect(AgentIntentKeywords.matchesAny('defina meta de 30 horas', AgentIntentKeywords.goalTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('defina meta de 30 horas', AgentIntentKeywords.hourTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('crie um caderno de redes', AgentIntentKeywords.notebookTokens), isTrue);
      expect(AgentIntentKeywords.matchesAny('crie um caderno de redes', AgentIntentKeywords.createNotebookVerbs), isTrue);
      expect(AgentIntentKeywords.matchesAny('create a test on networks', AgentIntentKeywords.quizTokens), isTrue);
      expect(AgentIntentKeywords.matchesAny('create a test on networks', AgentIntentKeywords.networkTokens), isTrue);
      expect(AgentIntentKeywords.matchesAny('estudei 1h de criptografia', AgentIntentKeywords.logStudyTriggers), isTrue);
      expect(AgentIntentKeywords.matchesAny('estudei 1h de criptografia', AgentIntentKeywords.durationOneHour), isTrue);
      expect(AgentIntentKeywords.matchesAny('estudei 2h de redes', AgentIntentKeywords.logStudyTriggers), isTrue);
      expect(AgentIntentKeywords.matchesAny('estudei 2h de redes', AgentIntentKeywords.durationTwoHours), isTrue);
      expect(AgentIntentKeywords.matchesAny('estudei 2h de redes', AgentIntentKeywords.networkTokens), isTrue);
      expect(AgentIntentKeywords.matchesAny('direito constitucional e leis', AgentIntentKeywords.lawSubjectMarkers), isTrue);

      // CJK/Hangul unspaced sentences still match cleanly
      expect(AgentIntentKeywords.matchesAny('每周目标30小时', AgentIntentKeywords.goalTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('每周目标30小时', AgentIntentKeywords.hourTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('目標を30時間にする', AgentIntentKeywords.goalTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('目標を30時間にする', AgentIntentKeywords.hourTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('목표를 30시간으로', AgentIntentKeywords.goalTrigger), isTrue);
      expect(AgentIntentKeywords.matchesAny('목표를 30시간으로', AgentIntentKeywords.hourTrigger), isTrue);

      // DeckFileImporter word-bounded subject inference does not misclassify 'leitura' as Direito
      final parsedReading = DeckFileImporter.parse('leitura.txt', utf8.encode('Reading notes on software engineering'));
      expect(parsedReading.suggestedSubject, isNot(equals(NoesisL10n.tr('Direito'))));

      // End-to-end offline agent fallback routing guard: "qual minha meta agora?" must NOT trigger set_weekly_goal
      final prevProvider = GeminiService.provider;
      final prevKey = GeminiService.apiKey;
      addTearDown(() {
        GeminiService.provider = prevProvider;
        GeminiService.apiKey = prevKey;
        MockHttpOverrides.install();
      });
      GeminiService.provider = 'openai';
      GeminiService.apiKey = 'test-key';
      MockHttpOverrides.customStatusCode = 500;
      MockHttpOverrides.customResponseBody = '{"error":"offline"}';

      await GeminiService.executeAgentChat(
        userMessage: 'qual minha meta agora?',
        history: const [],
      );
      expect(
        GeminiService.lastExecutedActions.any((a) => a.name == 'set_weekly_goal'),
        isFalse,
      );

      await GeminiService.executeAgentChat(
        userMessage: 'defina meta de 30 horas',
        history: const [],
      );
      expect(
        GeminiService.lastExecutedActions.any(
          (a) => a.name == 'set_weekly_goal' && a.parameters['hours'] == 30,
        ),
        isTrue,
      );
    });
  });
}
