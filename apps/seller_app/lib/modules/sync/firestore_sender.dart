import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'sync_module.dart';

/// Envía la cola a Firestore. Para pasar al servidor propio de la empresa
/// basta con otra clase que cumpla [OutboxSender].
class FirestoreSender implements OutboxSender {
  FirestoreSender({required this.sellerId, FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final String sellerId;
  final FirebaseFirestore _db;

  /// Firestore guarda las escrituras sin señal y las reintenta solo; si
  /// además las reintentáramos nosotros se acumularían copias. Por eso antes
  /// de enviar se hace una lectura directa al servidor (1 lectura por tanda).
  @override
  Future<bool> isReachable() async {
    try {
      await _db
          .collection(Collections.users)
          .doc(sellerId)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 15));
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> commit(List<PlannedWrite> writes) async {
    final batch = _db.batch();
    final sentAt = DateTime.now().toUtc().toIso8601String();
    for (final w in writes) {
      final data = <String, Object?>{
        ...w.data,
        // Hora en que llegó al servidor: sirve para medir el retraso (R04).
        'receivedAt': FieldValue.serverTimestamp(),
        // Paso 7: hora del celular al enviar. Si difiere mucho de
        // receivedAt, el celular tiene la hora cambiada (ver hasClockSkew).
        'sentAt': sentAt,
      };
      batch.set(
        _db.collection(w.collection).doc(w.docId),
        data,
        SetOptions(merge: w.merge),
      );
    }
    try {
      await batch.commit().timeout(const Duration(seconds: 60));
    } on FirebaseException catch (e) {
      if (const {
        'permission-denied',
        'invalid-argument',
        'failed-precondition',
      }.contains(e.code)) {
        throw SyncRejected('El servidor rechazó el envío (${e.code})');
      }
      throw SyncFailure('No se pudo enviar (${e.code})');
    } catch (e) {
      throw SyncFailure('No se pudo enviar: $e');
    }
  }
}
