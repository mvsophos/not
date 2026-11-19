/// Константы приложения
class AppConstants {
  static const String appName = 'Not Manager';
  static const String defaultNotificationTitle = 'Напоминание';
  static const int autoDeleteDays = 7;

  /// Суммарная длительность спамовых уведомлений (в минутах).
  ///
  /// Спамовое уведомление присылается с интервалом, выбранным пользователем,
  /// начиная с момента срабатывания исходного уведомления. Когда с этого
  /// момента проходит spamDurationMinutes минут, спам прекращается
  /// автоматически, даже если уведомление так и не отмечено выполненным.
  static const int spamDurationMinutes = 60;
}
