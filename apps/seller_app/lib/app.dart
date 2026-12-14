import 'package:material_ui/material_ui.dart';

import 'modules/modules.dart';

/// App del vendedor. Por ahora muestra los módulos que se irán construyendo,
/// uno por paso. Sirve para comprobar que Flutter quedó bien instalado.
class SellerApp extends StatelessWidget {
  const SellerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'in and out',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6E4F)),
      home: const _HomePage(),
    );
  }
}

class _HomePage extends StatelessWidget {
  const _HomePage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('in and out · Vendedor')),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Base instalada. Módulos que se construyen paso a paso:',
            ),
          ),
          for (final m in sellerModules)
            ListTile(
              leading: const Icon(Icons.extension_outlined),
              title: Text(m.id),
              subtitle: Text(m.description),
              trailing: Text(m.step),
            ),
        ],
      ),
    );
  }
}
