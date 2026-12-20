import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../db/app_database.dart';
import 'app_locale.dart';
import 'app_strings.dart';

class ExpiryNotificationService {
  ExpiryNotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static const int _notificationId = 73120;
  static Future<void>? _initFuture;

  static Future<void> initialize() async {
    _initFuture ??= _init();
    await _initFuture;
    // Permission is requested only after an explicit user action.
    await refreshSchedule();
  }

  static Future<void> _init() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings);
    _initialized = true;
    AppLocale.language.addListener(() => refreshSchedule().catchError((_) {}));
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static Future<bool> areEnabled() async {
    final init = _initFuture;
    if (init == null) return true;
    await init;
    return (await _android?.areNotificationsEnabled()) ?? true;
  }

  static Future<bool> requestPermission() async {
    final init = _initFuture;
    if (init == null) return false;
    await init;
    final granted = await _android?.requestNotificationsPermission();
    await refreshSchedule();
    return granted ?? await areEnabled();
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
        ? AppStrings.format('يوجد {a} منتج منتهي و{b} منتج قريب الانتهاء. راجع المخزون.', {'a': expired, 'b': near})
        : expired > 0
            ? AppStrings.format('يوجد {a} منتج منتهي الصلاحية. أوقف بيعه وسوِّ وضعه.', {'a': expired})
            : AppStrings.format('يوجد {b} منتج اقترب موعد انتهاء صلاحيته. راجع المخزون.', {'b': near});
    await _plugin.periodicallyShow(
      _notificationId,
      AppStrings.current('تنبيه صلاحية المخزون'),
      body,
      RepeatInterval.daily,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'expiry_alerts',
          AppStrings.current('تنبيهات صلاحية المخزون'),
          channelDescription: AppStrings.current('تنبيه يومي بالمنتجات المنتهية والقريبة من الانتهاء'),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}
