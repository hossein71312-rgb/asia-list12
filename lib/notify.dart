// v1.6: local notifications for cheque due dates and weekly customer-debt reminder.
// Local notifications for cheque due dates and debt reminders.
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'main.dart' show cheques, invoices, logErr, money;

const bool notifyOn = true;

final FlutterLocalNotificationsPlugin _np = FlutterLocalNotificationsPlugin();
bool _ready = false;
bool _busy = false;
bool _again = false;

const NotificationDetails _det = NotificationDetails(
  android: AndroidNotificationDetails(
    'due',
    'سررسید و یادآوری',
    channelDescription: 'یادآوری سررسید چک و بدهی مشتریان',
    importance: Importance.high,
    priority: Priority.high,
  ),
);

Future<void> notifyInit() async {
  try {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Tehran'));
    await _np.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    );
    await _np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    _ready = true;
    await notifyRefresh();
  } catch (e, s) {
    logErr(e, s);
  }
}

Future<bool> notifyAllow() async {
  try {
    final r = await _np.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    return r == true;
  } catch (e, s) {
    logErr(e, s);
    return false;
  }
}

Future<void> notifyTest() async {
  try {
    await _np.show(id: 1, title: 'اعلان آزمایشی', body: 'اعلان‌های برنامه درست کار می‌کند', notificationDetails: _det);
  } catch (e, s) {
    logErr(e, s);
  }
}

Future<void> _sched(int id, String title, String body, tz.TZDateTime when, [DateTimeComponents? match]) {
  return _np.zonedSchedule(
    id: id,
    scheduledDate: when,
    notificationDetails: _det,
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    title: title,
    body: body,
    matchDateTimeComponents: match,
  );
}

/// Re-creates all scheduled notifications from the current data.
Future<void> notifyRefresh() async {
  if (!_ready) return;
  if (_busy) {
    _again = true;
    return;
  }
  _busy = true;
  try {
    do {
      _again = false;
      await _np.cancelAll();
      var id = 100;
      final now = tz.TZDateTime.now(tz.local);
      for (final c in cheques) {
        if (c.done) continue;
        final due = tz.TZDateTime(tz.local, c.due.year, c.due.month, c.due.day, 9);
        final what = c.inc ? 'چک دریافتی' : 'چک پرداختی';
        final who = c.party.isEmpty ? '' : ' (${c.party})';
        final body = '$what$who — ${money(c.amt)} تومان';
        final before = due.subtract(const Duration(days: 1));
        if (before.isAfter(now)) await _sched(id++, 'سررسید چک فردا', body, before);
        if (due.isAfter(now)) await _sched(id++, 'سررسید چک امروز', body, due);
      }
      final debt = invoices.where((v) => v.debt > 0).fold<int>(0, (a, v) => a + v.debt);
      if (debt > 0) {
        var d = tz.TZDateTime(tz.local, now.year, now.month, now.day, 9);
        var guard = 0;
        while ((d.weekday != DateTime.saturday || !d.isAfter(now)) && guard < 9) {
          d = d.add(const Duration(days: 1));
          guard++;
        }
        await _sched(1000, 'یادآوری بدهی مشتریان', 'مجموع مانده‌ی بدهی مشتریان: ${money(debt)} تومان', d, DateTimeComponents.dayOfWeekAndTime);
      }
    } while (_again);
  } catch (e, s) {
    logErr(e, s);
  }
  _busy = false;
}

/// ارسال خودکار ناموفق بود (روی ویندوز اعلان‌ها راه‌اندازی نمی‌شوند).
Future<void> notifyOffline() async {
  if (!_ready) return;
  try {
    await _np.show(id: 2, title: 'پست ارسال نشد', body: 'اینترنت (و برای تلگرام فیلترشکن) را روشن کنید و برنامه را باز نگه دارید.', notificationDetails: _det);
  } catch (e, s) {
    logErr(e, s);
  }
}
