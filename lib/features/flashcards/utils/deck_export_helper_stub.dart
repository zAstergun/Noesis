import 'dart:typed_data';

Future<String?> saveExportedDeckFile({
  required String fileName,
  required Uint8List bytes,
  String? dialogTitle,
}) async {
  throw UnsupportedError('Exportação não suportada nesta plataforma.');
}
