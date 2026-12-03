import 'dart:io';

final Map<String, String> _testMemoryStore = {};

String _resolveBaseDir() {
  if (Platform.isAndroid) {
    final appRoot = Directory.systemTemp.parent;
    final appFlutter = Directory('${appRoot.path}${Platform.pathSeparator}app_flutter');
    if (appFlutter.existsSync()) {
      return appFlutter.path;
    }
    final filesDir = Directory('${appRoot.path}${Platform.pathSeparator}files');
    if (filesDir.existsSync()) {
      return filesDir.path;
    }
    return appRoot.path;
  }
  if (Platform.isIOS) {
    final appRoot = Directory.systemTemp.parent;
    final docsDir = Directory('${appRoot.path}${Platform.pathSeparator}Documents');
    if (docsDir.existsSync()) {
      return docsDir.path;
    }
    return appRoot.path;
  }
  final appData = Platform.environment['APPDATA'];
  if (appData != null && appData.isNotEmpty) {
    return appData;
  }
  final home = Platform.environment['HOME'];
  if (home != null && home.isNotEmpty && home != '/') {
    return home;
  }
  return Directory.systemTemp.path;
}

File _resolveFile(String key) {
  final baseDir = _resolveBaseDir();
  final dir = Directory('$baseDir${Platform.pathSeparator}noesis');
  if (!dir.existsSync()) {
    dir.createSync(recursive: true);
  }
  final safeKey = key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  return File('${dir.path}${Platform.pathSeparator}$safeKey.json');
}

Future<String?> readSavedExamsRaw(String key) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return _testMemoryStore[key];
  }
  try {
    final file = _resolveFile(key);
    if (!await file.exists()) return null;
    return await file.readAsString();
  } catch (_) {
    return _testMemoryStore[key];
  }
}

Future<void> writeSavedExamsRaw(String key, String value) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    _testMemoryStore[key] = value;
    return;
  }
  try {
    final file = _resolveFile(key);
    await file.writeAsString(value, flush: true);
  } catch (_) {
    _testMemoryStore[key] = value;
  }
}
