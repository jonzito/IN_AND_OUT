import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

/// Elegir varios de una lista con buscador. [options] = id, nombre y
/// detalle. Devuelve los ids elegidos (vacío = todos), o null si canceló.
Future<List<String>?> pickMany(
  BuildContext context, {
  required String title,
  required String allLabel,
  required List<String> selected,
  required List<(String, String, String)> options,
}) => showDialog<List<String>>(
  context: context,
  builder: (_) => _PickManyDialog(
    title: title,
    allLabel: allLabel,
    selected: selected,
    options: options,
  ),
);

class _PickManyDialog extends StatefulWidget {
  const _PickManyDialog({
    required this.title,
    required this.allLabel,
    required this.selected,
    required this.options,
  });

  final String title;
  final String allLabel;
  final List<String> selected;
  final List<(String, String, String)> options;

  @override
  State<_PickManyDialog> createState() => _PickManyDialogState();
}

class _PickManyDialogState extends State<_PickManyDialog> {
  late bool _all = widget.selected.isEmpty;
  late final _ids = {...widget.selected};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final words = normalizeText(_query);
    final shown = [
      for (final o in widget.options)
        if (normalizeText('${o.$2} ${o.$3}').contains(words)) o,
    ];
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        height: 480,
        child: Column(
          children: [
            SwitchListTile(
              title: Text(widget.allLabel),
              value: _all,
              onChanged: (v) => setState(() => _all = v),
            ),
            if (!_all) ...[
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Buscar',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final (id, name, detail) = shown[i];
                    return CheckboxListTile(
                      value: _ids.contains(id),
                      onChanged: (v) => setState(
                        () => v == true ? _ids.add(id) : _ids.remove(id),
                      ),
                      title: Text(name),
                      subtitle: Text(detail),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          // Sin nadie elegido no saldría en ninguna parte.
          onPressed: _all || _ids.isNotEmpty
              ? () => Navigator.pop(context, _all ? <String>[] : _ids.toList())
              : null,
          child: const Text('Aceptar'),
        ),
      ],
    );
  }
}
