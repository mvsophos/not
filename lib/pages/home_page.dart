import 'package:flutter/material.dart';
import 'package:notification_manager/models/notification_item.dart';
import 'package:notification_manager/services/notification_service.dart';
import 'package:notification_manager/pages/create_page.dart';
import 'package:notification_manager/pages/archived_page.dart';
import 'package:notification_manager/pages/about_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final NotificationService _service = NotificationService();
  List<NotificationItem> _upcoming = [];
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
            icon: const Icon(Icons.notifications_off, size: 48, color: Colors.orange),
            title: const Text('Разрешение на уведомления'),
            content: const Text(
              'Приложению нужно разрешение на отправку напоминаний. '
              'Без этого уведомления не будут работать.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Позже'),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final granted = await _service.requestNotificationPermission();
                  if (mounted && !granted) {
                    _showPermissionDeniedDialog();
                  }
                },
                child: const Text('Запросить'),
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
        title: const Text('Не удалось запросить разрешение'),
        content: const Text(
          'Разрешение было отклонено. Вы можете включить его вручную: '
          'Настройки → Приложения → Notification Manager → Уведомления.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadNotifications() async {
    _upcoming = _service.getUpcoming();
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

    if (target == today) return 'Сегодня';
    if (target == tomorrow) return 'Завтра';

    final yesterday = today.subtract(const Duration(days: 1));
    if (target == yesterday) return 'Вчера';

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
              const Text(
                'Notification Manager',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ],
          ),
        ),
      );
    }

    // Группировка по дате
    final grouped = <String, List<NotificationItem>>{};
    for (final item in _upcoming) {
      final dateKey = _formatDate(item.scheduledAt);
      grouped.putIfAbsent(dateKey, () => []).add(item);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notifications, size: 24),
            SizedBox(width: 8),
            Text('Напоминания'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            onPressed: _navigateToArchived,
            tooltip: 'Архив',
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: _navigateToAbout,
            tooltip: 'О приложении',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _upcoming.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.notifications_off, size: 80, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text(
                          'Нет предстоящих уведомлений',
                          style: TextStyle(color: Colors.grey[600], fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          onPressed: _navigateToCreate,
                          icon: const Icon(Icons.add),
                          label: const Text('Создать'),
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
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                            child: Text(
                              _formatDateLabel(items.first.scheduledAt),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey[600],
                              ),
                            ),
                          ),
                          // Карточки
                          ...items.map((item) {
                            final isPast = item.scheduledAt.isBefore(DateTime.now());
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ),
                              child: _NotificationCard(
                                item: item,
                                isPast: isPast,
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _navigateToCreate,
        icon: const Icon(Icons.add),
        label: const Text('Создать'),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final NotificationItem item;
  final bool isPast;
  final VoidCallback onDelete;

  const _NotificationCard({
    required this.item,
    required this.isPast,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: isPast ? 0 : 1,
      color: isPast ? Colors.orange[50] : null,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(
                item.title.isEmpty || item.title == 'Напоминание'
                    ? 'Без названия'
                    : item.title,
              ),
              content: Text(
                item.body.isEmpty ? 'Без текста' : item.body,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Закрыть'),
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
              // Время слева
              SizedBox(
                width: 48,
                child: Text(
                  '${item.scheduledAt.hour.toString().padLeft(2, '0')}:'
                  '${item.scheduledAt.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isPast ? Colors.orange[700] : Colors.blue[700],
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
                      item.title.isEmpty || item.title == 'Напоминание'
                          ? 'Без названия'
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
                        'Без текста',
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
                          Icon(Icons.repeat, size: 12, color: Colors.green[700]),
                          const SizedBox(width: 4),
                          Text(
                            'Повтор каждые ${item.repeatIntervalMinutes} мин',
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
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, size: 20, color: Colors.red),
                        SizedBox(width: 8),
                        Text('Удалить'),
                      ],
                    ),
                  ),
                ],
                icon: Icon(Icons.more_vert, size: 20, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
