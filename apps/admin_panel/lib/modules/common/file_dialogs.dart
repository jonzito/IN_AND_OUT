import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

/// Elegir y guardar archivos de Excel en la computadora (en las pruebas se
/// usa uno falso).
abstract interface class FileDialogs {
  /// Archivo .xlsx elegido, o null si canceló.
  Future<Uint8List?> openXlsx();

  /// Descarga [bytes] con el nombre [name].
  Future<void> saveXlsx(String name, Uint8List bytes);
}

class BrowserFileDialogs implements FileDialogs {
  const BrowserFileDialogs();

  static const _mime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  @override
  Future<Uint8List?> openXlsx() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Excel', extensions: ['xlsx'], mimeTypes: [_mime]),
      ],
    );
    return file?.readAsBytes();
  }

  @override
  Future<void> saveXlsx(String name, Uint8List bytes) =>
      XFile.fromData(bytes, name: name, mimeType: _mime).saveTo(name);
}
