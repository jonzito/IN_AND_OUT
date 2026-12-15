import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../home_page.dart';
import '../places_admin/places_admin_page.dart' show formatDateTime;
import 'task_form_dialog.dart';
import 'tasks_admin_repository.dart';

/// Lista de actividades: crear nuevas, ver cuáles se hicieron y borrar.
class TasksAdminPage extends StatefulWidget {
  const TasksAdminPage({super.key, required this.services, required this.data});

  final AdminServices services;
  final AdminData data;

  @override
  State<TasksAdminPage> createState() => _TasksAdminPageState();
}

enum _Show { pending, done, all }

class _TasksAdminPageState extends State<TasksAdminPage> {
  _Show _show = _Show.pending;

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _new() async {
    final ok = await showTaskFormDialog(
      context,
      services: widget.services,
      data: widget.data,
    );
    if (ok == true) _toast('Actividad creada.');
  }

  Future<void> _delete(AdminTask t) async {
    final ok =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Eliminar actividad'),
            content: Text(
              '"${t.task.title}" deja de salir en los celulares la próxima '
              'vez que se actualicen.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Eliminar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    try {
      await widget.services.tasks.delete(t.task.id);
      _toast('Actividad eliminada.');
    } catch (e) {
      _toast('No se pudo eliminar: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final list = [
      for (final t in data.tasks)
        if (switch (_show) {
          _Show.pending => !t.task.done,
          _Show.done => t.task.done,
          _Show.all => true,
        })
          t,
    ];
    final text = Theme.of(context).textTheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => unawaited(_new()),
        icon: const Icon(Icons.add_task),
        label: const Text('Nueva actividad'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<_Show>(
                segments: const [
                  ButtonSegment(
                    value: _Show.pending,
                    label: Text('Pendientes'),
                  ),
                  ButtonSegment(value: _Show.done, label: Text('Hechas')),
                  ButtonSegment(value: _Show.all, label: Text('Todas')),
                ],
                selected: {_show},
                onSelectionChanged: (s) => setState(() => _show = s.first),
              ),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('No hay actividades.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final t = list[i];
                      final v = t.task;
                      final place = v.placeId == null
                          ? 'Cualquier local'
                          : data.place(v.placeId)?.name ??
                                'Local eliminado o no encontrado';
                      return ListTile(
                        leading: Icon(
                          v.done
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: v.done
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                        title: Text(v.title),
                        subtitle: Text(
                          [
                            place,
                            data.userName(v.assignedTo),
                            v.everyVisit ? 'Cada visita' : 'Una vez',
                            v.required ? 'Obligatoria' : 'Opcional',
                            if (t.doneAt != null)
                              'Hecha ${formatDateTime(t.doneAt!)}',
                          ].join(' · '),
                          style: text.bodySmall,
                        ),
                        trailing: IconButton(
                          tooltip: 'Eliminar actividad',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => unawaited(_delete(t)),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
