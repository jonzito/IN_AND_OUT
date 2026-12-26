import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../photos/photos_module.dart';
import 'visits_module.dart';

/// Abre la galería, agrega las fotos elegidas a la visita abierta (o a la
/// terminada [visitId]) y le cuenta al vendedor cuáles entraron y cuáles no.
/// [onProgress] recibe el avance y, al terminar, null.
Future<void> importFromGallery(
  BuildContext context, {
  required VisitsService visits,
  required PhotoGallery gallery,
  required PhotoKind kind,
  required void Function(String? text) onProgress,
  String? visitId,
}) async {
  final summary = GalleryImportSummary();
  try {
    final paths = await gallery.pick();
    if (paths.isEmpty) return;
    // Una por una: varias fotos grandes a la vez no caben en memoria.
    for (final (i, path) in paths.indexed) {
      onProgress('Revisando foto ${i + 1} de ${paths.length}…');
      try {
        final photo = await gallery.load(path);
        summary.add(
          await visits.addGalleryPhoto(kind, photo, visitId: visitId),
        );
      } catch (_) {
        summary.failed++;
      }
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir la galería: $e')),
      );
    }
    return;
  } finally {
    onProgress(null);
  }
  if (!context.mounted) return;
  if (summary.problems.isEmpty) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(summary.title)));
  } else {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(summary.title),
        content: Text(summary.problems.join('\n\n')),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }
}

/// Cuenta del resultado de una selección y sus textos.
class GalleryImportSummary {
  final _counts = <GalleryPhotoResult, int>{};

  /// Fotos que no se pudieron abrir o guardar.
  int failed = 0;

  void add(GalleryPhotoResult r) => _counts[r] = _of(r) + 1;

  int _of(GalleryPhotoResult r) => _counts[r] ?? 0;

  int get added =>
      _of(GalleryPhotoResult.added) + _of(GalleryPhotoResult.addedWithoutTime);

  String get title => switch (added) {
    0 => 'No se agregó ninguna foto',
    1 => '1 foto agregada',
    final n => '$n fotos agregadas',
  };

  List<String> get problems => [
    if (_of(GalleryPhotoResult.outsideVisit) case final n when n > 0)
      '${_photos(n)} no ${_verb(n, 'entró', 'entraron')}: la hora de la toma '
          'está fuera de tu visita a este local.',
    if (_of(GalleryPhotoResult.duplicate) case final n when n > 0)
      '${_photos(n)} no ${_verb(n, 'entró', 'entraron')}: ya '
          '${_verb(n, 'estaba subida', 'estaban subidas')}.',
    if (_of(GalleryPhotoResult.full) case final n when n > 0)
      '${_photos(n)} no ${_verb(n, 'entró', 'entraron')}: el máximo es '
          '${AppConfig.photosMaxPerKind} por sección.',
    if (failed > 0)
      '${_photos(failed)} no se ${_verb(failed, 'pudo', 'pudieron')} abrir o guardar.',
    if (_of(GalleryPhotoResult.addedWithoutTime) case final n when n > 0)
      '${_photos(n)} no ${_verb(n, 'trae', 'traen')} la hora de la toma (pasa '
          'con las de WhatsApp y las capturas). Las revisará el administrador.',
  ];

  static String _photos(int n) => n == 1 ? '1 foto' : '$n fotos';
  static String _verb(int n, String one, String many) => n == 1 ? one : many;
}
