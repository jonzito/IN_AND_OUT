import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'product_catalog.dart';

/// Buscador de productos por código o nombre. Devuelve el elegido, o null.
Future<Product?> searchProduct(BuildContext context, ProductCatalog catalog) =>
    Navigator.of(context).push<Product>(
      MaterialPageRoute(builder: (_) => ProductSearchPage(catalog: catalog)),
    );

class ProductSearchPage extends StatefulWidget {
  const ProductSearchPage({super.key, required this.catalog});

  final ProductCatalog catalog;

  @override
  State<ProductSearchPage> createState() => _ProductSearchPageState();
}

class _ProductSearchPageState extends State<ProductSearchPage> {
  final _text = TextEditingController();
  List<Product> _found = const [];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _search(String text) async {
    final found = await widget.catalog.search(text, limit: 30);
    // Si ya escribió otra cosa, este resultado es viejo.
    if (mounted && _text.text == text) setState(() => _found = found);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Buscar producto')),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _text,
            autofocus: true,
            onChanged: _search,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              labelText: 'Código o nombre',
              hintText: 'No hace falta escribirlo completo',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: _found.isEmpty
              ? Center(
                  child: Text(
                    _text.text.trim().isEmpty
                        ? 'Escribe el código o parte del nombre.'
                        : 'No hay productos parecidos.',
                  ),
                )
              : ListView.separated(
                  itemCount: _found.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final p = _found[i];
                    return ListTile(
                      title: Text(p.name),
                      subtitle: Text(p.code),
                      onTap: () => Navigator.of(context).pop(p),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}
