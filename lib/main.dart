import 'package:flutter/widgets.dart';

import 'app.dart';
import 'bootstrap.dart';

Future<void> main() async {
  final isar = await bootstrap();
  runApp(RiseApp(isar: isar));
}