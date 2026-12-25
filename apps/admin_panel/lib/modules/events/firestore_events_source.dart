import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import '../orders_admin/orders_admin_repository.dart';
import '../visits_report/visits_report_repository.dart';
import 'events.dart';

/// Eventos desde lo que los celulares YA suben: jornadas, visitas y pedidos.
/// Nada nuevo en el celular ni colecciones nuevas. No se leen los paquetes
/// de GPS ni las fotos (la foto se descarga solo al abrir una visita).
///
/// Cada consulta filtra por un solo campo: no necesita índices.
class FirestoreEventsSource implements EventsSource {
  FirestoreEventsSource({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Tope por colección para cuidar las 50 000 lecturas diarias del plan
  /// gratis. Si se alcanza, la pantalla lo avisa.
  static const maxPerCollection = 2000;

  @override
  Stream<EventsInput> watch(DateTime from, DateTime to) {
    final f = from.toUtc().toIso8601String();
    final t = to.toUtc().toIso8601String();
    Stream<EventDocs<T>> q<T>(
      String col,
      String field,
      T Function(String id, Map<String, dynamic> m, DateTime? receivedAt) parse,
    ) => _db
        .collection(col)
        .where(field, isGreaterThanOrEqualTo: f)
        .where(field, isLessThan: t)
        .orderBy(field, descending: true)
        .limit(maxPerCollection)
        .snapshots()
        .map((snap) {
          final items = <T>[];
          for (final d in snap.docs) {
            final m = d.data();
            try {
              items.add(
                parse(d.id, m, (m['receivedAt'] as Timestamp?)?.toDate()),
              );
            } catch (_) {
              // documento incompleto: se omite
            }
          }
          return EventDocs(
            items,
            documents: snap.docs.length,
            truncated: snap.docs.length >= maxPerCollection,
          );
        });

    return combineEventDocs(
      q(Collections.shifts, 'startedAt', (id, m, _) => Shift.fromMap(id, m)),
      q(
        Collections.visits,
        'checkInAt',
        (id, m, r) => AdminVisit.fromMap(id, m, receivedAt: r),
      ),
      q(
        Collections.orders,
        'savedAt',
        (id, m, r) => AdminOrder.fromMap(id, m, receivedAt: r),
      ),
    );
  }
}

/// Resultado de una consulta.
class EventDocs<T> {
  const EventDocs(
    this.items, {
    required this.documents,
    this.truncated = false,
  });

  final List<T> items;
  final int documents;
  final bool truncated;
}

/// Junta las tres consultas: emite cuando todas respondieron y después con
/// cada cambio. Al cancelar, deja de escuchar las tres.
Stream<EventsInput> combineEventDocs(
  Stream<EventDocs<Shift>> shifts,
  Stream<EventDocs<AdminVisit>> visits,
  Stream<EventDocs<AdminOrder>> orders,
) {
  EventDocs<Shift>? s;
  EventDocs<AdminVisit>? v;
  EventDocs<AdminOrder>? o;
  final subs = <StreamSubscription<Object?>>[];
  late final StreamController<EventsInput> ctrl;

  void emit() {
    final a = s, b = v, c = o;
    if (a == null || b == null || c == null) return;
    ctrl.add(
      EventsInput(
        shifts: a.items,
        visits: b.items,
        orders: c.items,
        documents: a.documents + b.documents + c.documents,
        truncated: a.truncated || b.truncated || c.truncated,
      ),
    );
  }

  ctrl = StreamController<EventsInput>(
    onListen: () {
      subs
        ..add(
          shifts.listen((x) {
            s = x;
            emit();
          }, onError: ctrl.addError),
        )
        ..add(
          visits.listen((x) {
            v = x;
            emit();
          }, onError: ctrl.addError),
        )
        ..add(
          orders.listen((x) {
            o = x;
            emit();
          }, onError: ctrl.addError),
        );
    },
    onCancel: () => Future.wait([for (final x in subs) x.cancel()]),
  );
  return ctrl.stream;
}
