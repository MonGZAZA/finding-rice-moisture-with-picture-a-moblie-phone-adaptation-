// lib/pages/history_page.dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../models/history_record.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late final Box<HistoryRecord> _box;
  StreamSubscription<BoxEvent>? _boxSub;
  List<HistoryRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _box = Hive.box<HistoryRecord>('historyBox');
    _loadRecords();
    _boxSub = _box.watch().listen((_) => _loadRecords());
  }

  @override
  void dispose() {
    _boxSub?.cancel();
    super.dispose();
  }

  void _loadRecords() {
    if (!mounted) return;
    final all = _box.values.toList();
    setState(() => _records = all.reversed.toList());
  }

  Future<void> _clearHistory() async {
    await _box.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Measurement History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_forever),
            tooltip: 'Clear All',
            onPressed: _records.isEmpty
                ? null
                : () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('Clear history?'),
                        content: const Text(
                          'This will erase all past measurements. Continue?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Yes, clear'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await _clearHistory();
                    }
                  },
          ),
        ],
      ),
      body: _records.isEmpty
          ? const Center(
              child: Text(
                'No measurements yet.',
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _records.length,
              separatorBuilder: (_, __) => const Divider(),
              itemBuilder: (context, idx) {
                final rec = _records[idx];
                final formattedDate = DateFormat.yMMMd()
                    .add_Hm()
                    .format(rec.timestamp.toLocal());
                return ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.file(
                      File(rec.imagePath),
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.broken_image),
                    ),
                  ),
                  title: Text('${rec.moisture.toStringAsFixed(1)}%'),
                  subtitle: Text(formattedDate),
                );
              },
            ),
    );
  }
}
