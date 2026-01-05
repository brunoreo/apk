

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
    final dynamic locationResult = await FlutterTimezone.getLocalTimezone();
    String timeZoneName = locationResult.toString();
    
    if (timeZoneName == 'UTC' || timeZoneName == 'Etc/UTC') {
      final int offset = DateTime.now().timeZoneOffset.inHours;
      if (offset == 1) {
        timeZoneName = 'Africa/Lagos'; 
      }
    }

    tz.setLocalLocation(tz.getLocation(timeZoneName));
    print("✅ Timezone locked to: $timeZoneName");
  } catch (e) {
    tz.setLocalLocation(tz.getLocation('Africa/Lagos'));
    print("⚠️ Fallback to Africa/Lagos applied");
  }

  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  await flutterLocalNotificationsPlugin.initialize(
    const InitializationSettings(android: androidSettings),
  );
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

  // --- 1. MAIN NOTIFICATION (Due Time) ---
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

  // --- 2. 10 MINUTE WARNING ---
  final tenMinBefore = scheduled.subtract(const Duration(minutes: 10));
  if (tenMinBefore.isAfter(now)) {
    await flutterLocalNotificationsPlugin.zonedSchedule(
      id + 100, // Unique ID so it doesn't overwrite the main one
      "Reminder",
      "10 minutes until $medicationName is due",
      tenMinBefore,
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
  }

  // --- 3. 5 MINUTE WARNING ---
  final fiveMinBefore = scheduled.subtract(const Duration(minutes: 5));
  if (fiveMinBefore.isAfter(now)) {
    await flutterLocalNotificationsPlugin.zonedSchedule(
      id + 200, // Unique ID so it doesn't overwrite the others
      "Reminder",
      "5 minutes until $medicationName is due",
      fiveMinBefore,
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
  }

  print("🚨 Scheduled $medicationName (and warnings) for $scheduled");
}

/// ---------------- UPDATED FOR LOCAL_ID ----------------
Future<void> scheduleTodayNotifications(List meds) async {
  for (final med in meds) {
    String timesRaw = med["times"] ?? "";
    if (timesRaw.isEmpty) continue;

    List<String> timesList = timesRaw.split(',').map((e) => e.trim()).toList();

    for (final time in timesList) {
      final int baseId = (med["local_id"].toString().hashCode + time.hashCode).abs();
      
      await scheduleAlarm(
        id: baseId,
        medicationName: med["medication_name"],
        time: time,
      );
    }
  }
}