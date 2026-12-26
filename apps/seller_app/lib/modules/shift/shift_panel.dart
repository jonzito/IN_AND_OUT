import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'shift_module.dart';

/// Tarjeta de la pantalla de inicio: iniciar/terminar jornada y ver cómo va
/// el GPS y los envíos.
class ShiftPanel extends StatefulWidget {
  const ShiftPanel({super.key, required this.service});

  final ShiftService service;

  @override
  State<ShiftPanel> createState() => _ShiftPanelState();
}

class _ShiftPanelState extends State<ShiftPanel> with WidgetsBindingObserver {
  ShiftStatus? _status;
  List<ShiftRequirement> _missing = const [];
  int _revision = 0;
  bool _busy = false;
  bool _starting = false;
  String? _message;
  StreamSubscription<ShiftStatus>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = widget.service.watch().listen((s) {
      if (!mounted) return;
      _revision++;
      setState(() => _status = s);
    });
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  /// Al volver de los ajustes de Android, se revisan otra vez los permisos.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    try {
      final revision = ++_revision;
      final status = await widget.service.load();
      final missing = status.isActive
          ? const <ShiftRequirement>[]
          : await widget.service.missingRequirements();
      if (!mounted || revision != _revision) return;
      setState(() {
        _status = status;
        _missing = missing;
      });
    } catch (e) {
      if (mounted) setState(() => _message = 'Error: $e');
    }
  }

  Future<void> _run(
    Future<String?> Function() action, {
    bool starting = false,
  }) async {
    if (_busy) return;
    _revision++;
    setState(() {
      _busy = true;
      _starting = starting;
      _message = null;
    });
    try {
      final msg = await action();
      if (mounted) setState(() => _message = msg);
    } catch (e) {
      if (mounted) setState(() => _message = 'Error: $e');
    } finally {
      if (mounted) await _refresh();
      if (mounted) {
        setState(() {
          _busy = false;
          _starting = false;
        });
      }
    }
  }

  Future<void> _start() => _run(() async {
    await widget.service.start();
    return 'Jornada iniciada. Puedes cerrar la app: el GPS sigue.';
  }, starting: true);

  Future<void> _end() async {
    final shift = _status?.shift;
    if (shift == null || _busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminar jornada'),
        content: const Text(
          'Se dejará de registrar tu ubicación y se '
          'enviará todo lo pendiente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Terminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || _status?.shift?.id != shift.id) return;
    await _run(() async {
      final pending = await widget.service.end();
      return pending == 0
          ? 'Jornada terminada. Todo fue enviado.'
          : 'Jornada terminada. Quedan $pending datos sin enviar: se enviarán '
                'cuando haya señal (abre la app y toca "Enviar ahora").';
    });
  }

  Future<void> _sendNow() => _run(() async {
    final pending = await widget.service.sendPendingNow();
    return pending == 0 ? 'Todo enviado.' : 'Sin conexión. Quedan $pending.';
  });

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final theme = Theme.of(context);
    if (status == null) {
      return const Card(
        margin: EdgeInsets.all(16),
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    final shift = status.shift;
    Widget line(IconData icon, Widget label) => Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: label),
      ],
    );
    return Card(
      color: shift == null ? null : theme.colorScheme.primaryContainer,
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(
              Icons.schedule,
              Text(
                shift == null
                    ? 'Jornada no iniciada'
                    : 'Jornada activa desde ${_hhmm(shift.startedAt)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: shift == null
                      ? null
                      : theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            if (shift != null) ...[
              const SizedBox(height: 4),
              line(
                Icons.calendar_today_outlined,
                Text('Cierre automático: ${_hhmm(shift.autoCloseAt)}'),
              ),
              const SizedBox(height: 8),
              line(
                Icons.location_on_outlined,
                Text('Último GPS: ${_pointText(status.lastPoint)}'),
              ),
            ],
            const SizedBox(height: 4),
            line(
              Icons.file_upload_outlined,
              Text(
                'Por enviar: ${status.pending}'
                '${status.lastSyncOk != null ? ' · último envío ${_hhmm(status.lastSyncOk!)}' : ''}',
              ),
            ),
            if (status.lastError != null)
              Text(
                'Sin conexión: se reintenta cada minuto.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            if (shift == null && _missing.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Falta: ${_missing.map((r) => r.short).join(' · ')}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              const SizedBox(height: 8),
              // Un permiso a la vez: al volver de Android se revisa otra vez
              // y el botón pasa al siguiente.
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        await widget.service.fix(_missing.first);
                        return null;
                      }),
                icon: const Icon(Icons.lock_open),
                label: Text(_missing.first.label),
              ),
            ],
            if (shift != null || _missing.isEmpty || status.pending > 0)
              const Divider(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (shift == null && _missing.isEmpty)
                  FilledButton.icon(
                    onPressed: _busy ? null : _start,
                    icon: const Icon(Icons.play_arrow),
                    label: Text(
                      _starting ? 'Iniciando jornada…' : 'Iniciar jornada',
                    ),
                  ),
                if (shift != null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                      backgroundColor: theme.colorScheme.errorContainer,
                      foregroundColor: theme.colorScheme.onErrorContainer,
                    ),
                    onPressed: _busy ? null : _end,
                    icon: const Icon(Icons.stop),
                    label: const Text('Terminar jornada'),
                  ),
                if (status.pending > 0)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _sendNow,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Enviar ahora'),
                  ),
              ],
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(_message!),
            ],
          ],
        ),
      ),
    );
  }
}

String _hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}

String _pointText(TrackPoint? p) {
  if (p == null) return 'buscando…';
  final at = _hhmm(p.time);
  if (p.noFix) return '$at sin señal';
  final acc = p.accuracyMeters == null
      ? ''
      : ' ±${p.accuracyMeters!.round()} m';
  final kind = p.isPulse ? 'quieto' : 'en movimiento';
  final mock = p.isMocked ? ' ⚠ ubicación falsa' : '';
  return '$at $kind$acc$mock';
}
