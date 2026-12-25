import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:untitled/common/api_service/api_service.dart';
import 'package:untitled/common/managers/logger.dart';
import 'package:untitled/common/managers/session_manager.dart';
import 'package:untitled/models/agora_token_model.dart';
import 'package:untitled/models/agora_users_model.dart';
import 'package:untitled/models/faq_categories_model.dart';
import 'package:untitled/models/notification_model.dart';
import 'package:untitled/models/setting_model.dart';
import 'package:untitled/models/user_notification_model.dart';
import 'package:untitled/utilities/const.dart';
import 'package:untitled/utilities/params.dart';
import 'package:untitled/utilities/web_service.dart';

class CommonService {
  static var shared = CommonService();

  void fetchGlobalSettings(Function(bool) completion) {
    ApiService.shared.call(
      url: WebService.fetchSetting,
      completion: (p0) {
        var setting = SettingModel.fromJson(p0).data;
        if (setting != null) {
          SessionManager.shared.setSettings(setting);
          completion(true);
        }
      },
    );
  }

  /// Returns null when the Agora REST API could not be reached or rejected
  /// the request, so callers can avoid blocking the user on a failed check.
  Future<AgoraUsersModel?> agoraListStreamingCheck(String channelName, String authToken, String agoraAppId) async {
    try {
      http.Response response = await http
          .get(
            Uri.parse('https://api.agora.io/dev/v1/channel/user/$agoraAppId/$channelName'),
            headers: {'Authorization': 'Basic $authToken'},
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        Loggers.error('Agora channel check failed (${response.statusCode}): ${response.body}');
        return null;
      }
      var decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return AgoraUsersModel.fromJson(decoded);
    } catch (e) {
      Loggers.error('Agora channel check error: $e');
      return null;
    }
  }

  Future<void> fetchPlatformNotification(int start, Function(List<PlatformNotification> notifications) completion) async {
    var param = {Param.start: start, Param.limit: Limits.pagination};
    await ApiService.shared.call(
      url: WebService.fetchPlatformNotification,
      param: param,
      completion: (response) {
        var notifications = NotificationModel.fromJson(response).data;
        if (notifications != null) {
          completion(notifications);
        }
      },
    );
  }

  Future<void> generateAgoraToken({
    required String channelName,
    required Function(String) completion,
    Function(String)? onError,
  }) async {
    var param = {Param.channelName: channelName};
    try {
      await ApiService.shared.call(
        url: WebService.generateAgoraToken,
        param: param,
        completion: (response) {
          var model = AgoraTokenModel.fromJson(response);
          var token = model.token;
          if (model.status == true && token != null && token.isNotEmpty) {
            completion(token);
          } else {
            onError?.call(model.message ?? 'Failed to generate Agora token');
          }
        },
      );
    } catch (e) {
      onError?.call(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> fetchUserNotifications(int start, Function(List<UserNotification> notifications) completion) async {
    var param = {Param.start: start, Param.limit: Limits.pagination, Param.myUserId: SessionManager.shared.getUserID()};
    await ApiService.shared.call(
      url: WebService.fetchUserNotification,
      param: param,
      completion: (response) {
        var notifications = UserNotificationModel.fromJson(response).data;
        if (notifications != null) {
          completion(notifications);
        }
      },
    );
  }

  void fetchFAQs(Function(List<FAQsCategory> categories) completion) {
    ApiService.shared.call(
      url: WebService.fetchFAQs,
      completion: (response) {
        var categories = FaqCategoriesModel.fromJson(response).data;
        if (categories != null) {
          completion(categories);
        }
      },
    );
  }
}
