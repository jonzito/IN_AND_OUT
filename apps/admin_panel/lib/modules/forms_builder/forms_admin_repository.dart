import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

/// Formularios que arma el administrador (colección `forms`).
abstract interface class FormsAdminRepository {
  /// Todos, por nombre. Se actualiza solo.
  Stream<List<CustomForm>> watchForms();

  /// Crea o reemplaza el formulario.
  Future<void> save(CustomForm form, {required String adminId});

  /// Las respuestas ya enviadas se conservan.
  Future<void> delete(String formId);
}

/// Lo que respondieron los vendedores (solo lectura).
abstract interface class FormAnswersRepository {
  /// Respuestas de las visitas que empezaron entre [from] y [to].
  Future<List<FormAnswer>> range(DateTime from, DateTime to);

  Future<List<FormAnswer>> ofVisit(String visitId);

  /// Imágenes de los formularios de una visita, por id de foto.
  Future<Map<String, Uint8List>> photos(String visitId);
}
