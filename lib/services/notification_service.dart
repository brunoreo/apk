
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

/// ---------------- INITIALIZATION ----------------
Future<void> initNotifications() async {
  tz.initializeTimeZones();

  try {
    // 1. Try to get the real ID from the phone
    final dynamic locationResult = await FlutterTimezone.getLocalTimezone();
    String timeZoneName = locationResult.toString();
    
    // 2. FORCE FIX: If it returns 'UTC' but your phone is actually +1, force a WAT zone
    if (timeZoneName == 'UTC' || timeZoneName == 'Etc/UTC') {
      final int offset = DateTime.now().timeZoneOffset.inHours;
      if (offset == 1) {
        timeZoneName = 'Africa/Lagos'; // Standard UTC+1 zone
      }
    }

    tz.setLocalLocation(tz.getLocation(timeZoneName));
    print("✅ Timezone locked to: $timeZoneName");
  } catch (e) {
    // Fallback for West Africa if everything fails
    tz.setLocalLocation(tz.getLocation('Africa/Lagos'));
    print("⚠️ Fallback to Africa/Lagos applied");
  }

  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  await flutterLocalNotificationsPlugin.initialize(
    const InitializationSettings(android: androidSettings),
  );
}

/// ---------------- TEST 2-MINUTE NOTIFICATION ----------------
Future<void> testScheduledNotification() async {
  final now = tz.TZDateTime.now(tz.local);
  final scheduled = now.add(const Duration(minutes: 2));

  await flutterLocalNotificationsPlugin.zonedSchedule(
    99999,
    "Scheduled Test",
    "Firing at local time: ${scheduled.hour}:${scheduled.minute}",
    scheduled,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'test_channel',
        'Test Notifications',
        importance: Importance.max,
        priority: Priority.high,
      ),
    ),
    androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
  );

  print("⏰ TERMINAL LOG: $scheduled");
}

/// ---------------- MEDICATION DUE ----------------
Future<void> scheduleAlarm({
  required int id,
  required String medicationName,
  required String time, // HH:mm
}) async {
  final now = tz.TZDateTime.now(tz.local);
  final parts = time.split(":");
  final hour = int.parse(parts[0]);
  final minute = int.parse(parts[1]);

  var scheduled = tz.TZDateTime(
    tz.local,
    now.year,
    now.month,
    now.day,
    hour,
    minute,
  );

  if (scheduled.isBefore(now)) {
    scheduled = scheduled.add(const Duration(days: 1));
  }

  await flutterLocalNotificationsPlugin.zonedSchedule(
    id,
    "Medication Due",
    "Time to take $medicationName",
    scheduled,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'med_alarm_channel',
        'Alarms',
        importance: Importance.max,
        priority: Priority.high,
      ),
    ),
    androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
  );

  print("🚨 Scheduled $medicationName for $scheduled");
}

/// ---------------- UPDATED FOR LOCAL_ID ----------------
Future<void> scheduleTodayNotifications(List meds) async {
  for (final med in meds) {
    String timesRaw = med["times"] ?? "";
    if (timesRaw.isEmpty) continue;

    List<String> timesList = timesRaw.split(',').map((e) => e.trim()).toList();

    for (final time in timesList) {
      // Using local_id here to match your UUID setup
      final int baseId = (med["local_id"].toString().hashCode + time.hashCode).abs();
      
      await scheduleAlarm(
        id: baseId,
        medicationName: med["medication_name"],
        time: time,
      );
    }
  }
}