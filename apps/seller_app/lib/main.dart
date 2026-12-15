import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Conecta la app con el proyecto Firebase (archivo creado por flutterfire configure).
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Canal para recibir el estado del GPS desde el servicio "Jornada activa".
  FlutterForegroundTask.initCommunicationPort();
  runApp(const SellerApp());
}
