import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../home_page.dart';
import 'pick_many_dialog.dart';

IconData questionIcon(QuestionType t) => switch (t) {
  QuestionType.text => Icons.short_text,
  QuestionType.number => Icons.pin_outlined,
  QuestionType.yesNo => Icons.thumbs_up_down_outlined,
  QuestionType.single => Icons.radio_button_checked,
  QuestionType.multiple => Icons.check_box_outlined,
  QuestionType.date => Icons.calendar_today,
  QuestionType.photo => Icons.photo_camera_outlined,
  QuestionType.product => Icons.inventory_2_outlined,
};

/// Editor de un formulario: agregar preguntas, arrastrarlas para ordenarlas
/// y elegir en qué locales y a qué vendedores les sale. Devuelve true si se
/// guardó.
class FormEditorPage extends StatefulWidget {
  const FormEditorPage({
    super.key,
    required this.services,
    required this.data,
    this.form,
  });

  final AdminServices services;
  final AdminData data;

  /// Null = formulario nuevo.
  final CustomForm? form;

  @override
  State<FormEditorPage> createState() => _FormEditorPageState();
}

class _FormEditorPageState extends State<FormEditorPage> {
  late CustomForm _form =
      widget.form ??
      CustomForm(
        id: CustomForm.newId(DateTime.now()),
        title: '',
        questions: const [],
      );
  bool _changed = false;
  bool _saving = false;
  String? _error;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _update(CustomForm next) => setState(() {
    _form = next;
    _changed = true;
    _error = null;
  });

  static String _newQuestionId() =>
      'q${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  void _add(QuestionType type) {
    _update(
      _form.copyWith(
        questions: [
          ..._form.questions,
          FormQuestion(id: _newQuestionId(), type: type, label: ''),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _replace(int i, FormQuestion q) =>
      _update(_form.copyWith(questions: [..._form.questions]..[i] = q));

  void _changeType(int i, QuestionType type) {
    final q = _form.questions[i];
    // Ya hay respuestas de otro tipo con ese id: sigue como pregunta nueva.
    final used = widget.form?.questions.any((x) => x.id == q.id) ?? false;
    _replace(i, q.copyWith(type: type, id: used ? _newQuestionId() : q.id));
  }

  void _duplicate(int i) => _update(
    _form.copyWith(
      questions: [..._form.questions]
        ..insert(i + 1, _form.questions[i].copyWith(id: _newQuestionId())),
    ),
  );

  void _remove(int i) =>
      _update(_form.copyWith(questions: [..._form.questions]..removeAt(i)));

  void _move(int from, int to) {
    final list = [..._form.questions];
    list.insert(to, list.removeAt(from));
    _update(_form.copyWith(questions: list));
  }

  Future<void> _pickPlaces() async {
    final ids = await pickMany(
      context,
      title: 'En qué locales sale',
      allLabel: 'Todos los locales',
      selected: _form.placeIds,
      options: [
        for (final p in widget.data.places) (p.id, p.name, 'RUC ${p.ruc}'),
      ],
    );
    if (ids != null) _update(_form.copyWith(placeIds: ids));
  }

  Future<void> _pickSellers() async {
    final ids = await pickMany(
      context,
      title: 'A quién le sale',
      allLabel: 'Todos los vendedores',
      selected: _form.sellerIds,
      options: [
        for (final u in widget.data.sellers)
          (u.id, u.name.isEmpty ? u.email : u.name, u.email),
      ],
    );
    if (ids != null) _update(_form.copyWith(sellerIds: ids));
  }

  Future<void> _save() async {
    final error = _form.error;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.services.forms.save(_form, adminId: widget.data.admin.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'No se pudo guardar: $e';
        });
      }
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Salir sin guardar?'),
        content: const Text('Los cambios del formulario se perderán.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Seguir editando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  String _names(List<String> ids, String all, String Function(String) name) {
    if (ids.isEmpty) return all;
    final shown = ids.take(3).map(name).join(', ');
    return ids.length > 3 ? '$shown y ${ids.length - 3} más' : shown;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_changed || _saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.form == null ? 'Nuevo formulario' : 'Editar formulario',
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Guardar'),
              ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('formTitle'),
                    initialValue: _form.title,
                    autofocus: widget.form == null,
                    maxLength: AppConfig.formTitleMaxLength,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (v) => _update(_form.copyWith(title: v)),
                    decoration: const InputDecoration(
                      labelText: 'Nombre del formulario',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.storefront_outlined),
                          title: const Text('En qué locales sale'),
                          subtitle: Text(
                            _names(
                              _form.placeIds,
                              'Todos los locales',
                              (id) =>
                                  widget.data.place(id)?.name ??
                                  'Local eliminado',
                            ),
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: _pickPlaces,
                        ),
                        ListTile(
                          leading: const Icon(Icons.group_outlined),
                          title: const Text('A quién le sale'),
                          subtitle: Text(
                            _names(
                              _form.sellerIds,
                              'Todos los vendedores',
                              widget.data.userName,
                            ),
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: _pickSellers,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Preguntas', style: text.titleLarge),
                  const SizedBox(height: 8),
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    primary: false,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: _form.questions.length,
                    onReorderItem: _move,
                    itemBuilder: (context, i) {
                      final q = _form.questions[i];
                      return _QuestionEditor(
                        key: ValueKey(q.id),
                        index: i,
                        question: q,
                        onChanged: (next) => _replace(i, next),
                        onType: (t) => _changeType(i, t),
                        onDuplicate: () => _duplicate(i),
                        onRemove: () => _remove(i),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Text('Agregar pregunta', style: text.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in QuestionType.values)
                        ActionChip(
                          key: Key('add_${t.name}'),
                          avatar: Icon(questionIcon(t), size: 18),
                          label: Text(t.label),
                          onPressed:
                              _form.questions.length <
                                  AppConfig.formMaxQuestions
                              ? () => _add(t)
                              : null,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: _error == null
            ? null
            : ColoredBox(
                color: scheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              ),
      ),
    );
  }
}

class _QuestionEditor extends StatelessWidget {
  const _QuestionEditor({
    super.key,
    required this.index,
    required this.question,
    required this.onChanged,
    required this.onType,
    required this.onDuplicate,
    required this.onRemove,
  });

  final int index;
  final FormQuestion question;
  final ValueChanged<FormQuestion> onChanged;
  final ValueChanged<QuestionType> onType;
  final VoidCallback onDuplicate;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final q = question;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 12, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ReorderableDragStartListener(
              index: index,
              child: const MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Tooltip(
                    message: 'Arrastra para ordenar',
                    child: Icon(Icons.drag_indicator),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: Key('question$index'),
                    initialValue: q.label,
                    maxLength: AppConfig.formLabelMaxLength,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (v) => onChanged(q.copyWith(label: v)),
                    decoration: InputDecoration(
                      labelText: 'Pregunta ${index + 1}',
                      counterText: '',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (q.type.hasOptions) ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      key: Key('options$index'),
                      initialValue: q.options.join('\n'),
                      minLines: 3,
                      maxLines: 12,
                      // Las líneas en blanco se ignoran.
                      onChanged: (v) => onChanged(
                        q.copyWith(
                          options: [
                            for (final o in v.split('\n'))
                              if (o.trim().isNotEmpty) o.trim(),
                          ],
                        ),
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Opciones, una por línea',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  if (q.type == QuestionType.product)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'El vendedor busca en la lista de productos y puede '
                        'anotar cantidad y comentario en cada uno.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DropdownButton<QuestionType>(
                        value: q.type,
                        items: [
                          for (final t in QuestionType.values)
                            DropdownMenuItem(
                              value: t,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(questionIcon(t), size: 18),
                                  const SizedBox(width: 8),
                                  Text(t.label),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (t) {
                          if (t != null && t != q.type) onType(t);
                        },
                      ),
                      FilterChip(
                        label: const Text('Obligatoria'),
                        selected: q.required,
                        onSelected: (v) => onChanged(q.copyWith(required: v)),
                      ),
                      IconButton(
                        tooltip: 'Duplicar pregunta',
                        icon: const Icon(Icons.copy),
                        onPressed: onDuplicate,
                      ),
                      IconButton(
                        tooltip: 'Quitar pregunta',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: onRemove,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
