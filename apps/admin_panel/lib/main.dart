import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'modules/admin_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Archivo creado por `flutterfire configure` (no se sube a GitHub).
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(AdminPanelApp(services: AdminServices.firebase()));
}
