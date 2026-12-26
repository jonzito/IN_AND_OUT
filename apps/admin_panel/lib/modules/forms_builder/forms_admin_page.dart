import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../home_page.dart';
import 'form_editor_page.dart';

/// Lista de formularios: crear, editar, duplicar, apagar y eliminar.
class FormsAdminPage extends StatefulWidget {
  const FormsAdminPage({super.key, required this.services, required this.data});

  final AdminServices services;
  final AdminData data;

  @override
  State<FormsAdminPage> createState() => _FormsAdminPageState();
}

class _FormsAdminPageState extends State<FormsAdminPage> {
  late final Stream<List<CustomForm>> _forms = widget.services.forms
      .watchForms();

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _edit(CustomForm? form) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FormEditorPage(
          services: widget.services,
          data: widget.data,
          form: form,
        ),
      ),
    );
    if (saved == true && mounted) {
      _toast('Formulario guardado. Llega a los celulares al abrir la app.');
    }
  }

  Future<void> _save(CustomForm form, String done) async {
    try {
      await widget.services.forms.save(form, adminId: widget.data.admin.id);
      if (mounted) _toast(done);
    } catch (e) {
      if (mounted) _toast('No se pudo guardar: $e');
    }
  }

  Future<void> _delete(CustomForm form) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Eliminar "${form.title}"?'),
        content: const Text(
          'Deja de salir en los celulares. Las respuestas ya enviadas se '
          'conservan. Si solo quieres pausarlo, apágalo.',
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
    );
    if (ok != true) return;
    try {
      await widget.services.forms.delete(form.id);
      if (mounted) _toast('Formulario eliminado.');
    } catch (e) {
      if (mounted) _toast('No se pudo eliminar: $e');
    }
  }

  String _count(int n, String one, String many) =>
      n == 1 ? '1 $one' : '$n $many';

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => unawaited(_edit(null)),
      icon: const Icon(Icons.add),
      label: const Text('Nuevo formulario'),
    ),
    body: StreamBuilder(
      stream: _forms,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Text('No se pudieron leer los formularios: ${snap.error}'),
          );
        }
        final forms = snap.data;
        if (forms == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (forms.isEmpty) {
          return const Center(
            child: Text(
              'Aún no hay formularios. Crea uno y el vendedor lo llenará '
              'dentro de la visita.',
              textAlign: TextAlign.center,
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            for (final f in forms)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(f.title),
                  subtitle: Text(
                    [
                      _count(f.questions.length, 'pregunta', 'preguntas'),
                      f.placeIds.isEmpty
                          ? 'todos los locales'
                          : _count(f.placeIds.length, 'local', 'locales'),
                      f.sellerIds.isEmpty
                          ? 'todos los vendedores'
                          : _count(
                              f.sellerIds.length,
                              'vendedor',
                              'vendedores',
                            ),
                      if (!f.active) 'apagado',
                    ].join(' · '),
                  ),
                  onTap: () => unawaited(_edit(f)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: f.active
                            ? 'Sale en los celulares'
                            : 'Apagado: no sale en los celulares',
                        child: Switch(
                          value: f.active,
                          onChanged: (v) => unawaited(
                            _save(
                              f.copyWith(active: v),
                              v ? 'Formulario activo.' : 'Formulario apagado.',
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Duplicar',
                        icon: const Icon(Icons.copy),
                        onPressed: () {
                          final title = '${f.title} (copia)';
                          const max = AppConfig.formTitleMaxLength;
                          unawaited(
                            _save(
                              f.copyWith(
                                id: CustomForm.newId(DateTime.now()),
                                title: title.length > max
                                    ? title.substring(0, max)
                                    : title,
                                // Apagada hasta que la revise.
                                active: false,
                              ),
                              'Copia creada, apagada hasta que la actives.',
                            ),
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Eliminar',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => unawaited(_delete(f)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
