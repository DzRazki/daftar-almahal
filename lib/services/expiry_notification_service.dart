import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../db/app_database.dart';

class ExpiryNotificationService {
  ExpiryNotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static const int _notificationId = 73120;

  static Future<void> initialize() async {
    if (!_initialized) {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(settings);
      _initialized = true;
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    }
    await refreshSchedule();
  }

  static Future<void> refreshSchedule() async {
    if (!_initialized) return;
    final settings = await AppDatabase.instance.getExpirySettings();
    final enabled = (settings['daily_notification'] as num).toInt() == 1;
    if (!enabled) {
      await _plugin.cancel(_notificationId);
      return;
    }
    final alerts = await AppDatabase.instance.getExpiryAlerts();
    if (alerts.isEmpty) {
      await _plugin.cancel(_notificationId);
      return;
    }
    final expired = alerts.where((row) => ((row['days_left'] as num?)?.toInt() ?? 0) < 0).length;
    final near = alerts.length - expired;
    final body = expired > 0 && near > 0
        ? 'يوجد $expired منتج منتهي و$near منتج قريب الانتهاء. راجع المخزون.'
        : expired > 0
            ? 'يوجد $expired منتج منتهي الصلاحية. أوقف بيعه وسوِّ وضعه.'
            : 'يوجد $near منتج اقترب موعد انتهاء صلاحيته. راجع المخزون.';
    await _plugin.periodicallyShow(
      _notificationId,
      'تنبيه صلاحية المخزون',
      body,
      RepeatInterval.daily,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'expiry_alerts',
          'تنبيهات صلاحية المخزون',
          channelDescription: 'تنبيه يومي بالمنتجات المنتهية والقريبة من الانتهاء',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}
