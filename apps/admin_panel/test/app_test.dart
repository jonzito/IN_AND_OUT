import 'package:admin_panel/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('el panel muestra su título', (tester) async {
    await tester.pumpWidget(const AdminPanelApp());
    expect(find.text('in and out · Panel'), findsOneWidget);
  });
}
