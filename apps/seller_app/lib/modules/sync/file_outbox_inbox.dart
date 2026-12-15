import 'dart:io';
import 'dart:math';

import 'package:inout_core/inout_core.dart';
import 'package:path_provider/path_provider.dart';

import 'sqlite_outbox_store.dart';
import 'firestore_sender.dart';
import 'sync_module.dart';

/// Buzón de la cola en una carpeta del celular: un archivo por dato.
/// Se escribe primero un temporal y luego se renombra, así nunca queda un
/// archivo a medias.
class FileOutboxInbox implements OutboxInbox, DocQueue {
  FileOutboxInbox(this.dir);

  final Directory dir;
  static final _random = Random();

  static Future<FileOutboxInbox> open() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/outbox_inbox');
    await dir.create(recursive: true);
    return FileOutboxInbox(dir);
  }

  @override
  Future<void> put({
    required String collection,
    required String docId,
    required Map<String, Object?> data,
    bool merge = true,
  }) async {
    await dir.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch.toString().padLeft(
      20,
      '0',
    );
    final name = '${stamp}_${_random.nextInt(1 << 32).toRadixString(16)}';
    final tmp = File('${dir.path}/$name.tmp');
    await tmp.writeAsString(
      OutboxRow.docPayload(
        collection: collection,
        docId: docId,
        data: data,
        merge: merge,
      ),
      flush: true,
    );
    await tmp.rename('${dir.path}/$name.json');
  }

  Future<List<File>> _files() async {
    if (!await dir.exists()) return const [];
    final files = [
      await for (final e in dir.list())
        if (e is File && e.path.endsWith('.json')) e,
    ]..sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  @override
  Future<List<InboxItem>> pending() async => [
    for (final f in await _files())
      InboxItem(key: f.path, payload: await f.readAsString()),
  ];

  @override
  Future<void> remove(InboxItem item) async {
    final f = File(item.key);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<int> count() async => (await _files()).length;
}

/// Arma la cola completa del vendedor (SQLite + buzón + Firestore). La usan
/// el servicio "Jornada activa" y, cuando no corre, la pantalla.
Future<OutboxSync> openOutboxSync(String sellerId) async => OutboxSync(
  store: await SqliteOutboxStore.open(),
  sender: FirestoreSender(sellerId: sellerId),
  sellerId: sellerId,
  inbox: await FileOutboxInbox.open(),
);

/// Buzón que se abre solo la primera vez que se usa (así las pantallas lo
/// crean sin esperar).
class LazyDocQueue implements DocQueue {
  Future<FileOutboxInbox>? _inbox;

  @override
  Future<void> put({
    required String collection,
    required String docId,
    required Map<String, Object?> data,
    bool merge = true,
  }) async => (await (_inbox ??= FileOutboxInbox.open())).put(
    collection: collection,
    docId: docId,
    data: data,
    merge: merge,
  );
}
