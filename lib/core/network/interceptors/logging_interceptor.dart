import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../app_config.dart';

/// Logs requests, responses and errors. Only added to the client in dev builds.
class CustomLoggingInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    debugPrint('REQUEST[${options.method}] => ${options.uri}');
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    debugPrint(
        'RESPONSE[${response.statusCode}] <= ${response.requestOptions.uri}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    debugPrint(
        'ERROR[${err.response?.statusCode ?? err.type.name}] <= ${err.requestOptions.uri}');
    handler.next(err);
  }

  static bool get enabled => AppConfig.isDev;
}
