import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'forms_admin_repository.dart';

class FirestoreFormsAdminRepository implements FormsAdminRepository {
  FirestoreFormsAdminRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _forms =>
      _db.collection(Collections.forms);

  @override
  Stream<List<CustomForm>> watchForms() => _forms
      .limit(200)
      .snapshots()
      .map(
        (snap) =>
            [for (final d in snap.docs) CustomForm.fromMap(d.id, d.data())]
              ..sort(
                (a, b) =>
                    a.title.toLowerCase().compareTo(b.title.toLowerCase()),
              ),
      );

  @override
  Future<void> save(CustomForm form, {required String adminId}) =>
      _forms.doc(form.id).set({
        ...form.toMap(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'updatedBy': adminId,
      });

  @override
  Future<void> delete(String formId) => _forms.doc(formId).delete();
}

class FirestoreFormAnswersRepository implements FormAnswersRepository {
  FirestoreFormAnswersRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _answers =>
      _db.collection(Collections.formAnswers);

  static List<FormAnswer> _parse(QuerySnapshot<Map<String, dynamic>> snap) {
    final out = <FormAnswer>[];
    for (final d in snap.docs) {
      try {
        out.add(FormAnswer.fromMap(d.data()));
      } catch (_) {
        // documento incompleto: se omite
      }
    }
    return out;
  }

  // Filtro por un solo campo: no necesita índice.
  @override
  Future<List<FormAnswer>> range(DateTime from, DateTime to) async => _parse(
    await _answers
        .where(
          'visitAt',
          isGreaterThanOrEqualTo: from.toUtc().toIso8601String(),
        )
        .where('visitAt', isLessThan: to.toUtc().toIso8601String())
        .orderBy('visitAt')
        .limit(4000)
        .get(),
  );

  @override
  Future<List<FormAnswer>> ofVisit(String visitId) async =>
      _parse(await _answers.where('visitId', isEqualTo: visitId).get());

  @override
  Future<Map<String, Uint8List>> photos(String visitId) async {
    final snap = await _db
        .collection(Collections.formPhotos)
        .where('visitId', isEqualTo: visitId)
        .get();
    return {
      for (final d in snap.docs)
        if (d.data()['jpg'] case final String jpg) d.id: base64Decode(jpg),
    };
  }
}
