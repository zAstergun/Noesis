import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

Future<String?> saveExportedDeckFile({
  required String fileName,
  required Uint8List bytes,
  String? dialogTitle,
}) async {
  final isMobile = Platform.isAndroid || Platform.isIOS;
  final uri = await FilePicker.saveFile(
    dialogTitle: dialogTitle,
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: const ['json'],
    bytes: bytes,
  );
  if (uri == null) return null;
  final rawPath = uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
  if (rawPath.trim().isEmpty) return null;
  if (!isMobile) {
    final finalPath = rawPath.toLowerCase().endsWith('.json') ? rawPath : '$rawPath.json';
    await File(finalPath).writeAsBytes(bytes, flush: true);
    return finalPath;
  }
  return rawPath;
}
