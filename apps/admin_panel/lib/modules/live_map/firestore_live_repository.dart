import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'live_repository.dart';

/// "Ahora" desde Firestore: la ficha `lastPositions` de cada vendedor (1
/// documento por vendedor, el celular la sobrescribe en cada envío) y las
/// jornadas abiertas. Con 40 vendedores son unas 80 lecturas al abrir y
/// luego 1 por cada envío mientras la pestaña está abierta.
class FirestoreLiveRepository implements LiveRepository {
  FirestoreLiveRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<LiveSnapshot> watch({Duration window = const Duration(hours: 12)}) {
    final since = DateTime.now().subtract(window);
    var positions = <String, LivePosition>{};
    var active = <String, DateTime>{};
    var gotPositions = false, gotShifts = false;
    late final StreamController<LiveSnapshot> ctrl;
    final subs = <StreamSubscription<Object?>>[];
    void emit() {
      if (gotPositions && gotShifts) {
        ctrl.add(LiveSnapshot(positions: positions, activeShifts: active));
      }
    }

    ctrl = StreamController<LiveSnapshot>(
      onListen: () {
        subs
          ..add(
            _db
                .collection(Collections.lastPositions)
                .limit(500)
                .snapshots()
                .listen((snap) {
                  positions = {
                    for (final d in snap.docs)
                      if (livePositionFromMap(d.id, d.data()) case final p?
                          when (p.lastSignal ?? p.point).time.isAfter(since))
                        d.id: p,
                  };
                  gotPositions = true;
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
}
