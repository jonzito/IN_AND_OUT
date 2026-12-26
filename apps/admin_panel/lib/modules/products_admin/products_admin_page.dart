import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/xlsx.dart';
import '../home_page.dart';
import '../places_admin/places_admin_page.dart' show formatDateTime;
import 'products_admin_repository.dart';

/// Lista de productos: subir el Excel, filtrar y elegir cuáles ve el
/// vendedor.
class ProductsAdminPage extends StatefulWidget {
  const ProductsAdminPage({
    super.key,
    required this.services,
    required this.data,
  });

  final AdminServices services;
  final AdminData data;

  @override
  State<ProductsAdminPage> createState() => _ProductsAdminPageState();
}

/// Columnas por las que se puede filtrar.
enum _Filter {
  kind('Tipo'),
  contractor('Cliente'),
  line('Línea'),
  brand('Marca');

  const _Filter(this.label);
  final String label;

  String of(CatalogItem p) => switch (this) {
    kind => p.kind,
    contractor => p.contractor,
    line => p.line,
    brand => p.brand,
  };
}

class _ProductsAdminPageState extends State<ProductsAdminPage> {
  StreamSubscription<ProductList>? _sub;
  ProductList? _list;
  ProductSearch? _search;
  String? _error;
  String _query = '';
  final _filters = <_Filter, String>{};
  bool _onlyHidden = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.services.products.watch().listen(
      (v) => setState(() {
        _list = v;
        _search = ProductSearch([for (final p in v.items) p.product]);
      }),
      onError: (Object e) =>
          setState(() => _error = 'No se pudieron leer los productos: $e'),
    );
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  List<CatalogItem> get _items => _list?.items ?? const [];

  bool _matches(CatalogItem p, {_Filter? except}) =>
      (!_onlyHidden || p.hidden) &&
      _filters.entries.every((f) => f.key == except || f.key.of(p) == f.value);

  List<CatalogItem> get _visible {
    if (_query.trim().isEmpty) {
      return [
        for (final p in _items)
          if (_matches(p)) p,
      ];
    }
    final byCode = {for (final p in _items) p.code: p};
    final barcode = _query.trim();
    return [
      // El código de barras lo tiene solo el panel.
      for (final p in _items)
        if (barcode.length >= 8 && p.barcode == barcode && _matches(p)) p,
      for (final p in _search!.find(_query, limit: _items.length))
        if (byCode[p.code] case final item? when _matches(item)) item,
    ];
  }

  Future<void> _save(List<CatalogItem> items, String done) async {
    setState(() => _saving = true);
    try {
      await widget.services.products.save(items, adminId: widget.data.admin.id);
      if (mounted) _toast(done);
    } catch (e) {
      if (mounted) _toast('No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _setHidden(Iterable<CatalogItem> which, bool hidden) {
    final codes = {for (final p in which) p.code};
    unawaited(
      _save(
        [
          for (final p in _items)
            codes.contains(p.code) ? p.withHidden(hidden) : p,
        ],
        '${codes.length == 1 ? '1 producto' : '${codes.length} productos'}: '
        '${hidden ? 'el vendedor ya no lo ve' : 'el vendedor lo ve'}.',
      ),
    );
  }

  Future<void> _upload() async {
    final List<CatalogItem> items;
    final int skipped;
    try {
      final bytes = await widget.services.files.openXlsx();
      if (bytes == null) return;
      final read = catalogFromRows(readXlsx(bytes));
      items = keepHidden(read.items, _items);
      skipped = read.skipped;
    } on FormatException catch (e) {
      if (mounted) _toast('${e.message}.');
      return;
    } catch (e) {
      if (mounted) _toast('No se pudo leer el archivo: $e');
      return;
    }
    if (!mounted) return;
    final before = {for (final p in _items) p.code};
    final after = {for (final p in items) p.code};
    final added = after.difference(before).length;
    final removed = before.difference(after).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Subir ${items.length} productos'),
        content: Text(
          [
            if (before.isNotEmpty)
              'Reemplaza la lista actual: $added nuevos y $removed que ya no '
                  'estarán. Los pedidos y formularios enviados no cambian.',
            if (skipped > 0)
              '$skipped filas se omiten (sin código, sin nombre o con el '
                  'código repetido).',
            'El vendedor verá solo el código y el nombre.',
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Subir'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _save(
        items,
        'Lista guardada. Llega a cada celular al abrir la app.',
      );
    }
  }

  Widget _filterMenu(_Filter f) {
    final values = {
      for (final p in _items)
        if (_matches(p, except: f) && f.of(p).isNotEmpty) f.of(p),
      ?_filters[f],
    }.toList()..sort();
    return DropdownButton<String?>(
      value: _filters[f],
      items: [
        DropdownMenuItem(
          value: null,
          child: Text(
            '${f.label}: ${f.label.endsWith('a') ? 'todas' : 'todos'}',
          ),
        ),
        for (final v in values) DropdownMenuItem(value: v, child: Text(v)),
      ],
      onChanged: (v) =>
          setState(() => v == null ? _filters.remove(f) : _filters[f] = v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (_error != null) return Center(child: Text(_error!));
    if (list == null) return const Center(child: CircularProgressIndicator());
    final text = Theme.of(context).textTheme;
    final upload = FilledButton.icon(
      onPressed: _saving ? null : _upload,
      icon: const Icon(Icons.upload_file),
      label: const Text('Subir Excel'),
    );
    if (list.items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Aún no hay productos', style: text.titleLarge),
            const SizedBox(height: 8),
            const Text(
              'Sube el Excel con las columnas ItemCode e ItemName.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            upload,
          ],
        ),
      );
    }
    final shown = _visible;
    final hidden = list.items.where((p) => p.hidden).length;
    final filtered = shown.length != list.items.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Productos', style: text.titleLarge),
              SizedBox(
                width: 320,
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    hintText: 'Buscar por código o nombre',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              for (final f in _Filter.values)
                if (list.items.any((p) => f.of(p).isNotEmpty)) _filterMenu(f),
              FilterChip(
                label: const Text('Solo ocultos'),
                selected: _onlyHidden,
                onSelected: (v) => setState(() => _onlyHidden = v),
              ),
              upload,
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                [
                  if (filtered)
                    '${shown.length} de ${list.items.length} productos'
                  else
                    '${list.items.length} productos',
                  if (hidden > 0) '$hidden ocultos',
                  if (list.updatedAt case final t?)
                    'actualizados ${formatDateTime(t)}',
                ].join(' · '),
                style: text.bodySmall,
              ),
              if (filtered && shown.any((p) => !p.hidden))
                TextButton(
                  onPressed: _saving ? null : () => _setHidden(shown, true),
                  child: const Text('Ocultar estos al vendedor'),
                ),
              if (filtered && shown.any((p) => p.hidden))
                TextButton(
                  onPressed: _saving ? null : () => _setHidden(shown, false),
                  child: const Text('Mostrar estos al vendedor'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: shown.isEmpty
              ? const Center(child: Text('No hay productos parecidos.'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final p = shown[i];
                    return ListTile(
                      leading: SizedBox(width: 80, child: Text(p.code)),
                      title: Text(p.name),
                      subtitle: Text(
                        [
                          p.line,
                          p.brand,
                          p.contractor,
                          p.barcode,
                        ].where((s) => s.isNotEmpty).join(' · '),
                      ),
                      trailing: Tooltip(
                        message: p.hidden
                            ? 'Oculto para el vendedor'
                            : 'El vendedor lo ve',
                        child: Switch(
                          value: !p.hidden,
                          onChanged: _saving
                              ? null
                              : (v) => _setHidden([p], !v),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
