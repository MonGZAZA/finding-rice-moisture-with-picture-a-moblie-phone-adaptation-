// lib/main.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moisturemate/pages/history_page.dart';
import 'package:moisturemate/pages/measure1.dart';
import 'package:moisturemate/services/segmentation_service.dart';

import 'models/history_record.dart';
import 'pages/home_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Warm up the PyTorch Mobile DeepLabV3 model without blocking first frame.
  unawaited(SegmentationService().init().catchError((_) {}));

  await Hive.initFlutter();
  Hive.registerAdapter(HistoryRecordAdapter());
  await Hive.openBox<HistoryRecord>('historyBox');

  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Moisture Mate',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.green,
        scaffoldBackgroundColor: Colors.grey[100],
      ),
      home: const HomePage(),
      routes: {
        '/Home': (_) => const HomePage(),
        '/measure1': (_) => const Options(),
        '/history': (_) => const HistoryPage(),
      },
    );
  }
}
