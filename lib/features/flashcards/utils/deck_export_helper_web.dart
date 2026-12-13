import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

Future<String?> saveExportedDeckFile({
  required String fileName,
  required Uint8List bytes,
  String? dialogTitle,
}) async {
  final uri = await FilePicker.saveFile(
    dialogTitle: dialogTitle,
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: const ['json'],
    bytes: bytes,
  );
  return uri?.toString() ?? fileName;
}
