import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:untitled/common/api_service/api_service.dart';
import 'package:untitled/common/api_service/room_service.dart';
import 'package:untitled/common/managers/firebase_notification_manager.dart';
import 'package:untitled/models/room_member_model.dart';
import 'package:untitled/utilities/params.dart';
import 'package:untitled/utilities/web_service.dart';

class NotificationService {
  static var shared = NotificationService();

  Map<String, dynamic> _buildData({
    required String title,
    required String body,
    String? conversationId,
  }) {
    // FCM HTTP v1 only accepts string values in `data`, so omit null fields.
    return <String, dynamic>{
      "body": body,
      "title": title,
      if (conversationId != null && conversationId.isNotEmpty) Param.conversationId: conversationId,
    };
  }

  void sendToSingleUser({
    String? token,
    num? deviceType,
    required String title,
    required String body,
    String? conversationId,
  }) {
    if (token == null || token.isEmpty || token == 'No Token') {
      return;
    }
    bool isIOS = deviceType == 1;
    final data = _buildData(title: title, body: body, conversationId: conversationId);

    Map<String, dynamic> messageData = {
      "token": token,
      "data": data,
      if (isIOS) ...{
        "notification": {"body": body, "title": title},
        "apns": {
          "payload": {
            "aps": {"sound": "default"}
          }
        },
      } else ...{
        // High priority is required for data-only messages to reach the app
        // when it is in background or terminated.
        "android": {"priority": "high"},
      },
    };

    commonSend({"message": messageData});
  }

  void sendToTopic({
    String? topic,
    required String title,
    required String body,
    required String conversationId,
  }) {
    final data = _buildData(title: title, body: body, conversationId: conversationId);

    Map<String, dynamic> androidMessage = {
      "topic": '${topic}_android',
      "data": data,
      "android": {"priority": "high"},
    };
    commonSend({"message": androidMessage});

    Map<String, dynamic> iosMessage = {
      "topic": '${topic}_ios',
      "data": data,
      "notification": {"body": body, "title": title},
      "apns": {
        "payload": {
          "aps": {"sound": "default"}
        }
      },
    };
    commonSend({"message": iosMessage});
  }

  void commonSend(Map<String, dynamic> inputData) {
    final headers = Map<String, String>.from(ApiService.shared.header)
      ..['Content-Type'] = 'application/json';
    http
        .post(Uri.parse(WebService.pushNotificationToSingleUser), headers: headers, body: json.encode(inputData))
        .then((value) {
      print(value.body);
    }).catchError((error) {
      print('Push notification request failed: $error');
    });
  }

  void getMyRooms(Function(List<RoomMember> rooms) completion) {
    RoomService.shared.fetchRoomsIAmIn((rooms) {
      completion(rooms);
    });
  }

  void subscribeToAllMyRoom() {
    getMyRooms((rooms) {
      for (var element in rooms) {
        if (element.isMute == 0) {
          FirebaseNotificationManager.shared.subscribeToTopic('room_${element.roomId ?? 0}');
        }
      }
    });
  }

  void unsubscribeToAllMyRoom() {
    getMyRooms((rooms) {
      for (var element in rooms) {
        FirebaseNotificationManager.shared.unsubscribeToTopic('room_${element.roomId ?? 0}');
      }
    });
  }
}
