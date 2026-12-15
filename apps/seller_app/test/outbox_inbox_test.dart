import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:seller_app/modules/sync/file_outbox_inbox.dart';
import 'package:seller_app/modules/sync/sync_module.dart';

import 'outbox_sync_test.dart' show FakeSender, MemoryStore;

void main() {
  late Directory dir;

  setUp(() async => dir = await Directory.systemTemp.createTemp('inbox'));
  tearDown(() async => dir.delete(recursive: true));

  test('lo que dejan las pantallas viaja en el siguiente envío', () async {
    final inbox = FileOutboxInbox(dir);
    await inbox.put(
      collection: Collections.places,
      docId: 'p1',
      data: {'name': 'Tienda'},
      merge: false,
    );
    await inbox.put(
      collection: Collections.visits,
      docId: 'v1',
      data: {'status': 'open'},
    );
    final store = MemoryStore();
    final sender = FakeSender();
    final sync = OutboxSync(
      store: store,
      sender: sender,
      sellerId: 'v1',
      inbox: inbox,
    );
    expect(await sync.pendingCount(), 2);

    sender.online = false;
    await expectLater(sync.flush(), throwsA(isA<SyncFailure>()));
    // Ya pasó del buzón a la cola: no se pierde ni se duplica.
    expect(await inbox.count(), 0);
    expect(await sync.pendingCount(), 2);

    sender.online = true;
    expect(await sync.flush(), 2);
    expect([for (final w in sender.received) w.docId], ['p1', 'v1']);
    expect(sender.received.first.merge, isFalse);
  });
}
