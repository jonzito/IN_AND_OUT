import 'package:material_ui/material_ui.dart';

import 'modules/modules.dart';

/// Panel web del administrador. Se publica en Firebase Hosting.
class AdminPanelApp extends StatelessWidget {
  const AdminPanelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'in and out · Panel',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6E4F)),
      home: Scaffold(
        appBar: AppBar(title: const Text('in and out · Panel')),
        body: ListView(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Base instalada. Módulos del panel:'),
            ),
            for (final (id, description) in adminModules)
              ListTile(
                leading: const Icon(Icons.dashboard_outlined),
                title: Text(id),
                subtitle: Text(description),
              ),
          ],
        ),
      ),
    );
  }
}
