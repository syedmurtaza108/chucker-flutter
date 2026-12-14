import 'dart:convert';
import 'dart:developer';

import 'package:chucker_flutter/src/helpers/constants.dart';
import 'package:chucker_flutter/src/helpers/shared_preferences_manager.dart';
import 'package:chucker_flutter/src/models/api_response.dart';
import 'package:chucker_flutter/src/view/helper/chucker_ui_helper.dart';
import 'package:dio/dio.dart';

///[ChuckerDioInterceptor] adds support for `chucker_flutter` in [Dio] library.
class ChuckerDioInterceptor extends Interceptor {
  ///Creates an interceptor that mirrors Dio traffic into Chucker storage.
  ChuckerDioInterceptor();

  /// Key of the request start time in [RequestOptions.extra]. The time is
  /// kept per request: one interceptor serves many concurrent requests, and
  /// the time is also the id of a saved record.
  static const _kRequestTime = 'chucker_request_time';

  DateTime _requestTimeOf(RequestOptions options) {
    final time = options.extra[_kRequestTime];
    return time is DateTime ? time : DateTime.now();
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.extra[_kRequestTime] = DateTime.now();
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    await SharedPreferencesManager.getInstance().getSettings();

    if (!ChuckerFlutter.isDebugMode && !ChuckerFlutter.showOnRelease) {
      handler.next(response);
      return;
    }

    final method = response.requestOptions.method;
    final statusCode = response.statusCode ?? -1;
    final path = response.requestOptions.path;

    ChuckerUiHelper.showNotification(
      method: method,
      statusCode: statusCode,
      path: path,
      requestTime: _requestTimeOf(response.requestOptions),
    );

    await _save(() => _saveResponse(response));

    log('ChuckerFlutter: $method:$path - $statusCode saved.');
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    await SharedPreferencesManager.getInstance().getSettings();

    if (!ChuckerFlutter.isDebugMode && !ChuckerFlutter.showOnRelease) {
      handler.next(err);
      return;
    }
    final method = err.requestOptions.method;
    final statusCode = err.response?.statusCode ?? -1;
    final path = err.requestOptions.path;

    ChuckerUiHelper.showNotification(
      method: method,
      statusCode: statusCode,
      path: path,
      requestTime: _requestTimeOf(err.requestOptions),
    );
    await _save(() => _saveError(err));

    log('ChuckerFlutter: $method:$path - $statusCode saved.');
    handler.next(err);
  }

  /// Saving must never fail the app's request: an error here is only logged.
  Future<void> _save(Future<void> Function() save) async {
    try {
      await save();
    } catch (e, stackTrace) {
      log(
        'ChuckerFlutter: could not save the request.',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// Returns [data] when it can be saved as JSON, else a short text.
  dynamic _savableBody(dynamic data) {
    if (data is ResponseBody) {
      return 'Stream response (not read by Chucker)';
    }
    try {
      jsonEncode(data);
      return data;
    } catch (_) {
      return data.toString();
    }
  }

  Future<void> _saveResponse(Response<dynamic> response) async {
    await SharedPreferencesManager.getInstance().addApiResponse(
      ApiResponse(
        body: _savableBody(response.data),
        path: response.requestOptions.path,
        baseUrl: response.requestOptions.baseUrl,
        method: response.requestOptions.method,
        statusCode: response.statusCode ?? -1,
        connectionTimeout:
            response.requestOptions.connectTimeout?.inMilliseconds ?? 0,
        contentType: response.requestOptions.contentType,
        headers: response.requestOptions.headers.cast<String, dynamic>(),
        responseHeaders: response.headers.map.cast<String, dynamic>(),
        queryParameters:
            response.requestOptions.queryParameters.cast<String, dynamic>(),
        receiveTimeout:
            response.requestOptions.receiveTimeout?.inMilliseconds ?? 0,
        request: _separateFileObjects(response.requestOptions).data,
        requestSize: 2,
        requestTime: _requestTimeOf(response.requestOptions),
        responseSize: 2,
        responseTime: DateTime.now(),
        responseType: response.requestOptions.responseType.name,
        sendTimeout: response.requestOptions.sendTimeout?.inMilliseconds ?? 0,
        checked: false,
        clientLibrary: 'Dio',
      ),
    );
  }

  Future<void> _saveError(DioException response) async {
    await SharedPreferencesManager.getInstance().addApiResponse(
      ApiResponse(
        // No response (timeout, connection error): keep the reason.
        body: response.response != null
            ? _savableBody(response.response!.data)
            : '${response.type.name}: ${response.message ?? response.error}',
        path: response.requestOptions.path,
        baseUrl: response.requestOptions.baseUrl,
        method: response.requestOptions.method,
        statusCode: response.response?.statusCode ?? -1,
        connectionTimeout:
            response.requestOptions.connectTimeout?.inMilliseconds ?? 0,
        contentType: response.requestOptions.contentType,
        headers: response.requestOptions.headers.cast<String, dynamic>(),
        responseHeaders:
            response.response?.headers.map.cast<String, dynamic>() ?? {},
        queryParameters:
            response.requestOptions.queryParameters.cast<String, dynamic>(),
        receiveTimeout:
            response.requestOptions.receiveTimeout?.inMilliseconds ?? 0,
        request: _separateFileObjects(response.requestOptions).data,
        requestSize: 2,
        requestTime: _requestTimeOf(response.requestOptions),
        responseSize: 2,
        responseTime: DateTime.now(),
        responseType: response.requestOptions.responseType.name,
        sendTimeout: response.requestOptions.sendTimeout?.inMilliseconds ?? 0,
        checked: false,
        clientLibrary: 'Dio',
      ),
    );
  }

  RequestOptions _separateFileObjects(RequestOptions request) {
    if (request.data is! FormData) {
      return request;
    }

    final formData = request.data as FormData;
    final formFields = formData.fields.map((e) => {e.key: e.value}).toList()
      ..addAll(
        formData.files.map((e) => {e.key: e.value.filename ?? emptyString}),
      );
    return RequestOptions(path: request.path, data: formFields);
  }
}
