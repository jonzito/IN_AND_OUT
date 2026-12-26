import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'places_module.dart';

class FacadePhotoView extends StatefulWidget {
  const FacadePhotoView({
    super.key,
    required this.name,
    required this.id,
    this.repository,
    this.photo,
    this.size = 52,
  }) : assert(repository != null || photo != null);

  final String name;
  final String id;
  final PlacesRepository? repository;
  final Future<Uint8List?>? photo;
  final double size;

  @override
  State<FacadePhotoView> createState() => _FacadePhotoViewState();
}

class _FacadePhotoViewState extends State<FacadePhotoView> {
  Future<Uint8List?> _load() =>
      widget.photo ?? widget.repository!.facadeById(widget.id);
  late Future<Uint8List?> _photo = _load();

  @override
  void didUpdateWidget(FacadePhotoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.photo != widget.photo ||
        oldWidget.repository != widget.repository) {
      _photo = _load();
    }
  }

  Future<void> _open(Uint8List bytes) => showDialog<void>(
    context: context,
    builder: (context) => Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(leading: const CloseButton(), title: Text(widget.name)),
        backgroundColor: Colors.black,
        body: InteractiveViewer(
          maxScale: 6,
          child: SizedBox.expand(
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Center(
                child: Text(
                  'Foto no disponible',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    key: ValueKey(widget.id),
    future: _photo,
    builder: (context, snap) {
      final bytes = snap.connectionState == ConnectionState.done
          ? snap.data
          : null;
      final fallback = ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(child: Icon(Icons.storefront_outlined)),
      );
      final thumb = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox.square(
          dimension: widget.size,
          child: bytes == null
              ? fallback
              : Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  cacheWidth: 220,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      );
      return Tooltip(
        message: bytes == null
            ? 'Fachada no disponible'
            : 'Ampliar fachada de ${widget.name}',
        child: InkWell(
          onTap: bytes == null ? null : () => _open(bytes),
          child: thumb,
        ),
      );
    },
  );
}
