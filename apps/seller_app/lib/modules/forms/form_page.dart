import 'dart:async';

import 'package:flutter/services.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../orders/orders_module.dart';
import '../photos/photos_module.dart';
import '../places/places_module.dart';
import '../visits/visits_module.dart';
import 'forms_module.dart';

/// Pantalla para llenar un formulario dentro de la visita. Cada cambio se
/// guarda solo en el celular: si Android cierra la app, no se pierde.
class FormPage extends StatefulWidget {
  const FormPage({
    super.key,
    required this.initial,
    required this.placeName,
    required this.visits,
    required this.products,
    required this.camera,
    required this.gallery,
    required this.location,
  });

  final VisitForm initial;
  final String placeName;
  final VisitsService visits;
  final ProductCatalog products;
  final PhotoCapture camera;
  final PhotoGallery gallery;
  final LocationProbe location;

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  late final FormValues _values = {...widget.initial.values};
  late String? _comment = widget.initial.comment;

  /// Texto mientras se toma o guarda una foto.
  String? _busy;
  bool _showMissing = false;

  CustomForm get _form => widget.initial.form;

  /// Cambia una respuesta ([value] null = sin responder) y la guarda.
  void _set(FormQuestion q, Object? value) {
    setState(() {
      if (value == null || value is String && value.trim().isEmpty) {
        _values.remove(q.id);
      } else if (value is List<Object?> && value.isEmpty) {
        _values.remove(q.id);
      } else {
        _values[q.id] = value;
      }
    });
    _save();
  }

  void _save() => unawaited(
    widget.visits
        .saveForm(_form, {..._values}, comment: _comment)
        .then((_) {}, onError: (Object e) => _snack('No se pudo guardar: $e')),
  );

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  List<FormPhoto> _photos(FormQuestion q) => switch (_values[q.id]) {
    final List<FormPhoto> l => l,
    _ => const [],
  };

  Future<void> _takePhoto(FormQuestion q) async {
    setState(() => _busy = 'Abriendo cámara…');
    try {
      final fix = widget.location.current(timeout: const Duration(seconds: 20));
      final photo = await widget.camera.take();
      if (photo == null) return;
      if (mounted) setState(() => _busy = 'Guardando foto…');
      final (_, added) = await widget.visits.addFormPhoto(
        photo,
        fix: await fix,
      );
      if (added != null && mounted) _set(q, [..._photos(q), added]);
    } catch (e) {
      _snack('No se pudo guardar la foto: $e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _fromGallery(FormQuestion q) async {
    setState(() => _busy = 'Abriendo galería…');
    final problems = <String>{};
    try {
      for (final path in await widget.gallery.pick()) {
        if (!mounted) return;
        if (_photos(q).length >= AppConfig.formMaxPhotos) {
          problems.add('El máximo es ${AppConfig.formMaxPhotos} fotos.');
          break;
        }
        setState(() => _busy = 'Revisando fotos…');
        final photo = await widget.gallery.load(path);
        if (_photos(q).any((p) => p.hash != null && p.hash == photo.hash)) {
          problems.add('Una foto ya estaba agregada.');
          continue;
        }
        final (result, added) = await widget.visits.addFormPhoto(
          photo,
          fromGallery: true,
        );
        if (result == GalleryPhotoResult.outsideVisit) {
          problems.add(
            'Una foto no entró: la hora de la toma está fuera de tu visita '
            'a este local.',
          );
        }
        if (added != null && mounted) _set(q, [..._photos(q), added]);
      }
    } catch (e) {
      problems.add('No se pudo abrir la foto: $e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    if (problems.isNotEmpty) _snack(problems.join('\n'));
  }

  void _removePhoto(FormQuestion q, FormPhoto photo) {
    _set(q, [
      for (final p in _photos(q))
        if (p.id != photo.id) p,
    ]);
    unawaited(widget.visits.removeFormPhoto(photo.id));
  }

  void _done() {
    final missing = missingAnswers(_form, _values);
    if (missing > 0 && !_showMissing) {
      setState(() => _showMissing = true);
      _snack(
        'Te ${missing == 1 ? 'falta 1 respuesta' : 'faltan $missing respuestas'}. '
        'Lo que llenaste ya está guardado.',
      );
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final missing = missingAnswers(_form, _values);
    return PopScope(
      canPop: _busy == null,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_form.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                widget.placeName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall,
              ),
            ],
          ),
        ),
        body: Stack(
          children: [
            // Todas las preguntas a la vez (son pocas): si se crearan al
            // desplazar, lo que se está escribiendo perdería el foco.
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, q) in _form.questions.indexed)
                    _QuestionCard(
                      key: ValueKey(q.id),
                      number: i + 1,
                      question: q,
                      error: _showMissing
                          ? answerError(q, _values[q.id])
                          : null,
                      child: _input(q),
                    ),
                  const SizedBox(height: 8),
                  TextFormField(
                    initialValue: _comment,
                    maxLines: 3,
                    maxLength: AppConfig.formTextMaxLength,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (v) {
                      _comment = cleanFormComment(v);
                      _save();
                    },
                    decoration: const InputDecoration(
                      labelText: 'Comentarios (opcional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            if (_busy case final busy?)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black26,
                  child: Center(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(busy),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: FilledButton.icon(
              onPressed: _busy == null ? _done : null,
              icon: const Icon(Icons.check),
              label: Text(missing == 0 ? 'Listo' : 'Listo (faltan $missing)'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _input(FormQuestion q) {
    final value = _values[q.id];
    return switch (q.type) {
      QuestionType.text => TextFormField(
        initialValue: value as String?,
        minLines: 1,
        maxLines: 4,
        maxLength: AppConfig.formTextMaxLength,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (v) => _set(q, v),
        decoration: const InputDecoration(
          hintText: 'Tu respuesta',
          counterText: '',
          border: OutlineInputBorder(),
        ),
      ),
      QuestionType.number => TextFormField(
        initialValue: value == null ? null : '$value',
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[-0-9.,]')),
          LengthLimitingTextInputFormatter(15),
        ],
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: (v) => v == null || v.isEmpty || _number(v) != null
            ? null
            : 'Escribe solo un número',
        onChanged: (v) => _set(q, _number(v)),
        decoration: const InputDecoration(
          hintText: '0',
          border: OutlineInputBorder(),
        ),
      ),
      QuestionType.yesNo => SegmentedButton<bool>(
        emptySelectionAllowed: true,
        segments: const [
          ButtonSegment(value: true, label: Text('Sí')),
          ButtonSegment(value: false, label: Text('No')),
        ],
        selected: {?value as bool?},
        onSelectionChanged: (s) => _set(q, s.firstOrNull),
      ),
      QuestionType.single => RadioGroup<String>(
        groupValue: value as String?,
        onChanged: (v) => _set(q, v),
        child: Column(
          children: [
            for (final o in q.options)
              RadioListTile<String>(
                value: o,
                toggleable: true,
                contentPadding: EdgeInsets.zero,
                title: Text(o),
              ),
          ],
        ),
      ),
      QuestionType.multiple => Column(
        children: [
          for (final o in q.options)
            CheckboxListTile(
              value: value is List<String> && value.contains(o),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(o),
              onChanged: (on) => _set(q, [
                // En el orden del formulario, no en el que las marcó.
                for (final x in q.options)
                  if (x == o
                      ? on == true
                      : value is List<String> && value.contains(x))
                    x,
              ]),
            ),
        ],
      ),
      QuestionType.date => _DateInput(
        value: value as DateTime?,
        onChanged: (d) => _set(q, d),
      ),
      QuestionType.photo => _PhotosInput(
        photos: _photos(q),
        read: widget.visits.readFormPhoto,
        onCamera: _busy == null ? () => _takePhoto(q) : null,
        onGallery: _busy == null ? () => _fromGallery(q) : null,
        onRemove: (p) => _removePhoto(q, p),
      ),
      QuestionType.product => _ProductsInput(
        items: value is List<ProductAnswer> ? value : const [],
        catalog: widget.products,
        onChanged: (l) => _set(q, l),
      ),
    };
  }

  /// Acepta coma o punto decimal.
  static num? _number(String s) => num.tryParse(s.trim().replaceAll(',', '.'));
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    super.key,
    required this.number,
    required this.question,
    required this.error,
    required this.child,
  });

  final int number;
  final FormQuestion question;
  final String? error;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(
              TextSpan(
                text: '$number. ${question.label}',
                children: [
                  if (question.required)
                    TextSpan(
                      text: ' *',
                      style: TextStyle(color: scheme.error),
                    ),
                ],
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            child,
            if (error case final e?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(e, style: TextStyle(color: scheme.error)),
              ),
          ],
        ),
      ),
    );
  }
}

class _DateInput extends StatelessWidget {
  const _DateInput({required this.value, required this.onChanged});

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final d = await showDatePicker(
      context: context,
      initialDate: value ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) onChanged(d);
  }

  @override
  Widget build(BuildContext context) {
    final v = value;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _pick(context),
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(
              v == null
                  ? 'Elegir fecha'
                  : '${v.day.toString().padLeft(2, '0')}/'
                        '${v.month.toString().padLeft(2, '0')}/${v.year}',
            ),
          ),
        ),
        if (v != null)
          IconButton(
            tooltip: 'Quitar fecha',
            icon: const Icon(Icons.close),
            onPressed: () => onChanged(null),
          ),
      ],
    );
  }
}

class _PhotosInput extends StatelessWidget {
  const _PhotosInput({
    required this.photos,
    required this.read,
    required this.onCamera,
    required this.onGallery,
    required this.onRemove,
  });

  final List<FormPhoto> photos;
  final Future<Uint8List?> Function(String id) read;
  final VoidCallback? onCamera;
  final VoidCallback? onGallery;
  final ValueChanged<FormPhoto> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (photos.isNotEmpty) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in photos)
              _Thumb(
                key: ValueKey(p.id),
                id: p.id,
                read: read,
                onRemove: () => onRemove(p),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      if (photos.length < AppConfig.formMaxPhotos)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: onCamera,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Tomar foto'),
            ),
            OutlinedButton.icon(
              onPressed: onGallery,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Galería'),
            ),
          ],
        ),
    ],
  );
}

class _Thumb extends StatefulWidget {
  const _Thumb({
    super.key,
    required this.id,
    required this.read,
    required this.onRemove,
  });

  final String id;
  final Future<Uint8List?> Function(String id) read;
  final VoidCallback onRemove;

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  late final Future<Uint8List?> _bytes = widget.read(widget.id);

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 96,
    height: 104,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: FutureBuilder(
            future: _bytes,
            builder: (context, snap) => snap.data == null
                ? const ColoredBox(color: Colors.black12)
                : Image.memory(
                    snap.data!,
                    fit: BoxFit.cover,
                    cacheWidth: 200,
                    errorBuilder: (_, _, _) =>
                        const ColoredBox(color: Colors.black12),
                  ),
          ),
        ),
        Align(
          alignment: Alignment.topRight,
          child: IconButton.filledTonal(
            tooltip: 'Quitar foto',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 18),
            onPressed: widget.onRemove,
          ),
        ),
      ],
    ),
  );
}

class _ProductsInput extends StatelessWidget {
  const _ProductsInput({
    required this.items,
    required this.catalog,
    required this.onChanged,
  });

  final List<ProductAnswer> items;
  final ProductCatalog catalog;
  final ValueChanged<List<ProductAnswer>> onChanged;

  Future<void> _add(BuildContext context) async {
    final p = await searchProduct(context, catalog);
    if (p == null || !context.mounted) return;
    if (items.any((x) => x.code == p.code)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ese producto ya está en la lista.')),
      );
      return;
    }
    onChanged([...items, ProductAnswer(code: p.code, name: p.name)]);
  }

  void _replace(ProductAnswer old, ProductAnswer next) =>
      onChanged([for (final x in items) x.code == old.code ? next : x]);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final p in items)
        Padding(
          key: ValueKey(p.code),
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('${p.code} · ${p.name}')),
                  IconButton(
                    tooltip: 'Quitar producto',
                    icon: const Icon(Icons.close),
                    onPressed: () => onChanged([
                      for (final x in items)
                        if (x.code != p.code) x,
                    ]),
                  ),
                ],
              ),
              Row(
                children: [
                  SizedBox(
                    width: 96,
                    child: TextFormField(
                      initialValue: p.quantity == null ? '' : '${p.quantity}',
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(5),
                      ],
                      onChanged: (v) => _replace(
                        p,
                        ProductAnswer(
                          code: p.code,
                          name: p.name,
                          quantity: int.tryParse(v),
                          comment: p.comment,
                        ),
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Cantidad',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      initialValue: p.comment,
                      maxLength: 200,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (v) => _replace(
                        p,
                        ProductAnswer(
                          code: p.code,
                          name: p.name,
                          quantity: p.quantity,
                          comment: cleanFormComment(v),
                        ),
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Comentario',
                        counterText: '',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      if (items.length < AppConfig.formMaxProducts)
        OutlinedButton.icon(
          onPressed: () => _add(context),
          icon: const Icon(Icons.search),
          label: const Text('Buscar producto'),
        ),
    ],
  );
}
