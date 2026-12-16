import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'live_repository.dart';

/// "Ahora" desde Firestore: dos consultas de un solo campo (sin índices):
/// paquetes de ruta que terminaron en las últimas horas (`to`) y jornadas
/// abiertas (`status`). Al abrir lee esos documentos; luego solo los nuevos.
class FirestoreLiveRepository implements LiveRepository {
  FirestoreLiveRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<LiveSnapshot> watch({Duration window = const Duration(hours: 3)}) {
    final since = DateTime.now().subtract(window).toUtc().toIso8601String();
    var positions = <String, LivePosition>{};
    var active = <String, DateTime>{};
    var gotBatches = false, gotShifts = false;
    late final StreamController<LiveSnapshot> ctrl;
    final subs = <StreamSubscription<Object?>>[];
    void emit() {
      if (gotBatches && gotShifts) {
        ctrl.add(LiveSnapshot(positions: positions, activeShifts: active));
      }
    }

    ctrl = StreamController<LiveSnapshot>(
      onListen: () {
        subs
          ..add(
            _db
                .collection(Collections.trackBatches)
                .where('to', isGreaterThanOrEqualTo: since)
                .limit(2000)
                .snapshots()
                .listen((snap) {
                  positions = latestPositions([
                    for (final d in snap.docs)
                      (
                        d.data()['sellerId'] as String? ?? '',
                        [
                          for (final p
                              in (d.data()['points'] as List? ?? const []))
                            ?_point(p),
                        ],
                      ),
                  ]);
                  gotBatches = true;
                  emit();
                }, onError: ctrl.addError),
          )
          ..add(
            _db
                .collection(Collections.shifts)
                .where('status', isEqualTo: 'active')
                .limit(500)
                .snapshots()
                .listen((snap) {
                  active = {
                    for (final d in snap.docs)
                      if (d.data()['sellerId'] case final String s)
                        s:
                            DateTime.tryParse(
                              d.data()['startedAt'] as String? ?? '',
                            ) ??
                            DateTime.now(),
                  };
                  gotShifts = true;
                  emit();
                }, onError: ctrl.addError),
          );
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return ctrl.stream;
  }

  static TrackPoint? _point(Object? p) {
    try {
      return TrackPoint.fromMap((p! as Map).cast<String, Object?>());
    } catch (_) {
      return null;
    }
  }
}
