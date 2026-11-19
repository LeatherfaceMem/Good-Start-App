import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'study.dart';
import 'visuals.dart';

class StudyReminders {
  static final instance = StudyReminders();
  static const reminderId = 1;
  final plugin = FlutterLocalNotificationsPlugin();

  late final ready = plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_study_reminder'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );

  Future<bool> requestPermission() async {
    await ready;
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.areNotificationsEnabled() == true ||
          await android.requestNotificationsPermission() == true;
    }
    final apple = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await apple?.requestPermissions(alert: true, sound: true) == true;
  }

  Future<void> cancel() async {
    await ready;
    await plugin.cancel(id: reminderId);
  }

  Future<void> schedule(Words t, TimeOfDay time) async {
    await ready;
    tz_data.initializeTimeZones();
    final zone = tz.getLocation(
      (await FlutterTimezone.getLocalTimezone()).identifier,
    );
    final now = tz.TZDateTime.now(zone);
    var date = tz.TZDateTime(
      zone,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (!date.isAfter(now)) {
      date = tz.TZDateTime(
        zone,
        now.year,
        now.month,
        now.day + 1,
        time.hour,
        time.minute,
      );
    }
    await plugin.zonedSchedule(
      id: reminderId,
      title: 'Good Start',
      body: t(
        'Մի քանի րոպե հատկացրու վարորդական տեսությանը։',
        'Удели несколько минут теории вождения.',
        'Take a few minutes to practice your driving theory.',
      ),
      scheduledDate: date,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'study_reminders',
          t('Ուսման հիշեցումներ', 'Напоминания об учёбе', 'Study reminders'),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}

class ReminderSettings extends StatefulWidget {
  const ReminderSettings({super.key, required this.study});
  final Study study;
  @override
  State<ReminderSettings> createState() => _ReminderSettingsState();
}

class _ReminderSettingsState extends State<ReminderSettings> {
  bool busy = false;
  Study get study => widget.study;
  Words get t => Words(study);
  TimeOfDay get time => TimeOfDay(
    hour: (study.settings['reminderTime'] as int? ?? 1140) ~/ 60,
    minute: (study.settings['reminderTime'] as int? ?? 1140) % 60,
  );
  bool get enabled => study.settings['reminders'] == true;

  Future<void> update(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
    } on Exception {
      if (mounted) {
        message(
          t(
            'Չհաջողվեց փոխել հիշեցումը։',
            'Не удалось изменить напоминание.',
            'Could not update the reminder.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        SwitchListTile(
          title: Text(
            t(
              'Ամենօրյա հիշեցում',
              'Ежедневное напоминание',
              'Daily study reminder',
            ),
          ),
          value: enabled,
          onChanged: busy
              ? null
              : (value) => update(() async {
                  final reminders = StudyReminders.instance;
                  if (value) {
                    if (!await reminders.requestPermission()) {
                      if (mounted) {
                        message(
                          t(
                            'Թույլատրիր ծանուցումները սարքի կարգավորումներում։',
                            'Разреши уведомления в настройках устройства.',
                            'Allow notifications in your device settings.',
                          ),
                        );
                      }
                      return;
                    }
                    await reminders.schedule(t, time);
                  } else {
                    await reminders.cancel();
                  }
                  await study.setting('reminders', value);
                }),
        ),
        if (enabled)
          ListTile(
            title: Text(
              t('Հիշեցման ժամը', 'Время напоминания', 'Reminder time'),
            ),
            trailing: Text(time.format(context)),
            onTap: busy
                ? null
                : () async {
                    final selected = await showTimePicker(
                      context: context,
                      initialTime: time,
                    );
                    if (selected == null || !mounted) return;
                    await update(() async {
                      await StudyReminders.instance.schedule(t, selected);
                      await study.setting(
                        'reminderTime',
                        selected.hour * 60 + selected.minute,
                      );
                    });
                  },
          ),
      ],
    ),
  );
}
