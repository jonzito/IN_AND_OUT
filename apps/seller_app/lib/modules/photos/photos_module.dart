import 'package:inout_core/inout_core.dart';

/// Contrato de fotos.
abstract interface class PhotosService {
  /// Toma, comprime y pone en cola la foto. Devuelve la ruta local.
  Future<String> capture({required String visitId, required PhotoKind kind});
}
