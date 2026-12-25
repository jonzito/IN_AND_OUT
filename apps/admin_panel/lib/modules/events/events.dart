import 'package:inout_core/inout_core.dart';

import '../common/day_bar.dart';
import '../orders_admin/orders_admin_repository.dart';
import '../visits_report/visits_report_repository.dart';

/// Panel de eventos: fuente de los registros que se convierten en eventos.
/// Intercambiable: hoy lee Firestore; mañana, el servidor de la empresa.
abstract interface class EventsSource {
  /// Lo que empezó entre [from] (incluido) y [to] (excluido). Se actualiza
  /// solo cuando llega algo nuevo.
  Stream<EventsInput> watch(DateTime from, DateTime to);
}

/// Registros tal como los suben los celulares.
class EventsInput {
  const EventsInput({
    this.shifts = const [],
    this.visits = const [],
    this.orders = const [],
    this.documents = 0,
    this.truncated = false,
  });

  final List<Shift> shifts;
  final List<AdminVisit> visits;
  final List<AdminOrder> orders;

  /// Documentos descargados (cada uno cuenta para la cuota diaria).
  final int documents;

  /// Se llegó al tope de lectura: faltan los registros más viejos.
  final bool truncated;
}

/// Tipos de evento, en el orden en que ocurren dentro de una visita (así se
/// ordenan cuando tienen la misma hora).
enum EventKind {
  shiftStart('Inicio de jornada'),
  placeCreated('Local registrado'),
  visitIn('Entrada al local'),
  passedBy('Solo pasó'),
  order('Pedido'),
  photos('Fotos'),
  tasks('Actividades'),
  visitOut('Salida del local'),
  shiftEnd('Fin de jornada');

  const EventKind(this.label);
  final String label;
}

/// Un movimiento de un vendedor.
class PanelEvent {
  const PanelEvent({
    required this.kind,
    required this.at,
    required this.sellerId,
    this.placeId,
    this.placeName,
    this.detail = '',
    this.flags = const [],
    this.visit,
    this.order,
  });

  final EventKind kind;
  final DateTime at;
  final String sellerId;
  final String? placeId;
  final String? placeName;
  final String detail;

  /// Marcas de "sabidos". Las de la visita van solo en la salida, para no
  /// contarlas dos veces.
  final List<String> flags;

  /// Para abrir el detalle.
  final AdminVisit? visit;
  final AdminOrder? order;
}

/// Convierte los registros en eventos, sin ordenar.
///
/// [places] son los locales que el panel ya tiene cargados: los registrados
/// en el período salen sin leer nada más.
List<PanelEvent> buildEvents(
  EventsInput input, {
  required DateTime from,
  required DateTime to,
  List<Place> places = const [],
  String Function(String taskId)? taskTitle,
}) {
  final out = <PanelEvent>[];
  final names = {for (final p in places) p.id: p.name};

  for (final s in input.shifts) {
    out.add(
      PanelEvent(
        kind: EventKind.shiftStart,
        at: s.startedAt,
        sellerId: s.sellerId,
        detail: [if (s.startBattery case final b?) 'batería $b %'].join(),
      ),
    );
    if (s.endedAt case final end?) {
      out.add(
        PanelEvent(
          kind: EventKind.shiftEnd,
          at: end,
          sellerId: s.sellerId,
          detail: [
            if (s.endReason == ShiftEndReason.auto) 'se cerró sola por la hora',
            formatDuration(end.difference(s.startedAt)),
            if (s.meters case final m?) '${(m / 1000).toStringAsFixed(1)} km',
            if (s.endBattery case final b?) 'batería $b %',
          ].join(' · '),
        ),
      );
    }
  }

  for (final p in places) {
    if (p.createdAt.isBefore(from) || !p.createdAt.isBefore(to)) continue;
    out.add(
      PanelEvent(
        kind: EventKind.placeCreated,
        at: p.createdAt,
        sellerId: p.createdBy,
        placeId: p.id,
        placeName: p.name,
        detail: 'RUC ${p.ruc}',
      ),
    );
  }

  for (final v in input.visits) {
    PanelEvent event(
      EventKind kind,
      DateTime at,
      String detail, [
      List<String> flags = const [],
    ]) => PanelEvent(
      kind: kind,
      at: at,
      sellerId: v.visit.sellerId,
      placeId: v.visit.placeId,
      placeName: names[v.visit.placeId] ?? v.visit.placeName,
      detail: detail,
      flags: flags,
      visit: v,
    );

    final time = v.timeInPlace;
    if (v.passedBy) {
      out.add(
        event(
          EventKind.passedBy,
          v.start,
          time == null ? '' : formatDuration(time),
          v.flagLabels,
        ),
      );
      continue;
    }
    out.add(
      event(
        EventKind.visitIn,
        v.start,
        v.isOpen ? 'visita en curso' : '',
        v.isOpen ? v.flagLabels : const [],
      ),
    );
    final closed = v.visit.checkOutAt;
    if (closed == null) continue;
    // La hora de cada foto está dentro de la foto (~150 KB cada una): aquí
    // solo va el resumen, con la hora en que terminó la visita.
    final photos = v.photoCounts.values.fold(0, (s, n) => s + n);
    if (photos > 0) {
      out.add(
        event(
          EventKind.photos,
          closed,
          '$photos ${photos == 1 ? 'foto' : 'fotos'}'
          ' (antes ${v.before}, después ${v.after})',
        ),
      );
    }
    if (v.tasksDone.isNotEmpty || v.tasksPending.isNotEmpty) {
      String titles(List<String> ids) =>
          [for (final id in ids) taskTitle?.call(id) ?? id].join(', ');
      out.add(
        event(
          EventKind.tasks,
          closed,
          [
            if (v.tasksDone.isNotEmpty) 'hizo: ${titles(v.tasksDone)}',
            if (v.tasksPending.isNotEmpty)
              'sin hacer: ${titles(v.tasksPending)}',
          ].join(' · '),
        ),
      );
    }
    out.add(
      event(
        EventKind.visitOut,
        v.end ?? closed,
        [
          if (time != null) 'estuvo ${formatDuration(time)}',
          if (v.visit.comment case final c?) '"$c"',
        ].join(' · '),
        v.flagLabels,
      ),
    );
  }

  for (final o in input.orders) {
    final n = o.order.lines.length;
    out.add(
      PanelEvent(
        kind: EventKind.order,
        at: o.order.savedAt,
        sellerId: o.order.sellerId,
        placeId: o.order.placeId,
        placeName: names[o.order.placeId] ?? o.order.placeName,
        detail: [
          '$n ${n == 1 ? 'línea' : 'líneas'}',
          '${o.order.units} u.',
          if (o.order.comment case final c?) '"$c"',
        ].join(' · '),
        flags: o.flagLabels,
        order: o,
      ),
    );
  }
  return out;
}

/// Ordena por hora; con la misma hora, por el orden natural de los tipos.
List<PanelEvent> sortEvents(List<PanelEvent> events, {bool newest = true}) {
  final sign = newest ? -1 : 1;
  return [...events]..sort((a, b) {
    final c = a.at.compareTo(b.at);
    return sign * (c != 0 ? c : a.kind.index.compareTo(b.kind.index));
  });
}

/// Filtros de la pantalla. Vacío o null = todo.
class EventFilter {
  const EventFilter({
    this.sellerId,
    this.placeId,
    this.kinds = const {},
    this.onlyFlagged = false,
    this.query = '',
  });

  final String? sellerId;
  final String? placeId;
  final Set<EventKind> kinds;
  final bool onlyFlagged;
  final String query;

  List<PanelEvent> apply(
    List<PanelEvent> events,
    String Function(String) userName,
  ) {
    final q = plainText(query.trim());
    return [
      for (final e in events)
        if ((sellerId == null || e.sellerId == sellerId) &&
            (placeId == null || e.placeId == placeId) &&
            (kinds.isEmpty || kinds.contains(e.kind)) &&
            (!onlyFlagged || e.flags.isNotEmpty) &&
            (q.isEmpty ||
                plainText(
                  [
                    userName(e.sellerId),
                    e.placeName ?? '',
                    e.kind.label,
                    e.detail,
                    ...e.flags,
                  ].join(' '),
                ).contains(q)))
          e,
    ];
  }
}

/// Minúsculas y sin tildes, para buscar.
String plainText(String s) {
  const from = 'áéíóúüñ', to = 'aeiouun';
  var out = s.toLowerCase();
  for (var i = 0; i < from.length; i++) {
    out = out.replaceAll(from[i], to[i]);
  }
  return out;
}

/// Formas de agrupar.
enum EventGroup {
  none('Nada'),
  seller('Vendedor'),
  place('Local'),
  kind('Tipo'),
  day('Día'),
  hour('Hora');

  const EventGroup(this.label);
  final String label;
}

/// Un grupo con sus eventos (en el mismo orden en que llegaron).
class EventSection {
  EventSection(this.key, this.title);

  final String key;
  final String title;
  final events = <PanelEvent>[];

  int get flagged => events.where((e) => e.flags.isNotEmpty).length;
}

/// Agrupa eventos ya ordenados. Vendedores y locales van por nombre; los
/// tipos, en su orden natural; días y horas, como venían los eventos.
List<EventSection> groupEvents(
  List<PanelEvent> events,
  EventGroup by,
  String Function(String) userName,
) {
  final map = <String, EventSection>{};
  for (final e in events) {
    final local = e.at.toLocal();
    final (key, title) = switch (by) {
      EventGroup.none => ('', 'Todos los eventos'),
      EventGroup.seller => (e.sellerId, userName(e.sellerId)),
      EventGroup.place => (e.placeId ?? '', e.placeName ?? 'Sin local'),
      EventGroup.kind => (e.kind.name, e.kind.label),
      EventGroup.day => (formatDay(local), formatDay(local)),
      EventGroup.hour => (
        '${local.hour}',
        '${local.hour.toString().padLeft(2, '0')}:00',
      ),
    };
    (map[key] ??= EventSection(key, title)).events.add(e);
  }
  final out = map.values.toList();
  switch (by) {
    case EventGroup.seller:
      out.sort((a, b) => plainText(a.title).compareTo(plainText(b.title)));
    case EventGroup.place:
      out.sort((a, b) {
        // "Sin local" (jornadas) al final.
        if (a.key.isEmpty != b.key.isEmpty) return a.key.isEmpty ? 1 : -1;
        return plainText(a.title).compareTo(plainText(b.title));
      });
    case EventGroup.kind:
      out.sort(
        (a, b) =>
            a.events.first.kind.index.compareTo(b.events.first.kind.index),
      );
    case EventGroup.none || EventGroup.day || EventGroup.hour:
      break;
  }
  return out;
}

/// Texto separado por tabulaciones para pegar en Excel.
String eventsToTsv(List<PanelEvent> events, String Function(String) userName) {
  String clean(String s) {
    final t = s.replaceAll(RegExp(r'[\t\r\n]+'), ' ');
    // Un texto del vendedor que empiece así, Excel lo tomaría como fórmula.
    return t.startsWith(RegExp('[=+@-]')) ? "'$t" : t;
  }

  final rows = [
    ['Fecha', 'Hora', 'Vendedor', 'Evento', 'Local', 'Detalle', 'Marcas'],
    for (final e in events)
      [
        formatDay(e.at),
        formatHour(e.at),
        clean(userName(e.sellerId)),
        e.kind.label,
        clean(e.placeName ?? ''),
        clean(e.detail),
        clean(e.flags.join('; ')),
      ],
  ];
  return '${rows.map((r) => r.join('\t')).join('\n')}\n';
}
