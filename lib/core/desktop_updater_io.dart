import 'dart:io';
import 'package:http/http.dart' as http;

bool get isWindowsDesktopUpdaterSupported => Platform.isWindows;

Future<String> downloadWindowsInstaller({
  required String url,
  required String fileName,
  required void Function(double progress) onProgress,
}) async {
  final uri = Uri.parse(url);
  final client = http.Client();
  try {
    final request = http.Request('GET', uri);
    request.headers['User-Agent'] = 'Noesis-Desktop-Updater';
    final response = await client.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('HTTP ${response.statusCode} ao baixar atualização');
    }

    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}$safeName');
    if (await file.exists()) {
      await file.delete();
    }

    final sink = file.openWrite();
    final totalBytes = response.contentLength ?? 0;
    var receivedBytes = 0;

    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    onProgress(1.0);
    return file.path;
  } finally {
    client.close();
  }
}

Future<void> launchInstallerAndExit(String installerPath) async {
  await Process.start(
    installerPath,
    const [
      '/SILENT',
      '/SUPPRESSMSGBOXES',
      '/CLOSEAPPLICATIONS',
      '/NORESTART',
    ],
    mode: ProcessStartMode.detached,
  );
  // Aguarda brevemente para garantir que o processo filho desacoplou antes de encerrar.
  await Future<void>.delayed(const Duration(milliseconds: 350));
  exit(0);
}
