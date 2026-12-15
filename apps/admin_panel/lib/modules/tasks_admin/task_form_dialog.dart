import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../home_page.dart';

/// Abre el formulario de actividad nueva. Con [place] queda fijada a ese
/// local; sin él se elige el local (o "Cualquier local").
/// Devuelve true si se creó.
Future<bool?> showTaskFormDialog(
  BuildContext context, {
  required AdminServices services,
  required AdminData data,
  Place? place,
}) => showDialog<bool>(
  context: context,
  builder: (context) =>
      TaskFormDialog(services: services, data: data, place: place),
);

class TaskFormDialog extends StatefulWidget {
  const TaskFormDialog({
    super.key,
    required this.services,
    required this.data,
    this.place,
  });

  final AdminServices services;
  final AdminData data;
  final Place? place;

  @override
  State<TaskFormDialog> createState() => _TaskFormDialogState();
}

/// Valor del selector de local para "en cualquier local".
const _anyPlace = '';

class _TaskFormDialogState extends State<TaskFormDialog> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  late String _placeId = widget.place?.id ?? _anyPlace;
  String _assignedTo = VisitTask.everyone;
  bool _everyVisit = false;
  bool _required = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.services.tasks.create(
        title: _title.text,
        assignedTo: _assignedTo,
        adminId: widget.data.admin.id,
        placeId: _placeId == _anyPlace ? null : _placeId,
        everyVisit: _everyVisit,
        required: _required,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'No se pudo guardar: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fixed = widget.place;
    final sellers = widget.data.sellers;
    return AlertDialog(
      title: Text(
        fixed == null ? 'Nueva actividad' : 'Actividad para ${fixed.name}',
      ),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: true,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: '¿Qué debe hacer el vendedor?',
                    hintText: 'Ej.: Revisar la exhibición de la percha',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) => VisitTask.validateTitle(v ?? ''),
                ),
                const SizedBox(height: 12),
                if (fixed == null) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _placeId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Local',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: _anyPlace,
                        child: Text('Cualquier local (actividad general)'),
                      ),
                      for (final p in widget.data.places)
                        DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            '${p.name} · ${p.ruc}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _placeId = v ?? _anyPlace),
                  ),
                  const SizedBox(height: 12),
                ],
                DropdownButtonFormField<String>(
                  initialValue: _assignedTo,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Para',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: VisitTask.everyone,
                      child: Text('Todos los vendedores'),
                    ),
                    for (final s in sellers)
                      DropdownMenuItem(
                        value: s.id,
                        child: Text(
                          s.name.isEmpty ? s.email : '${s.name} (${s.email})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) =>
                      setState(() => _assignedTo = v ?? VisitTask.everyone),
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Repetir en cada visita'),
                  subtitle: Text(
                    _everyVisit
                        ? 'Sale en todas las visitas a este local.'
                        : 'Se hace una sola vez y queda terminada.',
                  ),
                  value: _everyVisit,
                  onChanged: (v) => setState(() => _everyVisit = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Obligatoria'),
                  subtitle: Text(
                    _required
                        ? 'Si sale del local sin hacerla, la app le avisa.'
                        : 'Opcional: no avisa si no la hace.',
                  ),
                  value: _required,
                  onChanged: (v) => setState(() => _required = v),
                ),
                if (_assignedTo == VisitTask.everyone && !_everyVisit)
                  Text(
                    'Nota: una actividad de una sola vez para todos sigue '
                    'saliendo hasta que la elimines (cada vendedor la marca '
                    'en su celular). Para que quede terminada, asígnala a un '
                    'vendedor.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
