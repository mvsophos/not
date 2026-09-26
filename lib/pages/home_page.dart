import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/services/notification_service.dart';
import 'package:secretary_bird/pages/create_page.dart';
import 'package:secretary_bird/pages/archived_page.dart';
import 'package:secretary_bird/pages/about_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final NotificationService _service = NotificationService();
  List<NotificationItem> _scheduled = [];
  List<NotificationItem> _shown = [];
  bool _loading = true;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _initService();
  }

  Future<void> _initService() async {
    try {
      await _service.init();
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _loading = false;
        });
        _loadNotifications();
        _checkPermission();
      }
    } catch (e) {
      debugPrint('Init error: $e');
      if (mounted) {
        setState(() {
          _isInitialized = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _checkPermission() async {
    if (!_service.isNotificationPermissionChecked) return;
    if (!_service.hasNotificationPermission) {
      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.notifications_off,
                size: 48, color: Colors.orange),
            title: Text(context.tr('permission_title')),
            content: Text(context.tr('permission_content')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.tr('permission_later')),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final granted =
                      await _service.requestNotificationPermission();
                  if (mounted && !granted) {
                    _showPermissionDeniedDialog();
                  }
                },
                child: Text(context.tr('permission_request')),
              ),
            ],
          ),
        );
      }
    }
  }

  void _showPermissionDeniedDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber, size: 48, color: Colors.red),
        title: Text(context.tr('permission_denied_title')),
        content: Text(context.tr('permission_denied_content')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('permission_ok')),
          ),
        ],
      ),
    );
  }

  Future<void> _loadNotifications() async {
    _scheduled = _service.getScheduled();
    _shown = _service.getShown();
    setState(() => _loading = false);
  }

  Future<void> _refresh() async {
    await _service.checkUnreadNotifications();
    await _loadNotifications();
  }

  void _navigateToCreate() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreatePage()),
    );
    _loadNotifications();
  }

  void _navigateToArchived() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ArchivedPage()),
    );
    _loadNotifications();
  }

  void _navigateToAbout() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AboutPage()),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year}';
  }

  String _formatDateLabel(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final target = DateTime(dt.year, dt.month, dt.day);

    if (target == today) return context.tr('home_today');
    if (target == tomorrow) return context.tr('home_tomorrow');

    final yesterday = today.subtract(const Duration(days: 1));
    if (target == yesterday) return context.tr('home_yesterday');

    return _formatDate(dt);
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return Scaffold(
        backgroundColor: Colors.blue,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.notifications, size: 80, color: Colors.white),
              const SizedBox(height: 24),
              Text(
                context.tr('app_name'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('splash_loading'),
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      );
    }

    // Объединяем scheduled + shown для отображения
    final allItems = [..._scheduled, ..._shown];

    // Группировка по дате
    final grouped = <String, List<_GroupedItem>>{};
    for (final item in allItems) {
      final dateKey = _formatDate(item.scheduledAt);
      final isShown = _shown.contains(item);
      grouped.putIfAbsent(dateKey, () => []).add(_GroupedItem(item, isShown));
    }

    return Scaffold(
      floatingActionButtonLocation:
          FloatingActionButtonLocation.endDocked,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notifications, size: 24),
            const SizedBox(width: 8),
            Text(context.tr('home_title')),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            onPressed: _navigateToArchived,
            tooltip: context.tr('home_archive'),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: _navigateToAbout,
            tooltip: context.tr('home_settings'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : allItems.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.notifications_off,
                            size: 80, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text(
                          context.tr('home_empty'),
                          style:
                              TextStyle(color: Colors.grey[600], fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          onPressed: _navigateToCreate,
                          icon: const Icon(Icons.add),
                          label: Text(context.tr('home_create')),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: grouped.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (context, groupIndex) {
                      final dateKey = grouped.keys.toList()[groupIndex];
                      final items = grouped[dateKey]!;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Лейбл даты
                          Padding(
                            padding:
                                const EdgeInsets.fromLTRB(16, 16, 16, 4),
                            child: Text(
                              _formatDateLabel(items.first.item.scheduledAt),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey[600],
                              ),
                            ),
                          ),
                          // Карточки
                          ...items.map((groupedItem) {
                            final item = groupedItem.item;
                            final isShown = groupedItem.isShown;
                            final isPast = item.scheduledAt
                                .isBefore(DateTime.now());
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ),
                              child: _NotificationCard(
                                item: item,
                                isShown: isShown,
                                isPast: isPast,
                                onMarkRead: () async {
                                  await _service.markAsRead(item.id);
                                  _loadNotifications();
                                },
                                onDelete: () async {
                                  await _service.deleteNotification(item.id);
                                  _loadNotifications();
                                },
                              ),
                            );
                          }),
                        ],
                      );
                    },
                  ),
      ),
      floatingActionButton: Badge(
        label: _shown.isNotEmpty
            ? Text(_shown.length.toString())
            : const Text(''),
        child: FloatingActionButton.extended(
          onPressed: _navigateToCreate,
          icon: const Icon(Icons.add),
          label: Text(context.tr('home_create')),
        ),
      ),
    );
  }
}

class _GroupedItem {
  final NotificationItem item;
  final bool isShown;
  _GroupedItem(this.item, this.isShown);
}

class _NotificationCard extends StatelessWidget {
  final NotificationItem item;
  final bool isShown;
  final bool isPast;
  final VoidCallback onMarkRead;
  final VoidCallback onDelete;

  const _NotificationCard({
    required this.item,
    required this.isShown,
    required this.isPast,
    required this.onMarkRead,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: isPast ? 0 : 1,
      color: isShown ? Colors.orange[50] : null,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(
                item.title.isEmpty ||
                        item.title == context.tr('create_name_hint')
                    ? context.tr('home_no_title')
                    : item.title,
              ),
              content: Text(
                item.body.isEmpty ? context.tr('home_no_body') : item.body,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(context.tr('about_close')),
                ),
              ],
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Галочка "Прочитано" слева
              InkWell(
                onTap: onMarkRead,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    isShown
                        ? Icons.check_box_outline_blank
                        : Icons.check_box_outline_blank,
                    color: isShown
                        ? Colors.orange[700]
                        : Colors.blue[700],
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Время
              SizedBox(
                width: 48,
                child: Text(
                  '${item.scheduledAt.hour.toString().padLeft(2, '0')}:'
                  '${item.scheduledAt.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isShown
                        ? Colors.orange[700]
                        : (isPast ? Colors.orange[700] : Colors.blue[700]),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Название и текст
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title.isEmpty ||
                              item.title ==
                                  context.tr('create_name_hint')
                          ? context.tr('home_no_title')
                          : item.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    if (item.body.isNotEmpty)
                      Text(
                        item.body,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[700],
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (item.body.isEmpty)
                      Text(
                        context.tr('home_no_body'),
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[500],
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    if (item.repeatEnabled) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.repeat,
                              size: 12, color: Colors.green[700]),
                          const SizedBox(width: 4),
                          Text(
                            context.tr('home_repeat',
                                namedArgs: {
                                  'n': item.repeatIntervalMinutes.toString()
                                }),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.green[700],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              // Меню справа
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, size: 20, color: Colors.red),
                        const SizedBox(width: 8),
                        Text(context.tr('home_delete')),
                      ],
                    ),
                  ),
                ],
                icon:
                    Icon(Icons.more_vert, size: 20, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
