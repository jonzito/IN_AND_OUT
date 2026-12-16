import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../places_admin/places_admin_page.dart' show formatDateTime;

/// Barra de día (anterior / calendario / siguiente) y vendedor, igual en
/// todas las pantallas del Paso 10.
class DayBar extends StatelessWidget {
  const DayBar({
    super.key,
    required this.title,
    required this.day,
    required this.onDay,
    required this.users,
    required this.seller,
    required this.onSeller,
    this.allSellers = true,
    this.extra = const [],
  });

  final String title;
  final DateTime day;
  final ValueChanged<DateTime> onDay;
  final List<AppUser> users;

  /// null = todos (si [allSellers]).
  final String? seller;
  final ValueChanged<String?> onSeller;
  final bool allSellers;
  final List<Widget> extra;

  Future<void> _pick(BuildContext context) async {
    final d = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(2026),
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );
    if (d != null) onDay(d);
  }

  @override
  Widget build(BuildContext context) {
    final sellers = [
      for (final u in users)
        if (u.role == UserRole.seller) u,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          IconButton(
            tooltip: 'Día anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => onDay(day.subtract(const Duration(days: 1))),
          ),
          OutlinedButton.icon(
            onPressed: () => _pick(context),
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(formatDay(day)),
          ),
          IconButton(
            tooltip: 'Día siguiente',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => onDay(day.add(const Duration(days: 1))),
          ),
          DropdownButton<String?>(
            value: seller,
            hint: Text(allSellers ? 'Todos los vendedores' : 'Elige vendedor'),
            items: [
              if (allSellers)
                const DropdownMenuItem(
                  value: null,
                  child: Text('Todos los vendedores'),
                ),
              for (final u in sellers)
                DropdownMenuItem(
                  value: u.id,
                  child: Text(
                    '${u.name.isEmpty ? u.email : u.name}'
                    '${u.active ? '' : ' (desactivado)'}',
                  ),
                ),
            ],
            onChanged: onSeller,
          ),
          ...extra,
        ],
      ),
    );
  }
}

/// `dd/mm/aaaa`.
String formatDay(DateTime d) => formatDateTime(d).split(' ').first;

/// `hh:mm` en hora local.
String formatHour(DateTime t) => formatDateTime(t).split(' ').last;

/// "1 h 05 min" o "12 min".
String formatDuration(Duration d) {
  final m = d.inMinutes;
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';
}

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
