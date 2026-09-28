import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/services/notification_service.dart';
import 'package:secretary_bird/pages/create_page.dart';
import 'package:secretary_bird/pages/archived_page.dart';
import 'package:secretary_bird/pages/about_page.dart';
import 'package:secretary_bird/utils/app_theme_config.dart';
import 'package:secretary_bird/utils/theme_loader.dart';
import 'package:secretary_bird/utils/app_language_config.dart';

class HomePage extends StatefulWidget {
  final VoidCallback onThemeChanged;
  final Function(BuildContext) onLanguageChanged;
  final AppThemeColor themeColor;
  final AppLanguage language;
  final ThemeColors themeColors;
  const HomePage({
    super.key,
    required this.onThemeChanged,
    required this.onLanguageChanged,
    required this.themeColor,
    required this.language,
    required this.themeColors,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final NotificationService _service;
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
    _service = await NotificationService.getInstance();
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
      MaterialPageRoute(
        builder: (_) => AboutPage(
          onThemeChanged: widget.onThemeChanged,
          onLanguageChanged: (ctx) => widget.onLanguageChanged(ctx),
          themeColor: widget.themeColor,
          language: widget.language,
          themeColors: widget.themeColors,
        ),
      ),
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

    final allItems = [..._scheduled, ..._shown];

    // Группируем спам-копии по родительскому уведомлению
    final spamGroups = <int, List<NotificationItem>>{};
    final nonSpamItems = <NotificationItem>[];
    for (final item in allItems) {
      if (item.parentNotificationId > 0) {
        spamGroups.putIfAbsent(item.parentNotificationId, () => []).add(item);
      } else {
        nonSpamItems.add(item);
      }
    }

    final grouped = <String, List<_GroupedItem>>{};
    for (final item in nonSpamItems) {
      final dateKey = _formatDate(item.scheduledAt);
      final isShown = _shown.contains(item);
      grouped.putIfAbsent(dateKey, () => []).add(_GroupedItem(item, isShown));
    }

    // Добавляем группы спама как отдельные элементы
    for (final group in spamGroups.values) {
      if (group.isEmpty) continue;
      // Используем время первой копии как дату группировки
      final firstCopy = group.first;
      final dateKey = _formatDate(firstCopy.scheduledAt);
      final isShown = group.any((item) => _shown.contains(item));
      grouped.putIfAbsent(dateKey, () => []).add(_GroupedItem(firstCopy, isShown, spamCopies: group));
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
                : Column(
                    children: [
                      if (_shown.isNotEmpty)
                        Container(
                          width: double.infinity,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? widget.themeColors.shownDark
                              : widget.themeColors.shownLight,
                          child: ListTile(
                            leading: const Icon(Icons.check_circle,
                                color: Colors.orange),
                            title: Text(
                              context.tr('home_archive_all'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              context.tr('home_archive_all_count',
                                  namedArgs: {
                                    'n': _shown.length.toString()
                                  }),
                              style: const TextStyle(fontSize: 12),
                            ),
                            onTap: () async {
                              await _service.archiveAllShown();
                              _loadNotifications();
                            },
                          ),
                        ),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                              8, 8, 8, 80),
                          itemCount: grouped.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 4),
                          itemBuilder: (context, groupIndex) {
                            final dateKey =
                                grouped.keys.toList()[groupIndex];
                            final items = grouped[dateKey]!;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      16, 16, 16, 4),
                                  child: Text(
                                    _formatDateLabel(
                                        items.first.item.scheduledAt),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                ),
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
                                      themeColors: widget.themeColors,
                                      spamCopies: groupedItem.spamCopies,
                                      onEdit: () {
                                        // Кнопка редактирования теперь в диалоговом окне
                                      },
                                      onArchive: () async {
                                        await _service.archiveOneTime(item.id);
                                        _loadNotifications();
                                      },
                                      onReload: () async {
                                        await _service.reloadNotification(item.id);
                                        _loadNotifications();
                                      },
                                      onDelete: () async {
                                        await _service
                                            .deleteNotification(item.id);
                                        _loadNotifications();
                                      },
                                    ),
                                  );
                                }),
                              ],
                            );
                          },
                          // Отступ снизу чтобы последний элемент не перекрывался FAB
                          addAutomaticKeepAlives: true,
                          addRepaintBoundaries: true,
                          addSemanticIndexes: true,
                        ),
                      ),
                    ],
                  ),
      ),
      floatingActionButton: SafeArea(
        child: Badge(
          label: _shown.isNotEmpty
              ? Text(_shown.length.toString())
              : const Text(''),
          child: FloatingActionButton.extended(
            onPressed: _navigateToCreate,
            icon: const Icon(Icons.add),
            label: Text(context.tr('home_create')),
          ),
        ),
      ),
    );
  }
}

class _GroupedItem {
  final NotificationItem item;
  final bool isShown;
  final List<NotificationItem>? spamCopies;
  _GroupedItem(this.item, this.isShown, {this.spamCopies});
}

class _NotificationCard extends StatelessWidget {
  final NotificationItem item;
  final bool isShown;
  final bool isPast;
  final ThemeColors themeColors;
  final List<NotificationItem>? spamCopies;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback onReload;
  final VoidCallback onDelete;

  const _NotificationCard({
    required this.item,
    required this.isShown,
    required this.isPast,
    required this.themeColors,
    required this.onEdit,
    required this.onArchive,
    required this.onReload,
    required this.onDelete,
    this.spamCopies,
  });

  @override
  Widget build(BuildContext context) {
    final shownColor = Theme.of(context).brightness == Brightness.dark
        ? themeColors.shownDark
        : themeColors.shownLight;
    return Card(
      elevation: isPast ? 0 : 1,
      color: isShown ? shownColor : null,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.title.isEmpty ||
                              item.title ==
                                  context.tr('create_name_hint')
                          ? context.tr('home_no_title')
                          : item.title,
                    ),
                  ),
                  // Кнопка редактирования в правом верхнем углу
                  IconButton(
                    icon: const Icon(Icons.edit, size: 20),
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CreatePage(
                            initialItem: item,
                          ),
                        ),
                      ).then((_) => onDelete());
                    },
                    tooltip: context.tr('create_edit_title'),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.body.isEmpty ? context.tr('home_no_body') : item.body,
                  ),
                  if (spamCopies != null && spamCopies!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${spamCopies!.length} копий',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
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
              // Кнопка: галочка для одноразовых, reload для регулярных
              InkWell(
                onTap: item.hasRepeat ? onReload : onArchive,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    item.hasRepeat
                        ? Icons.refresh
                        : Icons.check_box_outline_blank,
                    color: item.hasRepeat
                        ? Colors.blue[700]
                        : Colors.orange[700],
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
                    // Инфо о повторе
                    if (item.hasRepeat) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.schedule,
                              size: 12, color: Colors.blue[700]),
                          const SizedBox(width: 4),
                          Text(
                            context.tr('home_repeat_regular'),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.blue[700],
                            ),
                          ),
                        ],
                      ),
                    ],
                    // Инфо о спаме
                    if (item.hasSpam) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.campaign,
                              size: 12, color: Colors.red[700]),
                          const SizedBox(width: 4),
                          Text(
                            spamCopies != null
                                ? '${spamCopies!.length} копий'
                                : context.tr('home_spam',
                                    namedArgs: {
                                      'n': item.repeatIntervalMinutes.toString()
                                    }),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.red[700],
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
                icon: Icon(Icons.more_vert, size: 20, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
