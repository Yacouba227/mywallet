import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Identifiants fixes des notifications programmées.
abstract final class NotificationIds {
  static const daily = 1;

  /// Jours de paie : 10, 11, 12 (les trois prochains cycles).
  static const paydayBase = 10;
  static const paydayCount = 3;
  static const budget = 20;
}

/// Canal Android d'une notification.
enum NotificationChannel {
  reminders('reminders', 'Rappels', 'Jour de paie et saisie des dépenses'),
  budget('budget', 'Alertes budget', 'Budgets presque épuisés ou dépassés');

  const NotificationChannel(this.id, this.label, this.description);

  final String id;
  final String label;
  final String description;
}

/// Notifications locales programmées (aucun serveur).
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get isReady => _ready;

  Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      // Les rappels ponctuels restent justes (instant absolu) ; seul le
      // rappel quotidien pourrait être décalé.
      debugPrint('Fuseau horaire introuvable : $e');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  /// Demande l'autorisation d'afficher des notifications (Android 13+, iOS).
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ?? false;
    }
    if (Platform.isIOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return false;
  }

  /// Programme une notification à [when] (heure locale).
  /// Avec [dailyRepeat], elle se répète chaque jour à la même heure.
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    required NotificationChannel channel,
    bool dailyRepeat = false,
  }) async {
    if (!_ready) return;
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(when, tz.local),
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.label,
          channelDescription: channel.description,
          importance: channel == NotificationChannel.budget
              ? Importance.high
              : Importance.defaultImportance,
          styleInformation: BigTextStyleInformation(body),
          color: const Color(0xFF3F5BD6),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      // Sans alarme exacte : pas d'autorisation spéciale à demander.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: dailyRepeat ? DateTimeComponents.time : null,
    );
  }

  Future<void> cancel(int id) async {
    if (_ready) await _plugin.cancel(id: id);
  }
}
