import 'package:flutter/services.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'product_catalog.dart';
import 'product_search_page.dart';

/// Resultado de la pantalla del pedido.
enum OrderPageResult { saved, removed }

/// Paso 9: formulario del pedido (varias líneas de código, producto y
/// cantidad, y un comentario). Se guarda en el celular y viaja al terminar
/// la visita junto con las fotos.
class OrderPage extends StatefulWidget {
  const OrderPage({
    super.key,
    required this.placeName,
    required this.initial,
    required this.catalog,
    required this.onSave,
    required this.onRemove,
  });

  final String placeName;

  /// Pedido ya guardado en esta visita (null = pedido nuevo).
  final SalesOrder? initial;

  /// De dónde salen los productos (llena solo el producto al escribir un
  /// código conocido).
  final ProductCatalog catalog;
  final Future<void> Function(List<OrderLine> lines, String? comment) onSave;
  final Future<void> Function() onRemove;

  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _LineFields {
  _LineFields([OrderLine? l])
    : code = TextEditingController(text: l?.code ?? ''),
      product = TextEditingController(text: l?.product ?? ''),
      qty = TextEditingController(text: l == null ? '1' : '${l.quantity}');

  final TextEditingController code;
  final TextEditingController product;
  final TextEditingController qty;

  /// Producto escrito a mano (no se pisa con el que se recuerda).
  bool productTyped = false;

  OrderLine toLine() => OrderLine.clean(
    code: code.text,
    product: product.text,
    quantity: int.tryParse(qty.text.trim()) ?? 0,
  );

  bool get isBlank => code.text.trim().isEmpty && product.text.trim().isEmpty;

  void dispose() {
    code.dispose();
    product.dispose();
    qty.dispose();
  }
}

class _OrderPageState extends State<OrderPage> {
  late final List<_LineFields> _lines;
  late final TextEditingController _comment;
  List<String> _errors = const [];
  bool _saving = false;
  late final String _start;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _lines = init == null || init.lines.isEmpty
        ? [_LineFields()]
        : [for (final l in init.lines) _LineFields(l)];
    for (final l in _lines) {
      l.productTyped = l.product.text.isNotEmpty;
    }
    _comment = TextEditingController(text: init?.comment ?? '');
    _start = _snapshot();
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _comment.dispose();
    super.dispose();
  }

  String _snapshot() => [
    for (final l in _lines) '${l.code.text}|${l.product.text}|${l.qty.text}',
    _comment.text,
  ].join('\n');

  bool get _changed => _snapshot() != _start;

  /// Líneas a guardar: las vacías (sin código ni producto) se ignoran.
  List<OrderLine> get _toSave => [
    for (final l in _lines)
      if (!l.isBlank) l.toLine(),
  ];

  int get _units => _toSave.fold(0, (s, l) => s + l.quantity);

  Future<void> _onCode(_LineFields f) async {
    setState(() {});
    final code = f.code.text;
    Product? known;
    try {
      known = await widget.catalog.byCode(code);
    } catch (_) {
      known = null; // sin catálogo disponible se escribe a mano
    }
    if (!mounted || f.code.text != code) return; // ya escribió otra cosa
    if (known != null && !f.productTyped) {
      setState(() => f.product.text = known!.name);
    }
  }

  /// Si el catálogo es oficial (no admite texto libre), cada código debe
  /// existir en él.
  Future<List<String>> _catalogErrors(List<OrderLine> lines) async {
    if (widget.catalog.allowsFreeText) return const [];
    final errors = <String>[];
    for (var i = 0; i < lines.length; i++) {
      if (await widget.catalog.byCode(lines[i].code) == null) {
        errors.add('Línea ${i + 1}: el código no está en el catálogo');
      }
    }
    return errors;
  }

  void _addLine() {
    if (_lines.length >= AppConfig.orderMaxLines) return;
    setState(() => _lines.add(_LineFields()));
  }

  /// Busca un producto y lo pone en la primera línea vacía, o en una nueva.
  Future<void> _search() async {
    final p = await searchProduct(context, widget.catalog);
    if (p == null || !mounted) return;
    var line = _lines.where((l) => l.isBlank).firstOrNull;
    if (line == null) {
      if (_lines.length >= AppConfig.orderMaxLines) return;
      _lines.add(line = _LineFields());
    }
    setState(() {
      line!.code.text = p.code;
      line.product.text = p.name;
    });
  }

  void _removeLine(int i) {
    setState(() {
      _lines.removeAt(i).dispose();
      if (_lines.isEmpty) _lines.add(_LineFields());
    });
  }

  void _step(_LineFields f, int delta) {
    final q = (int.tryParse(f.qty.text.trim()) ?? 0) + delta;
    f.qty.text = '${q.clamp(1, AppConfig.orderMaxQuantity)}';
    setState(() {});
  }

  Future<void> _save() async {
    final lines = _toSave;
    final errors = [
      ...validateOrder(lines, comment: _comment.text),
      ...await _catalogErrors(lines),
    ];
    if (!mounted) return;
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }
    setState(() {
      _saving = true;
      _errors = const [];
    });
    try {
      await widget.onSave(lines, _comment.text);
      if (mounted) Navigator.of(context).pop(OrderPageResult.saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errors = ['$e'];
        });
      }
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Quitar el pedido?'),
        content: const Text('Esta visita quedará sin pedido.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quitar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.onRemove();
    if (mounted) Navigator.of(context).pop(OrderPageResult.removed);
  }

  Future<bool> _confirmDiscard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Salir sin guardar?'),
        content: const Text('Los cambios del pedido se perderán.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Seguir editando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lines = _toSave;
    return PopScope(
      canPop: !_changed && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Pedido'),
              Text(
                widget.placeName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            if (widget.initial != null)
              IconButton(
                tooltip: 'Quitar pedido',
                icon: const Icon(Icons.delete_outline),
                onPressed: _saving ? null : _remove,
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            for (var i = 0; i < _lines.length; i++)
              _LineCard(
                key: ObjectKey(_lines[i]),
                index: i,
                fields: _lines[i],
                onCode: () => _onCode(_lines[i]),
                onProduct: () => setState(() {
                  _lines[i].productTyped = _lines[i].product.text
                      .trim()
                      .isNotEmpty;
                }),
                onQty: () => setState(() {}),
                onStep: (d) => _step(_lines[i], d),
                onRemove: () => _removeLine(i),
                showErrors: _errors.isNotEmpty,
              ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _search,
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar producto'),
                ),
                TextButton.icon(
                  onPressed: _lines.length < AppConfig.orderMaxLines
                      ? _addLine
                      : null,
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar línea'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _comment,
              maxLines: 3,
              maxLength: AppConfig.orderCommentMaxLength,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Comentario del pedido (opcional)',
                hintText: 'Ej.: entregar el lunes, pagar con transferencia',
                border: OutlineInputBorder(),
              ),
            ),
            if (_errors.isNotEmpty)
              Card(
                color: scheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _errors.join('\n'),
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${lines.length} ${lines.length == 1 ? 'línea' : 'líneas'}'
                  ' · $_units ${_units == 1 ? 'unidad' : 'unidades'}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Guardar pedido'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({
    super.key,
    required this.index,
    required this.fields,
    required this.onCode,
    required this.onProduct,
    required this.onQty,
    required this.onStep,
    required this.onRemove,
    required this.showErrors,
  });

  /// Los errores de cada línea se muestran solo después de intentar guardar.
  final bool showErrors;
  final int index;
  final _LineFields fields;
  final VoidCallback onCode;
  final VoidCallback onProduct;
  final VoidCallback onQty;
  final void Function(int delta) onStep;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final error = !showErrors || fields.isBlank ? null : fields.toLine().error;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Línea ${index + 1}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Quitar línea',
                  icon: const Icon(Icons.close),
                  onPressed: onRemove,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 120,
                        child: TextField(
                          key: Key('code$index'),
                          controller: fields.code,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: AppConfig.orderCodeMaxLength,
                          onChanged: (_) => onCode(),
                          decoration: const InputDecoration(
                            labelText: 'Código',
                            counterText: '',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: Key('product$index'),
                          controller: fields.product,
                          textCapitalization: TextCapitalization.sentences,
                          maxLength: AppConfig.orderProductMaxLength,
                          onChanged: (_) => onProduct(),
                          decoration: const InputDecoration(
                            labelText: 'Producto',
                            counterText: '',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Cantidad'),
                      const Spacer(),
                      IconButton.outlined(
                        tooltip: 'Menos',
                        onPressed: () => onStep(-1),
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: 80,
                        child: TextField(
                          key: Key('qty$index'),
                          controller: fields.qty,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(5),
                          ],
                          onChanged: (_) => onQty(),
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton.outlined(
                        tooltip: 'Más',
                        onPressed: () => onStep(1),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
