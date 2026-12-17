import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../admin_services.dart';
import '../home_page.dart';
import '../tasks_admin/task_form_dialog.dart';
import 'places_admin_repository.dart';

/// Locales registrados con su foto de fachada. Desde aquí se asignan
/// actividades, se borra la foto (para que el vendedor la vuelva a tomar)
/// o se elimina el local.
class PlacesAdminPage extends StatefulWidget {
  const PlacesAdminPage({
    super.key,
    required this.services,
    required this.data,
  });

  final AdminServices services;
  final AdminData data;

  @override
  State<PlacesAdminPage> createState() => _PlacesAdminPageState();
}

enum _Filter { all, noPhoto, withTasks }

class _PlacesAdminPageState extends State<PlacesAdminPage> {
  String _query = '';
  _Filter _filter = _Filter.all;
  // Cambia cuando se borra una foto, para volver a pedirla.
  final _photoVersion = <String, int>{};

  List<Place> get _visible => [
    for (final p in widget.data.places)
      if (p.matches(_query) &&
          switch (_filter) {
            _Filter.all => true,
            _Filter.noPhoto => !p.hasPhoto,
            _Filter.withTasks => widget.data.pendingFor(p.id) > 0,
          })
        p,
  ];

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _removePhoto(Place p) async {
    final ok = await _confirm(
      title: 'Borrar la foto de la fachada',
      body:
          'Se borra la foto de "${p.name}". A los vendedores les saldrá '
          '"Falta la foto de la fachada" en la tarjeta del local para que '
          'la vuelvan a tomar.',
      action: 'Borrar foto',
    );
    if (!ok) return;
    try {
      await widget.services.places.removePhoto(
        p,
        adminId: widget.data.admin.id,
      );
      setState(() => _photoVersion[p.id] = (_photoVersion[p.id] ?? 0) + 1);
      _toast('Foto borrada. El vendedor la volverá a tomar.');
    } catch (e) {
      _toast('No se pudo borrar la foto: $e');
    }
  }

  Future<void> _deletePlace(Place p) async {
    final n = widget.data.tasks.where((t) => t.task.placeId == p.id).length;
    final ok = await _confirm(
      title: 'Eliminar local',
      body:
          'Se elimina "${p.name}" (RUC ${p.ruc}) para todos los vendedores, '
          'junto con su foto${n > 0 ? ' y sus $n actividades' : ''}. '
          'Las visitas que ya se hicieron se conservan. No se puede deshacer '
          'desde el panel.',
      action: 'Eliminar',
    );
    if (!ok) return;
    try {
      await widget.services.places.deletePlace(
        p,
        adminId: widget.data.admin.id,
      );
      _toast('Local "${p.name}" eliminado.');
    } catch (e) {
      _toast('No se pudo eliminar: $e');
    }
  }

  Future<void> _assign(Place p) async {
    final created = await showTaskFormDialog(
      context,
      services: widget.services,
      data: widget.data,
      place: p,
    );
    if (created == true) _toast('Actividad asignada a "${p.name}".');
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    final noPhoto = widget.data.places.where((p) => !p.hasPhoto).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (MediaQuery.sizeOf(context).width >= 980)
                Text(
                  'Locales',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              SizedBox(
                width: 320,
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar por nombre o RUC',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SegmentedButton<_Filter>(
                segments: [
                  ButtonSegment(
                    value: _Filter.all,
                    label: Text('Todos (${widget.data.places.length})'),
                  ),
                  ButtonSegment(
                    value: _Filter.noPhoto,
                    label: Text('Sin foto ($noPhoto)'),
                  ),
                  const ButtonSegment(
                    value: _Filter.withTasks,
                    label: Text('Con actividades'),
                  ),
                ],
                selected: {_filter},
                onSelectionChanged: (s) => setState(() => _filter = s.first),
              ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Text(
                    widget.data.places.isEmpty
                        ? 'Todavía no hay locales registrados. Los registran '
                              'los vendedores desde la app.'
                        : 'Ningún local coincide.',
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final p = list[i];
                        return _PlaceTile(
                          key: ValueKey('${p.id}#${_photoVersion[p.id] ?? 0}'),
                          place: p,
                          data: widget.data,
                          photo: p.hasPhoto
                              ? widget.services.places.facadePhoto(p.id)
                              : null,
                          onAssign: () => unawaited(_assign(p)),
                          onRemovePhoto: () => unawaited(_removePhoto(p)),
                          onDelete: () => unawaited(_deletePlace(p)),
                        );
                      },
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

String formatDateTime(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year} ${two(l.hour)}:${two(l.minute)}';
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    super.key,
    required this.place,
    required this.data,
    required this.photo,
    required this.onAssign,
    required this.onRemovePhoto,
    required this.onDelete,
  });

  final Place place;
  final AdminData data;
  final Future<FacadePhoto?>? photo;
  final VoidCallback onAssign;
  final VoidCallback onRemovePhoto;
  final VoidCallback onDelete;

  void _openPhoto(BuildContext context, FacadePhoto f) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: InteractiveViewer(
                  child: Image.memory(f.jpeg, fit: BoxFit.contain),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  [
                    place.name,
                    if (f.capturedAt != null)
                      'Tomada ${formatDateTime(f.capturedAt!)}',
                    if (f.sellerId != null) 'por ${data.userName(f.sellerId)}',
                    if (f.retake) '(vuelta a tomar)',
                  ].join(' · '),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final pending = data.pendingFor(place.id);
    final mapUrl = Uri.parse(
      'https://www.openstreetmap.org/?mlat=${place.position.lat}'
      '&mlon=${place.position.lng}#map=19/${place.position.lat}/'
      '${place.position.lng}',
    );
    final compact = MediaQuery.sizeOf(context).width < 720;
    final large = MediaQuery.sizeOf(context).width >= 1100;
    final actions = Padding(
      padding: const EdgeInsets.all(8),
      child: Wrap(
        alignment: WrapAlignment.end,
        direction: compact ? Axis.horizontal : Axis.vertical,
        children: [
          FilledButton.tonalIcon(
            onPressed: onAssign,
            icon: const Icon(Icons.add_task),
            label: const Text('Asignar actividad'),
          ),
          PopupMenuButton<String>(
            tooltip: 'Más opciones',
            onSelected: (v) {
              switch (v) {
                case 'map':
                  unawaited(launchUrl(mapUrl));
                case 'photo':
                  onRemovePhoto();
                case 'delete':
                  onDelete();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'map',
                child: ListTile(
                  leading: Icon(Icons.map_outlined),
                  title: Text('Ver en el mapa'),
                ),
              ),
              PopupMenuItem(
                value: 'photo',
                enabled: place.hasPhoto,
                child: const ListTile(
                  leading: Icon(Icons.no_photography_outlined),
                  title: Text('Borrar foto de fachada'),
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.delete_outline, color: scheme.error),
                  title: Text(
                    'Eliminar local',
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final thumb = SizedBox(
      width: compact
          ? 88
          : large
          ? 156
          : 110,
      height: 100,
      child: photo == null
          ? ColoredBox(
              color: scheme.errorContainer,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.no_photography_outlined, color: scheme.error),
                  const SizedBox(height: 4),
                  Text(
                    'Esperando foto\ndel vendedor',
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(color: scheme.error),
                  ),
                ],
              ),
            )
          : FutureBuilder<FacadePhoto?>(
              future: photo,
              builder: (context, snap) {
                final f = snap.data;
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (f == null) {
                  return ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: const Center(child: Text('Sin foto')),
                  );
                }
                return InkWell(
                  onTap: () => _openPhoto(context, f),
                  child: Image.memory(f.jpeg, fit: BoxFit.cover),
                );
              },
            ),
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: thumb,
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name,
                  style: large ? text.titleLarge : text.titleMedium,
                ),
                Text('RUC ${place.ruc}', style: text.bodyMedium),
                if (place.address != null)
                  Text(place.address!, style: text.bodySmall),
                Text(
                  'Registrado por ${data.userName(place.createdBy)} · '
                  '${formatDateTime(place.createdAt)}',
                  style: text.bodySmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (!large)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.checklist, size: 18),
                        label: Text(
                          pending == 0
                              ? 'Sin actividades'
                              : pending == 1
                              ? '1 actividad pendiente'
                              : '$pending actividades pendientes',
                        ),
                      ),
                    if (!place.hasPhoto)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: scheme.errorContainer,
                        label: const Text('Falta foto de fachada'),
                      ),
                    if (photo != null)
                      FutureBuilder<FacadePhoto?>(
                        future: photo,
                        builder: (context, snap) {
                          final flags = snap.data?.flags ?? const [];
                          if (flags.isEmpty) return const SizedBox.shrink();
                          return Chip(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: scheme.tertiaryContainer,
                            avatar: const Icon(Icons.flag_outlined, size: 18),
                            label: Text(
                              'Foto: ${flags.map(flagLabel).join(', ')}',
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (large)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              pending == 0
                  ? 'Sin actividades'
                  : pending == 1
                  ? '1 actividad pendiente'
                  : '$pending actividades pendientes',
            ),
          ),
        if (!compact) actions,
      ],
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 1),
      shape: const RoundedRectangleBorder(),
      child: compact ? Column(children: [row, actions]) : row,
    );
  }
}
