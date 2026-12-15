import 'package:device_preview/device_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_zxing/flutter_zxing.dart';

import 'app/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    DevicePreview(
      enabled: kIsWeb || !kReleaseMode,
      defaultDevice: Devices.android.mediumPhone,
      builder: (context) => const ProviderScope(
        child: ValanceOmrApp(),
      ),
    ),
  );
  // Warm up ZXing background isolate on native targets so first scan responds quickly.
  if (!kIsWeb) {
    warmUpBarcodeEngine(scanner: false);
  }
}
