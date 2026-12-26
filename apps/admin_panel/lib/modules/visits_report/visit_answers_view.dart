import 'dart:async';
import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';

/// Formularios de una visita con sus respuestas y fotos. Se leen al abrir la
/// visita.
class VisitAnswersView extends StatefulWidget {
  const VisitAnswersView({
    super.key,
    required this.visitId,
    required this.statuses,
    required this.services,
  });

  final String visitId;
  final List<VisitFormStatus> statuses;
  final AdminServices services;

  @override
  State<VisitAnswersView> createState() => _VisitAnswersViewState();
}

class _VisitAnswersViewState extends State<VisitAnswersView> {
  late final Future<(List<FormAnswer>, Map<String, Uint8List>)> _data = _load();

  Future<(List<FormAnswer>, Map<String, Uint8List>)> _load() async {
    final repo = widget.services.formAnswers;
    if (widget.statuses.every((s) => s.state == FormProgress.empty)) {
      return (const <FormAnswer>[], const <String, Uint8List>{});
    }
    final answers = await repo.ofVisit(widget.visitId);
    final hasPhotos = answers.any(
      (a) => a.answers.any((q) => q.photos.isNotEmpty),
    );
    return (
      answers,
      hasPhotos
          ? await repo.photos(widget.visitId)
          : const <String, Uint8List>{},
    );
  }

  void _open(Uint8List jpeg) => unawaited(
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(child: Image.memory(jpeg, fit: BoxFit.contain)),
    ),
  );

  Widget _answer(AnsweredQuestion q, Map<String, Uint8List> photos) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${q.label}: ',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              TextSpan(
                text: q.products.isEmpty
                    ? q.text
                    : '\n${q.text.replaceAll('; ', '\n')}',
              ),
            ],
          ),
        ),
        if (q.photos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in q.photos)
                  if (photos[p.id] case final jpeg?)
                    InkWell(
                      onTap: () => _open(jpeg),
                      child: Image.memory(
                        jpeg,
                        width: 140,
                        height: 105,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    const Text('Foto sin imagen'),
              ],
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, snap) {
      if (snap.hasError) {
        return const Text('No se pudieron leer los formularios.');
      }
      final data = snap.data;
      if (data == null) return const LinearProgressIndicator();
      final (answers, photos) = data;
      final byForm = {for (final a in answers) a.formId: a};
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in widget.statuses) ...[
            const SizedBox(height: 12),
            Text(
              '${s.title} · ${switch (s.state) {
                FormProgress.complete => 'completo',
                FormProgress.incomplete => 'incompleto',
                FormProgress.empty => 'sin llenar',
              }}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (byForm[s.formId] case final a?) ...[
              for (final q in a.answers) _answer(q, photos),
              if (a.comment case final c?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Comentarios: $c'),
                ),
            ],
          ],
        ],
      );
    },
  );
}
