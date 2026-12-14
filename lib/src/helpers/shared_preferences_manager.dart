import 'dart:convert';

import 'package:chucker_flutter/src/localization/localization.dart';
import 'package:chucker_flutter/src/models/api_response.dart';
import 'package:chucker_flutter/src/models/settings.dart';
import 'package:chucker_flutter/src/view/helper/chucker_ui_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

///[SharedPreferencesManager] handles storage of chucker data on user's disk
class SharedPreferencesManager {
  SharedPreferencesManager._(bool initData) {
    if (initData) {
      getSettings();
    }
  }

  static SharedPreferencesManager? _sharedPreferencesManager;

  ///[getInstance] returns the singleton object of [SharedPreferencesManager]
  // ignore: prefer_constructors_over_static_methods
  static SharedPreferencesManager getInstance({bool initData = true}) {
    return _sharedPreferencesManager ??= SharedPreferencesManager._(initData);
  }

  static const String _kApiResponses = 'api_responses';
  static const String _kSettings = 'chucker_settings';

  /// Reads, changes and writes the saved list with no `await` in between, so
  /// concurrent requests cannot overwrite each other's records.
  /// [SharedPreferences] reads and updates its cache synchronously.
  Future<void> _update(
    List<ApiResponse> Function(List<ApiResponse> apis) change,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final apis = change(_decode(preferences.getString(_kApiResponses)));
    await preferences.setString(_kApiResponses, jsonEncode(apis));
  }

  static List<ApiResponse> _decode(String? json) {
    if (json == null) {
      return [];
    }
    return (jsonDecode(json) as List<dynamic>)
        .map((item) => ApiResponse.fromJson(item as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => b.requestTime.compareTo(a.requestTime));
  }

  ///[addApiResponse] sets an API response to local disk
  Future<void> addApiResponse(ApiResponse apiResponse) async {
    final threshold = ChuckerUiHelper.settings.apiThresholds;
    if (threshold <= 0) {
      return;
    }
    // Newest first; keeping only the newest `threshold - 1` also trims the
    // list when the threshold was lowered after records were saved.
    await _update(
      (apis) => [...apis.take(threshold - 1), apiResponse],
    );
  }

  ///[getAllApiResponses] returns all api responses saved in local disk
  Future<List<ApiResponse>> getAllApiResponses() async {
    final apiResponses = List<ApiResponse>.empty(growable: true);

    final preferences = await SharedPreferences.getInstance();

    final json = preferences.getString(_kApiResponses);

    if (json == null) {
      return apiResponses;
    }

    final list = jsonDecode(json) as List<dynamic>;

    for (final item in list) {
      apiResponses.add(ApiResponse.fromJson(item as Map<String, dynamic>));
    }

    apiResponses.sort((a, b) => b.requestTime.compareTo(a.requestTime));
    return apiResponses;
  }

  ///[deleteAnApi] deletes an api record from local disk
  Future<void> deleteAnApi(String dateTime) => _update(
        (apis) =>
            apis..removeWhere((e) => e.requestTime.toString() == dateTime),
      );

  ///[deleteAnApi] deletes an api record from local disk
  Future<void> deleteSelected(List<String> dateTimes) => _update(
        (apis) => apis
          ..removeWhere((e) => dateTimes.contains(e.requestTime.toString())),
      );

  ///[setSettings] saves the chucker settings in user's disk
  Future<void> setSettings(Settings settings) async {
    final preferences = await SharedPreferences.getInstance();

    await preferences.setString(
      _kSettings,
      jsonEncode(settings),
    );

    ChuckerUiHelper.settings = settings;
  }

  ///[getSettings] gets the chucker settings from user's disk
  Future<Settings> getSettings() async {
    final preferences = await SharedPreferences.getInstance();

    var settings = Settings.defaultObject();

    final jsonString = preferences.getString(_kSettings);

    if (jsonString == null) {
      return settings;
    }

    final json = jsonDecode(jsonString);

    settings = Settings.fromJson(json as Map<String, dynamic>);

    ChuckerUiHelper.settings = settings;
    Localization.updateLocalization(ChuckerUiHelper.settings.language);
    return settings;
  }

  ///[getAllApiResponses] returns single api response at given time
  Future<ApiResponse> getApiResponse(DateTime time) async {
    final apiResponses = List<ApiResponse>.empty(growable: true);

    final preferences = await SharedPreferences.getInstance();

    final json = preferences.getString(_kApiResponses);

    if (json == null) {
      return ApiResponse.mock();
    }

    final list = jsonDecode(json) as List<dynamic>;

    for (final item in list) {
      apiResponses.add(ApiResponse.fromJson(item as Map<String, dynamic>));
    }

    return apiResponses.firstWhere(
      (api) => api.requestTime.compareTo(time) == 0,
      orElse: () => apiResponses.first,
    );
  }
}
