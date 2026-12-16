import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../home_page.dart';
import '../places_admin/places_admin_page.dart' show formatDateTime;
import 'orders_admin_repository.dart';

/// Paso 9: pedidos recibidos por día, con filtro por vendedor, marcas de
/// "sabidos" y copia para pegar en Excel.
class OrdersAdminPage extends StatefulWidget {
  const OrdersAdminPage({
    super.key,
    required this.services,
    required this.data,
    this.today,
  });

  final AdminServices services;
  final AdminData data;

  /// Para las pruebas (por defecto, hoy).
  final DateTime? today;

  @override
  State<OrdersAdminPage> createState() => _OrdersAdminPageState();
}

class _OrdersAdminPageState extends State<OrdersAdminPage> {
  late DateTime _day;
  String? _seller; // null = todos
  bool _onlyFlagged = false;
  List<AdminOrder>? _orders;
  String? _error;
  StreamSubscription<List<AdminOrder>>? _sub;

  @override
  void initState() {
    super.initState();
    final t = widget.today ?? DateTime.now();
    _day = DateTime(t.year, t.month, t.day);
    _listen();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  void _listen() {
    unawaited(_sub?.cancel());
    setState(() {
      _orders = null;
      _error = null;
    });
    _sub = widget.services.orders
        .watchDay(_day)
        .listen(
          (v) => setState(() => _orders = v),
          onError: (Object e) =>
              setState(() => _error = 'No se pudieron leer los pedidos: $e'),
        );
  }

  void _setDay(DateTime d) {
    _day = DateTime(d.year, d.month, d.day);
    _listen();
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2026),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d != null) _setDay(d);
  }

  List<AdminOrder> get _visible => [
    for (final o in _orders ?? const <AdminOrder>[])
      if ((_seller == null || o.order.sellerId == _seller) &&
          (!_onlyFlagged || o.flagLabels.isNotEmpty))
        o,
  ];

  Future<void> _copy(List<AdminOrder> list) async {
    await Clipboard.setData(
      ClipboardData(text: ordersToTsv(list, widget.data.userName)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Copiado. Pégalo en Excel o Google Sheets (Ctrl+V).'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final list = _visible;
    final units = list.fold(0, (s, o) => s + o.order.units);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Pedidos', style: text.titleLarge),
              IconButton(
                tooltip: 'Día anterior',
                icon: const Icon(Icons.chevron_left),
                onPressed: () =>
                    _setDay(_day.subtract(const Duration(days: 1))),
              ),
              OutlinedButton.icon(
                onPressed: _pickDay,
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text(formatDateTime(_day).split(' ').first),
              ),
              IconButton(
                tooltip: 'Día siguiente',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _setDay(_day.add(const Duration(days: 1))),
              ),
              DropdownButton<String?>(
                value: _seller,
                hint: const Text('Todos los vendedores'),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Todos los vendedores'),
                  ),
                  for (final u in data.users)
                    DropdownMenuItem(
                      value: u.id,
                      child: Text(u.name.isEmpty ? u.email : u.name),
                    ),
                ],
                onChanged: (v) => setState(() => _seller = v),
              ),
              FilterChip(
                label: const Text('Solo marcados'),
                selected: _onlyFlagged,
                onSelected: (v) => setState(() => _onlyFlagged = v),
              ),
              FilledButton.tonalIcon(
                onPressed: list.isEmpty ? null : () => _copy(list),
                icon: const Icon(Icons.copy),
                label: const Text('Copiar para Excel'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            '${list.length} ${list.length == 1 ? 'pedido' : 'pedidos'}'
            ' · $units unidades',
            style: text.bodySmall,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!))
              : _orders == null
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
              ? const Center(child: Text('No hay pedidos este día.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: list.length,
                  itemBuilder: (context, i) => _OrderCard(
                    key: ValueKey(list[i].order.id),
                    item: list[i],
                    sellerName: data.userName(list[i].order.sellerId),
                  ),
                ),
        ),
      ],
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({super.key, required this.item, required this.sellerName});

  final AdminOrder item;
  final String sellerName;

  @override
  Widget build(BuildContext context) {
    final o = item.order;
    final scheme = Theme.of(context).colorScheme;
    final flags = item.flagLabels;
    String hhmm(DateTime t) => formatDateTime(t).split(' ').last;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        leading: Icon(
          flags.isEmpty ? Icons.receipt_long_outlined : Icons.flag,
          color: flags.isEmpty ? null : scheme.error,
        ),
        title: Text('${o.placeName} · $sellerName'),
        subtitle: Text(
          '${hhmm(o.savedAt)} · ${o.lines.length} '
          '${o.lines.length == 1 ? 'línea' : 'líneas'} · ${o.units} u.'
          '${flags.isEmpty ? '' : ' · ${flags.length} marca(s)'}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 40,
              columns: const [
                DataColumn(label: Text('Código')),
                DataColumn(label: Text('Producto')),
                DataColumn(label: Text('Cantidad'), numeric: true),
              ],
              rows: [
                for (final l in o.lines)
                  DataRow(
                    cells: [
                      DataCell(Text(l.code)),
                      DataCell(Text(l.product)),
                      DataCell(Text('${l.quantity}')),
                    ],
                  ),
              ],
            ),
          ),
          if (o.comment case final c?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Comentario: $c'),
            ),
          const SizedBox(height: 8),
          Text(
            [
              'Primer guardado ${hhmm(o.createdAt)}',
              'último ${hhmm(o.savedAt)}',
              if (item.sentAt case final s?) 'enviado ${hhmm(s)}',
              if (item.receivedAt case final r?) 'recibido ${hhmm(r)}',
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (flags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in flags)
                    Chip(
                      avatar: Icon(Icons.flag, size: 16, color: scheme.error),
                      label: Text(f),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Pedidos en texto separado por tabulaciones (una fila por línea del
/// pedido), listo para pegar en Excel.
String ordersToTsv(List<AdminOrder> list, String Function(String) userName) {
  String clean(String s) => s.replaceAll(RegExp(r'[\t\r\n]+'), ' ');
  final rows = <String>[
    [
      'Fecha',
      'Hora',
      'Vendedor',
      'Local',
      'Código',
      'Producto',
      'Cantidad',
      'Comentario',
      'Marcas',
      'Visita',
    ].join('\t'),
  ];
  for (final o in list.reversed) {
    final dt = formatDateTime(o.order.savedAt).split(' ');
    for (final l in o.order.lines) {
      rows.add(
        [
          dt.first,
          dt.last,
          clean(userName(o.order.sellerId)),
          clean(o.order.placeName),
          clean(l.code),
          clean(l.product),
          '${l.quantity}',
          clean(o.order.comment ?? ''),
          clean(o.flagLabels.join('; ')),
          o.order.visitId,
        ].join('\t'),
      );
    }
  }
  return '${rows.join('\n')}\n';
}
