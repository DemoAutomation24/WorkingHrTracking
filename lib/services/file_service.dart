import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Android's Storage Access Framework: the user chooses Downloads, Documents,
/// an SD card, etc. No storage or internet permission is needed.
class FileService {
  /// Returns false if the user cancelled.
  static Future<bool> saveText(String fileName, String text,
      {required String mimeType, bool bom = false}) async {
    final bytes = Uint8List.fromList([
      if (bom) ...[0xEF, 0xBB, 0xBF], // lets Excel read UTF-8
      ...utf8.encode(text),
    ]);
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Save $fileName',
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );
    return saved != null;
  }

  static Future<bool> saveBytes(String fileName, Uint8List bytes,
      {required String mimeType}) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Save $fileName',
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );
    return saved != null;
  }

  /// Returns null if the user cancelled.
  static Future<String?> pickText() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes());
  }
}
