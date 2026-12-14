import 'package:dio/dio.dart';
import '../../app_config.dart';
import 'interceptors/header_interceptor.dart';
import 'interceptors/logging_interceptor.dart';
import 'interceptors/error_interceptor.dart';
import 'interceptors/retry_interceptor.dart';

/// The single configured Dio client used for Open Food Facts.
class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  late final Dio _dio;

  ApiClient._internal() {
    _dio = Dio(BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      headers: AppConfig.defaultHeaders,
    ));

    // Order matters for errors: retry runs first, and only the final
    // failure reaches the error-mapping interceptor.
    _dio.interceptors.addAll([
      HeaderInterceptor(),
      if (CustomLoggingInterceptor.enabled) CustomLoggingInterceptor(),
      RetryInterceptor(_dio),
      ErrorMappingInterceptor(),
    ]);
  }

  Dio get client => _dio;
}
