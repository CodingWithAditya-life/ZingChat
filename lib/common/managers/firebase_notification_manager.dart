import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:untitled/common/api_service/user_service.dart';
import 'package:untitled/common/managers/logger.dart';
import 'package:untitled/common/managers/session_manager.dart';
import 'package:untitled/utilities/const.dart';
import 'package:untitled/utilities/params.dart';

class FirebaseNotificationManager {
  static var shared = FirebaseNotificationManager();
  FirebaseMessaging firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

  AndroidNotificationChannel channel = AndroidNotificationChannel(
      'zingchat', // id
      'ZingChat Notification', // title
      playSound: true,
      enableLights: true,
      enableVibration: true,
      importance: Importance.max);

  String newMessageId = '';
  bool _isInitialized = false;
  bool _isPluginInitialized = false;
  bool _isTokenRefreshListening = false;
  bool hasListenerSet = false;

  Future<void> _ensureLocalNotificationsReady() async {
    if (_isPluginInitialized) {
      return;
    }
    var initializationSettingsAndroid = const AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    var initializationSettingsIOS = const DarwinInitializationSettings(
      defaultPresentAlert: true,
      defaultPresentSound: true,
      defaultPresentBadge: false,
    );
    var initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );
    await flutterLocalNotificationsPlugin.initialize(initializationSettings);
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
    _isPluginInitialized = true;
  }

  Future<void> init() async {
    if (_isInitialized) {
      setupListener();
      return;
    }
    _isInitialized = true;

    try {
      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();

      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, sound: true);

      await firebaseMessaging.requestPermission(alert: true, badge: false, sound: true);
      Loggers.success("NOTIFICATION DOOOOOOOOONE");
    } catch (e) {
      Loggers.error('Notification permission error: $e');
    }

    await _ensureLocalNotificationsReady();

    setupListener();
    _listenTokenRefresh();

    getNotificationToken((token) {
      _syncTokenWithServer(token);
    });
    subscribeToTopic(notificationTopic);
  }

  /// Keeps the device token stored on the backend in sync with the current
  /// install, so push notifications reach this device.
  void _syncTokenWithServer(String token) {
    if (token.isEmpty || token == 'No Token') {
      return;
    }
    var user = SessionManager.shared.getUser();
    if (user == null || SessionManager.shared.getUserID() == 0) {
      return;
    }
    if (user.deviceToken == token) {
      return;
    }
    UserService.shared.editProfile(
      deviceToken: token,
      completion: (updatedUser) {
        Loggers.success('Device token synced with server');
      },
    );
  }

  void _listenTokenRefresh() {
    if (_isTokenRefreshListening) {
      return;
    }
    _isTokenRefreshListening = true;
    firebaseMessaging.onTokenRefresh.listen((token) {
      _syncTokenWithServer(token);
    });
  }

  Future<void> showNotification(RemoteMessage message) async {
    await _ensureLocalNotificationsReady();

    final title = (message.data['title'] ?? message.notification?.title ?? '').toString();
    final body = (message.data['body'] ?? message.notification?.body ?? '').toString();
    if (title.isEmpty && body.isEmpty) {
      return;
    }

    final notificationId = message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch.remainder(100000);
    await flutterLocalNotificationsPlugin.show(
      notificationId,
      title,
      body,
      NotificationDetails(
        iOS: const DarwinNotificationDetails(presentSound: true, presentAlert: true, presentBadge: false),
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableLights: true,
          enableVibration: true,
        ),
      ),
    );
  }

  void getNotificationToken(Function(String token) completion) {
    try {
      FirebaseMessaging.instance.getToken().then(
        (value) {
          if (value?.isEmpty == true || value == null) {
            Loggers.error('Token: $value');
            completion('No Token');
          } else {
            Loggers.success('Token: $value');
            completion(value);
          }
        },
        onError: (e) {
          completion('No Token');
        },
      );
    } catch (e) {
      completion('No Token');
    }
  }

  void subscribeToTopic(String topic) async {
    var user = SessionManager.shared.getUser();
    if (user == null || user.isPushNotifications == 1) {
      await firebaseMessaging.subscribeToTopic('${topic}_${Platform.isIOS ? 'ios' : 'android'}').onError((error, stackTrace) {
        print(error);
      });

      if (kDebugMode) await firebaseMessaging.subscribeToTopic('test_${topic}_${Platform.isIOS ? 'ios' : 'android'}');
    }
  }

  void unsubscribeToTopic(String topic) async {
    await firebaseMessaging.unsubscribeFromTopic('${topic}_${Platform.isIOS ? 'ios' : 'android'}');

    if (kDebugMode) await firebaseMessaging.unsubscribeFromTopic('test_${topic}_${Platform.isIOS ? 'ios' : 'android'}');
  }

  void setupListener() async {
    if (hasListenerSet) {
      return;
    }
    hasListenerSet = true;
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print("notification aavi: ${message.toMap()}");

      final conversationId = message.data[Param.conversationId];
      if (conversationId != null && conversationId == SessionManager.shared.getStoredConversation()) {
        print('In Same Chat');
        return;
      }

      final msgId = message.messageId ?? '';
      if (msgId != newMessageId || Platform.isAndroid) {
        newMessageId = msgId;
        print('Notification: $msgId');
        showNotification(message);
      }
    });
  }
}
