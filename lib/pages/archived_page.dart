import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:notification_manager/models/notification_item.dart';
import 'package:notification_manager/services/notification_service.dart';

class ArchivedPage extends StatefulWidget {
  const ArchivedPage({super.key});

  @override
  State<ArchivedPage> createState() => _ArchivedPageState();
}

class _ArchivedPageState extends State<ArchivedPage> {
  final NotificationService _service = NotificationService();
  List<NotificationItem> _archived = [];

  @override
  void initState() {
    super.initState();
    _loadArchived();
  }

  Future<void> _loadArchived() async {
    _archived = _service.getArchived();
    setState(() {});
  }

  String _formatDateTime(DateTime dt) {
    final months = [
      '',
      'янв',
      'фев',
      'мар',
      'апр',
      'май',
      'июн',
      'июл',
      'авг',
      'сен',
      'окт',
      'ноя',
      'дек',
    ];
    return '${dt.day} ${months[dt.month]} ${dt.year}, ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        title: Text(context.tr('archive_title')),
        actions: [
          if (_archived.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep, color: Colors.white),
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(context.tr('archive_clear_confirm')),
                    content: Text(context.tr('archive_clear_content')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(context.tr('archive_cancel')),
                      ),
                      TextButton(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          for (final item in _archived) {
                            await _service.deleteNotification(item.id);
                          }
                          _loadArchived();
                        },
                        child: Text(context.tr('archive_clear')),
                      ),
                    ],
                  ),
                );
              },
              tooltip: context.tr('archive_clear'),
            ),
        ],
      ),
      body: _archived.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inventory_2, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    context.tr('archive_empty'),
                    style: TextStyle(color: Colors.grey[600], fontSize: 16),
                  ),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _archived.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = _archived[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          item.isRead ? Colors.green : Colors.orange,
                      child: Icon(
                        item.isRead
                            ? Icons.check_circle
                            : Icons.notification_important,
                        color: Colors.white,
                      ),
                    ),
                    title: Text(
                      item.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(_formatDateTime(item.scheduledAt)),
                        if (item.isRead)
                          Text(
                            context.tr('archive_read'),
                            style: const TextStyle(
                                fontSize: 12, color: Colors.green),
                          ),
                        if (!item.isRead)
                          Text(
                            context.tr('archive_unread'),
                            style: const TextStyle(
                                fontSize: 12, color: Colors.orange),
                          ),
                      ],
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () async {
                        await _service.deleteNotification(item.id);
                        _loadArchived();
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }
}
