import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../photos/photos_module.dart';
import 'gallery_import.dart';
import 'visits_module.dart';

/// Agregar fotos de galería a visitas ya terminadas: en muchos locales el
/// vendedor no puede quedarse subiendo fotos y lo hace al salir.
class LatePhotosPage extends StatefulWidget {
  const LatePhotosPage({
    super.key,
    required this.visits,
    required this.gallery,
  });

  final VisitsService visits;
  final PhotoGallery gallery;

  @override
  State<LatePhotosPage> createState() => _LatePhotosPageState();
}

class _LatePhotosPageState extends State<LatePhotosPage> {
  List<RecentVisit>? _recents;
  String? _busy;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final recents = await widget.visits.recentVisits();
    if (mounted) setState(() => _recents = recents);
  }

  Future<void> _add(RecentVisit r, PhotoKind kind) async {
    setState(() => _busy = 'Abriendo galería…');
    try {
      await importFromGallery(
        context,
        visits: widget.visits,
        gallery: widget.gallery,
        kind: kind,
        visitId: r.visit.id,
        onProgress: (text) {
          if (mounted) setState(() => _busy = text);
        },
      );
    } finally {
      if (mounted) setState(() => _busy = null);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final recents = _recents;
    final busy = _busy;
    return PopScope(
      canPop: busy == null,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Agregar fotos'),
          bottom: busy == null
              ? null
              : const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                ),
        ),
        body: recents == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    busy ??
                        (recents.isEmpty
                            ? 'No hay visitas terminadas en las últimas '
                                  '${AppConfig.latePhotosWindow.inHours} horas.'
                            : 'Solo entran las fotos tomadas mientras estabas '
                                  'en el local. Una vez subidas no se pueden '
                                  'borrar.'),
                  ),
                  const SizedBox(height: 12),
                  for (final r in recents) _card(r, enabled: busy == null),
                ],
              ),
      ),
    );
  }

  Widget _card(RecentVisit r, {required bool enabled}) {
    final window = PhotoWindow.of(r.visit);
    Widget button(PhotoKind kind, String label) => OutlinedButton.icon(
      key: Key('late_${kind.name}_${r.visit.id}'),
      onPressed: enabled ? () => _add(r, kind) : null,
      icon: const Icon(Icons.photo_library_outlined),
      label: Text('$label (${r.count(kind)})'),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              r.visit.placeName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${_day(window.from)}, de ${_hhmm(window.from)} '
              'a ${_hhmm(window.to)}',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                button(PhotoKind.before, 'Antes'),
                button(PhotoKind.after, 'Después'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

String _day(DateTime t) {
  final l = t.toLocal();
  return '${_two(l.day)}/${_two(l.month)}';
}

String _hhmm(DateTime t) {
  final l = t.toLocal();
  return '${_two(l.hour)}:${_two(l.minute)}';
}
