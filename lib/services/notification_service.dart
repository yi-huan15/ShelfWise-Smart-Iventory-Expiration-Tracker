import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/product.dart';

/// Local (offline-capable) expiry alerts. For every product we schedule:
///   1) an "approaching expiry" alert [alertDays] before the date, and
///   2) an "expires today" alert on the date, both at 09:00 local time.
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _summaryShown = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'expiry_alerts', 'Expiry alerts',
      channelDescription: 'Alerts for products that are about to expire',
      importance: Importance.high, priority: Priority.high,
    ),
  );

  Future<void> init() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kuching'));
    await _plugin.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
  }

  int _id(String uuid, int slot) => ((uuid.hashCode & 0x1fffffff) * 2) + slot;

  Future<void> _schedule(int id, String title, String body, DateTime day, int hour) async {
    final when = tz.TZDateTime(tz.local, day.year, day.month, day.day, hour);
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
    await _plugin.zonedSchedule(
      id, title, body, when, _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> reschedule(List<Product> products, int alertDays) async {
    await _plugin.cancelAll();
    for (final p in products) {
      final d = p.expiryDate;
      await _schedule(_id(p.id, 0), 'Expiring soon: ${p.name}',
          '${p.quantity} ${p.unit} expire in $alertDays day(s). Discount, use or donate them.',
          d.subtract(Duration(days: alertDays)), 9);
      await _schedule(_id(p.id, 1), 'Expires today: ${p.name}',
          'Remove ${p.quantity} ${p.unit} from the shelf today.', d, 9);
    }
    await _showSummary(products, alertDays);
  }

  /// One immediate summary per app launch.
  Future<void> _showSummary(List<Product> products, int alertDays) async {
    if (_summaryShown) return;
    final stocked = products.where((p) => p.quantity > 0);
    final expired = stocked.where((p) => p.daysLeft < 0).length;
    final soon = stocked.where((p) => p.daysLeft >= 0 && p.daysLeft <= alertDays).length;
    if (expired + soon == 0) return;
    _summaryShown = true;
    await _plugin.show((1 << 30) + 1, 'ShelfWise expiry check',
        '$expired expired, $soon expiring within $alertDays day(s).', _details);
  }

  Future<void> cancelAll() => _plugin.cancelAll();
}
