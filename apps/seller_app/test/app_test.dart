import 'package:flutter_test/flutter_test.dart';
import 'package:seller_app/app.dart';

void main() {
  testWidgets('la pantalla de inicio muestra el título y los módulos', (
    tester,
  ) async {
    await tester.pumpWidget(const SellerApp());
    expect(find.text('in and out · Vendedor'), findsOneWidget);
    expect(find.text('tracking'), findsOneWidget);
  });
}
