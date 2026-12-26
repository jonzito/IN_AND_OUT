import 'dart:async';
import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../forms/form_page.dart';
import '../forms/forms_module.dart';
import '../orders/orders_module.dart';
import '../photos/photos_module.dart';
import '../places/facade_photo_view.dart';
import '../places/places_module.dart';
import 'gallery_import.dart';
import 'visits_module.dart';

/// Pantalla de la visita en curso: fotos de antes, fotos de después,
/// actividades (Paso 8), comentario y "Terminar visita".
///
/// Al vendedor no se le muestran las marcas de la revisión (para no enseñar
/// cómo evitarlas): las ve el administrador.
class VisitPage extends StatefulWidget {
  const VisitPage({
    super.key,
    required this.visits,
    required this.places,
    required this.camera,
    required this.gallery,
    required this.location,
    required this.products,
  });

  final PlacesRepository places;
  final VisitsService visits;
  final PhotoCapture camera;
  final PhotoGallery gallery;
  final LocationProbe location;

  /// Paso 9: catálogo de productos para el pedido.
  final ProductCatalog products;

  @override
  State<VisitPage> createState() => _VisitPageState();
}

class _VisitPageState extends State<VisitPage> {
  OpenVisit? _open;
  bool _loading = true;
  String? _busy; // texto mientras se toma o guarda una foto
  final _comment = TextEditingController();
  final _thumbs = <String, Uint8List?>{};
  Timer? _clock;
  List<VisitTask> _tasks = const [];
  Set<String> _done = const {};
  SalesOrder? _order;
  List<VisitForm> _forms = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load(recover: true));
    // Refresca el tiempo transcurrido y lo que anota el GPS (salida).
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _busy == null) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load({bool recover = false}) async {
    try {
      if (recover) await _recoverLostPhoto();
      final open = await widget.visits.current();
      final tasks = await widget.visits.tasks();
      final done = await widget.visits.doneTasks();
      final order = await widget.visits.order();
      final forms = await widget.visits.forms();
      if (!mounted) return;
      if (open != null && _comment.text.isEmpty) {
        _comment.text = open.visit.comment ?? '';
      }
      setState(() {
        _open = open;
        _tasks = tasks;
        _done = done;
        _order = order;
        _forms = forms;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _snack('Error: $e');
    }
  }

  /// Si Android cerró la app con la cámara abierta, se recupera la foto.
  Future<void> _recoverLostPhoto() async {
    final kind = await widget.visits.pendingKind();
    if (kind == null) return;
    try {
      final photo = await widget.camera.recoverLost();
      if (photo != null) {
        final fix = await widget.location.current(
          timeout: const Duration(seconds: 8),
        );
        await widget.visits.addPhoto(kind, photo, fix);
      }
    } finally {
      await widget.visits.setPendingKind(null);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _takePhoto(PhotoKind kind) async {
    setState(() => _busy = 'Abriendo cámara…');
    try {
      await widget.visits.setPendingKind(kind);
      // La ubicación se pide mientras la cámara está abierta.
      final fixFuture = widget.location.current(
        timeout: const Duration(seconds: 20),
      );
      final photo = await widget.camera.take();
      if (photo == null) return;
      if (mounted) setState(() => _busy = 'Guardando foto…');
      final fix = await fixFuture;
      await widget.visits.addPhoto(kind, photo, fix);
      _thumbs.remove(kind.name);
    } catch (e) {
      _snack('No se pudo guardar la foto: $e');
    } finally {
      await widget.visits.setPendingKind(null);
      if (mounted) setState(() => _busy = null);
      await _load();
    }
  }

  Future<void> _addFromGallery(PhotoKind kind) async {
    setState(() => _busy = 'Abriendo galería…');
    try {
      await importFromGallery(
        context,
        visits: widget.visits,
        gallery: widget.gallery,
        kind: kind,
        onProgress: (text) {
          if (mounted) setState(() => _busy = text);
        },
      );
    } finally {
      if (mounted) setState(() => _busy = null);
      await _load();
    }
  }

  Future<void> _showPhoto(StoredPhoto photo) async {
    final bytes = _thumbs[photo.localId];
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (bytes != null) Image.memory(bytes, fit: BoxFit.contain),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      photo.meta.noTime
                          ? 'Sin hora de toma'
                          : 'Tomada a las ${_hhmm(photo.meta.capturedAt)}',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, true),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Borrar'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cerrar'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (delete == true) {
      await widget.visits.removePhoto(photo);
      _thumbs.remove(photo.localId);
      await _load();
    }
  }

  Future<void> _toggleTask(VisitTask task, bool done) async {
    setState(() {
      final next = {..._done};
      done ? next.add(task.id) : next.remove(task.id);
      _done = next;
    });
    try {
      await widget.visits.setTaskDone(task.id, done);
    } catch (e) {
      _snack('No se pudo guardar: $e');
    }
    await _load();
  }

  /// Paso 9: abre el formulario del pedido.
  Future<void> _openOrder(String placeName) async {
    final result = await Navigator.of(context).push<OrderPageResult>(
      MaterialPageRoute(
        builder: (_) => OrderPage(
          placeName: placeName,
          initial: _order,
          catalog: widget.products,
          onSave: (lines, comment) async {
            await widget.visits.saveOrder(lines, comment: comment);
            try {
              await widget.products.remember(lines);
            } catch (_) {
              // el pedido ya quedó guardado; recordar es opcional
            }
          },
          onRemove: widget.visits.removeOrder,
        ),
      ),
    );
    if (result == OrderPageResult.saved) {
      _snack('Pedido guardado. Se envía al terminar la visita.');
    }
    await _load();
  }

  Future<void> _openForm(VisitForm form, String placeName) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FormPage(
          initial: form,
          placeName: placeName,
          visits: widget.visits,
          products: widget.products,
          camera: widget.camera,
          gallery: widget.gallery,
          location: widget.location,
        ),
      ),
    );
    await _load();
  }

  List<VisitTask> get _pendingTasks => [
    for (final t in _tasks)
      if (t.required && !_done.contains(t.id)) t,
  ];

  bool get _photosComplete {
    final open = _open;
    if (open == null) return false;
    return PhotoKind.values.every(
      (k) => open.of(k).length >= AppConfig.photosMinPerKind,
    );
  }

  Future<void> _finish({bool incomplete = false}) async {
    final pendingTasks = _pendingTasks.length;
    final pendingForms = _forms
        .where((f) => f.progress != FormProgress.complete)
        .length;
    if (incomplete || pendingTasks > 0 || pendingForms > 0) {
      final missing =
          [
                if (incomplete) 'fotos',
                if (pendingTasks == 1) '1 actividad',
                if (pendingTasks > 1) '$pendingTasks actividades',
                if (pendingForms == 1) '1 formulario',
                if (pendingForms > 1) '$pendingForms formularios',
              ]
              .join(', ')
              .replaceFirstMapped(RegExp(r', ([^,]*)$'), (m) => ' y ${m[1]}');
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('¿Terminar sin $missing?'),
          content: const Text(
            'La visita quedará marcada para revisión del administrador. '
            'Las fotos que ya tomaste las puedes subir después, en "Agregar '
            'fotos a visitas terminadas".',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Terminar'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    setState(() => _busy = 'Guardando visita…');
    try {
      await widget.visits.finish(comment: _comment.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _snack('No se pudo terminar: $e');
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (open == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Visita')),
        body: const Center(child: Text('No hay una visita abierta.')),
      );
    }
    final v = open.visit;
    final minutes = DateTime.now().difference(v.checkInAt).inMinutes;
    return PopScope(
      canPop: _busy == null,
      child: Scaffold(
        appBar: AppBar(
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FacadePhotoView(
                id: v.placeId,
                name: v.placeName,
                repository: widget.places,
                size: 48,
              ),
            ),
          ],
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(v.placeName, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                '${v.auto ? 'Llegaste' : 'Entraste'} ${_hhmm(v.checkInAt)}'
                ' · $minutes min',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        body: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
              children: [
                if (v.leftAt case final left?)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(
                      leading: const Icon(Icons.directions_walk),
                      title: Text('Saliste del local a las ${_hhmm(left)}'),
                      subtitle: const Text(
                        'Si ya terminaste, termina la visita. Si te falta '
                        'algo, vuelve al local. Las fotos que tomaste '
                        'adentro las puedes subir de la galería.',
                      ),
                    ),
                  ),
                if (v.leftAt != null) const SizedBox(height: 16),
                _PhotoSection(
                  title: 'Fotos de antes',
                  hint: 'Cómo encontraste el local o la percha.',
                  photos: open.of(PhotoKind.before),
                  thumbs: _thumbs,
                  read: widget.visits.readPhoto,
                  onAdd: _busy == null
                      ? () => _takePhoto(PhotoKind.before)
                      : null,
                  onGallery: _busy == null
                      ? () => _addFromGallery(PhotoKind.before)
                      : null,
                  onTap: _showPhoto,
                ),
                const SizedBox(height: 16),
                _PhotoSection(
                  title: 'Fotos de después',
                  hint: 'Cómo quedó al terminar tu trabajo.',
                  photos: open.of(PhotoKind.after),
                  thumbs: _thumbs,
                  read: widget.visits.readPhoto,
                  onAdd: _busy == null
                      ? () => _takePhoto(PhotoKind.after)
                      : null,
                  onGallery: _busy == null
                      ? () => _addFromGallery(PhotoKind.after)
                      : null,
                  onTap: _showPhoto,
                ),
                if (_tasks.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _TasksSection(
                    tasks: _tasks,
                    done: _done,
                    onChanged: _busy == null ? _toggleTask : null,
                  ),
                ],
                if (_forms.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _FormsSection(
                    forms: _forms,
                    onOpen: _busy == null
                        ? (f) => _openForm(f, v.placeName)
                        : null,
                  ),
                ],
                const SizedBox(height: 16),
                _OrderSection(
                  order: _order,
                  onOpen: _busy == null ? () => _openOrder(v.placeName) : null,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _comment,
                  maxLines: 3,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Comentario de la visita (opcional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            if (_busy != null)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black26,
                  child: Center(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(width: 16),
                            Text(_busy!),
                          ],
                        ),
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_photosComplete)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'Falta al menos ${AppConfig.photosMinPerKind} foto de '
                      'antes y ${AppConfig.photosMinPerKind} de después.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                FilledButton.icon(
                  onPressed: _busy == null && _photosComplete ? _finish : null,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Terminar visita y enviar'),
                ),
                if (!_photosComplete)
                  TextButton(
                    onPressed: _busy == null
                        ? () => _finish(incomplete: true)
                        : null,
                    child: const Text('Terminar sin todas las fotos'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Formularios armados en el panel que tocan en esta visita.
class _FormsSection extends StatelessWidget {
  const _FormsSection({required this.forms, required this.onOpen});

  final List<VisitForm> forms;
  final void Function(VisitForm form)? onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final done = forms.where((f) => f.progress == FormProgress.complete).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(child: Text('Formularios', style: text.titleMedium)),
                  Text('$done/${forms.length}'),
                ],
              ),
            ),
            for (final f in forms)
              ListTile(
                leading: Icon(
                  f.progress == FormProgress.complete
                      ? Icons.check_circle
                      : Icons.assignment_outlined,
                  color: scheme.primary,
                ),
                title: Text(f.form.title),
                subtitle: Text(switch (f.progress) {
                  FormProgress.empty => 'Sin llenar',
                  FormProgress.complete => 'Completo',
                  FormProgress.incomplete =>
                    f.missing == 1
                        ? 'Falta 1 respuesta'
                        : 'Faltan ${f.missing} respuestas',
                }),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpen == null ? null : () => onOpen!(f),
              ),
          ],
        ),
      ),
    );
  }
}

/// Paso 9: resumen del pedido de la visita y botón para tomarlo o editarlo.
class _OrderSection extends StatelessWidget {
  const _OrderSection({required this.order, required this.onOpen});

  final SalesOrder? order;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final o = order;
    const shown = 3;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Pedido', style: text.titleMedium)),
                if (o != null)
                  Text(
                    '${o.lines.length} '
                    '${o.lines.length == 1 ? 'línea' : 'líneas'} · '
                    '${o.units} u.',
                  ),
              ],
            ),
            if (o == null)
              Text(
                'Opcional. Código, producto y cantidad; varias líneas.',
                style: text.bodySmall,
              )
            else ...[
              const SizedBox(height: 4),
              for (final l in o.lines.take(shown))
                Text(
                  '${l.quantity} × ${l.product} (${l.code})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (o.lines.length > shown)
                Text('y ${o.lines.length - shown} más…', style: text.bodySmall),
              if (o.comment case final c?)
                Text(
                  c,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall,
                ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('orderButton'),
              onPressed: onOpen,
              icon: Icon(o == null ? Icons.add_shopping_cart : Icons.edit),
              label: Text(o == null ? 'Tomar pedido' : 'Editar pedido'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paso 8: actividades precargadas por el administrador.
class _TasksSection extends StatelessWidget {
  const _TasksSection({
    required this.tasks,
    required this.done,
    required this.onChanged,
  });

  final List<VisitTask> tasks;
  final Set<String> done;
  final void Function(VisitTask task, bool done)? onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final count = tasks.where((t) => done.contains(t.id)).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(child: Text('Actividades', style: text.titleMedium)),
                  Text('$count/${tasks.length}'),
                ],
              ),
            ),
            for (final t in tasks)
              CheckboxListTile(
                value: done.contains(t.id),
                onChanged: onChanged == null
                    ? null
                    : (v) => onChanged!(t, v ?? false),
                title: Text(t.title),
                subtitle: Text(
                  [
                    t.required ? 'Obligatoria' : 'Opcional',
                    if (t.everyVisit) 'en cada visita',
                  ].join(' · '),
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          ],
        ),
      ),
    );
  }
}

class _PhotoSection extends StatelessWidget {
  const _PhotoSection({
    required this.title,
    required this.hint,
    required this.photos,
    required this.thumbs,
    required this.read,
    required this.onAdd,
    required this.onGallery,
    required this.onTap,
  });

  final String title;
  final String hint;
  final List<StoredPhoto> photos;
  final Map<String, Uint8List?> thumbs;
  final Future<Uint8List?> Function(StoredPhoto) read;
  final VoidCallback? onAdd;
  final VoidCallback? onGallery;
  final void Function(StoredPhoto) onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final canAdd = photos.length < AppConfig.photosMaxPerKind;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: text.titleMedium)),
                Text('${photos.length}/${AppConfig.photosMaxPerKind}'),
              ],
            ),
            Text(hint, style: text.bodySmall),
            const SizedBox(height: 12),
            SizedBox(
              height: 104,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final p in photos)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _Thumb(
                        photo: p,
                        thumbs: thumbs,
                        read: read,
                        onTap: () => onTap(p),
                      ),
                    ),
                  if (canAdd) ...[
                    _AddTile(
                      icon: Icons.photo_camera_outlined,
                      label: 'Tomar foto',
                      onPressed: onAdd,
                    ),
                    const SizedBox(width: 8),
                    _AddTile(
                      icon: Icons.photo_library_outlined,
                      label: 'Galería',
                      onPressed: onGallery,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 96,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 32),
          const SizedBox(height: 4),
          Text(label),
        ],
      ),
    ),
  );
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.photo,
    required this.thumbs,
    required this.read,
    required this.onTap,
  });

  final StoredPhoto photo;
  final Map<String, Uint8List?> thumbs;
  final Future<Uint8List?> Function(StoredPhoto) read;
  final VoidCallback onTap;

  Future<Uint8List?> _bytes() async {
    if (thumbs.containsKey(photo.localId)) return thumbs[photo.localId];
    return thumbs[photo.localId] = await read(photo);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 96,
          height: 104,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FutureBuilder<Uint8List?>(
                future: _bytes(),
                builder: (context, snap) => snap.data == null
                    ? const ColoredBox(color: Colors.black12)
                    : Image.memory(
                        snap.data!,
                        fit: BoxFit.cover,
                        cacheWidth: 200,
                      ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ColoredBox(
                  color: Colors.black54,
                  child: Text(
                    photo.meta.noTime
                        ? 'Sin hora'
                        : _hhmm(photo.meta.capturedAt),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}
