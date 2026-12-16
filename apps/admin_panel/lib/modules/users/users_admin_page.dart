import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../home_page.dart';
import 'users_repository.dart';

/// Paso 10: usuarios. Crear vendedores y administradores, cambiar nombre o
/// rol, desactivar (no se borran: sus visitas y rutas quedan) y mandar el
/// correo para cambiar la contraseña.
class UsersAdminPage extends StatefulWidget {
  const UsersAdminPage({super.key, required this.services, required this.data});

  final AdminServices services;
  final AdminData data;

  @override
  State<UsersAdminPage> createState() => _UsersAdminPageState();
}

enum _Show { active, sellers, admins, inactive }

class _UsersAdminPageState extends State<UsersAdminPage> {
  _Show _show = _Show.active;
  String _query = '';

  UsersRepository get _repo => widget.services.users;
  AppUser get _me => widget.data.admin;

  List<AppUser> get _visible {
    final q = _query.trim().toLowerCase();
    return [
      for (final u in widget.data.users)
        if ((q.isEmpty ||
                u.name.toLowerCase().contains(q) ||
                u.email.toLowerCase().contains(q)) &&
            switch (_show) {
              _Show.active => u.active,
              _Show.sellers => u.active && u.role == UserRole.seller,
              _Show.admins => u.active && u.role == UserRole.admin,
              _Show.inactive => !u.active,
            })
          u,
    ];
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) _toast(done);
    } catch (e) {
      if (mounted) _toast('$e');
    }
  }

  Future<void> _create() async {
    final created = await showDialog<_Created>(
      context: context,
      builder: (_) => _NewUserDialog(repo: _repo, adminId: _me.id),
    );
    if (created == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _CredentialsDialog(created: created),
    );
  }

  Future<void> _edit(AppUser u) async {
    final result = await showDialog<(String, UserRole)>(
      context: context,
      builder: (_) => _EditUserDialog(user: u, me: _me),
    );
    if (result == null) return;
    final (name, role) = result;
    await _run(
      () => _repo.update(u, adminId: _me.id, name: name, role: role),
      'Usuario actualizado.',
    );
  }

  Future<void> _toggleActive(AppUser u) async {
    final activate = !u.active;
    final why = selfChangeError(_me, u, active: activate);
    if (why != null) return _toast(why);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(activate ? 'Activar usuario' : 'Desactivar usuario'),
        content: Text(
          activate
              ? '${_label(u)} podrá volver a entrar.'
              : '${_label(u)} ya no podrá entrar a la app ni al panel, y '
                    'el celular dejará de enviar datos. Sus visitas, '
                    'rutas y pedidos se conservan. Se puede volver a activar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(activate ? 'Activar' : 'Desactivar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(
      () => _repo.update(u, adminId: _me.id, active: activate),
      activate ? 'Usuario activado.' : 'Usuario desactivado.',
    );
  }

  Future<void> _reset(AppUser u) => _run(
    () => _repo.sendPasswordReset(u.email),
    'Se envió a ${u.email} un enlace para cambiar la contraseña.',
  );

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    final text = Theme.of(context).textTheme;
    final sellers = widget.data.users
        .where((u) => u.active && u.role == UserRole.seller)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Usuarios', style: text.titleLarge),
              SizedBox(
                width: 240,
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar nombre o correo',
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SegmentedButton<_Show>(
                segments: const [
                  ButtonSegment(value: _Show.active, label: Text('Activos')),
                  ButtonSegment(
                    value: _Show.sellers,
                    label: Text('Vendedores'),
                  ),
                  ButtonSegment(
                    value: _Show.admins,
                    label: Text('Administradores'),
                  ),
                  ButtonSegment(
                    value: _Show.inactive,
                    label: Text('Desactivados'),
                  ),
                ],
                selected: {_show},
                onSelectionChanged: (s) => setState(() => _show = s.first),
              ),
              FilledButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.person_add),
                label: const Text('Nuevo usuario'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            '$sellers ${sellers == 1 ? 'vendedor activo' : 'vendedores activos'}'
            ' · ${list.length} en la lista',
            style: text.bodySmall,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('No hay usuarios con este filtro.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final u = list[i];
                    return Card(
                      key: ValueKey(u.id),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Icon(
                            u.isAdmin
                                ? Icons.admin_panel_settings
                                : Icons.person,
                          ),
                        ),
                        title: Text(
                          '${_label(u)}${u.id == _me.id ? ' (tú)' : ''}',
                        ),
                        subtitle: Text(
                          [
                            u.email,
                            u.isAdmin ? 'Administrador' : 'Vendedor',
                            if (!u.active) 'DESACTIVADO',
                            if (u.deviceId case final d? when d.isNotEmpty)
                              'celular $d',
                          ].join(' · '),
                        ),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: 'Editar',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => unawaited(_edit(u)),
                            ),
                            IconButton(
                              tooltip: 'Enviar correo para cambiar contraseña',
                              icon: const Icon(Icons.lock_reset),
                              onPressed: () => unawaited(_reset(u)),
                            ),
                            IconButton(
                              tooltip: u.active ? 'Desactivar' : 'Activar',
                              icon: Icon(
                                u.active
                                    ? Icons.person_off_outlined
                                    : Icons.person_add_alt,
                              ),
                              onPressed: () => unawaited(_toggleActive(u)),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

String _label(AppUser u) => u.name.isEmpty ? u.email : u.name;

/// Contraseña inicial al azar (sin letras que se confunden: 0/O, 1/l).
String randomPassword([Random? random]) {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final r = random ?? Random.secure();
  return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
}

class _Created {
  const _Created(this.name, this.email, this.password);
  final String name;
  final String email;
  final String password;
}

class _NewUserDialog extends StatefulWidget {
  const _NewUserDialog({required this.repo, required this.adminId});

  final UsersRepository repo;
  final String adminId;

  @override
  State<_NewUserDialog> createState() => _NewUserDialogState();
}

class _NewUserDialogState extends State<_NewUserDialog> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController(text: randomPassword());
  UserRole _role = UserRole.seller;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final error = newUserError(
      name: _name.text,
      email: _email.text,
      password: _password.text,
    );
    if (error != null) return setState(() => _error = error);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.create(
        name: _name.text,
        email: _email.text,
        password: _password.text,
        role: _role,
        adminId: widget.adminId,
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        _Created(_name.text.trim(), _email.text.trim(), _password.text),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nuevo usuario'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nombre y apellido'),
            textCapitalization: TextCapitalization.words,
          ),
          TextField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'Correo'),
            keyboardType: TextInputType.emailAddress,
          ),
          TextField(
            controller: _password,
            decoration: InputDecoration(
              labelText: 'Contraseña inicial',
              suffixIcon: IconButton(
                tooltip: 'Otra al azar',
                icon: const Icon(Icons.refresh),
                onPressed: () => _password.text = randomPassword(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<UserRole>(
            segments: const [
              ButtonSegment(value: UserRole.seller, label: Text('Vendedor')),
              ButtonSegment(
                value: UserRole.admin,
                label: Text('Administrador'),
              ),
            ],
            selected: {_role},
            onSelectionChanged: (s) => setState(() => _role = s.first),
          ),
          if (_error case final e?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                e,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'Creando...' : 'Crear'),
      ),
    ],
  );
}

class _CredentialsDialog extends StatelessWidget {
  const _CredentialsDialog({required this.created});

  final _Created created;

  @override
  Widget build(BuildContext context) {
    final text = 'Usuario: ${created.email}\nContraseña: ${created.password}';
    return AlertDialog(
      title: Text('${created.name} ya puede entrar'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(text),
          const SizedBox(height: 12),
          const Text(
            'Entrégale estos datos en persona o por un canal privado. '
            'Si su correo es de Gmail, también puede entrar con el botón de '
            'Google (es la misma cuenta).',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
          },
          child: const Text('Copiar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Listo'),
        ),
      ],
    );
  }
}

class _EditUserDialog extends StatefulWidget {
  const _EditUserDialog({required this.user, required this.me});

  final AppUser user;
  final AppUser me;

  @override
  State<_EditUserDialog> createState() => _EditUserDialogState();
}

class _EditUserDialogState extends State<_EditUserDialog> {
  late final _name = TextEditingController(text: widget.user.name);
  late UserRole _role = widget.user.role;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final n = _name.text.trim();
    final error = n.length < 2 || n.length > 80
        ? 'El nombre debe tener entre 2 y 80 letras'
        : selfChangeError(widget.me, widget.user, role: _role);
    if (error != null) return setState(() => _error = error);
    Navigator.pop(context, (n, _role));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Editar ${widget.user.email}'),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Nombre y apellido'),
          ),
          const SizedBox(height: 12),
          SegmentedButton<UserRole>(
            segments: const [
              ButtonSegment(value: UserRole.seller, label: Text('Vendedor')),
              ButtonSegment(
                value: UserRole.admin,
                label: Text('Administrador'),
              ),
            ],
            selected: {_role},
            onSelectionChanged: (s) => setState(() => _role = s.first),
          ),
          if (_error case final e?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                e,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _save, child: const Text('Guardar')),
    ],
  );
}
