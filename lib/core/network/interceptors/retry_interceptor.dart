import 'dart:math';
import 'package:dio/dio.dart';
import '../../../app_config.dart';

/// Retries timeouts and 5xx responses with exponential backoff
/// (500 ms, 1 s, 2 s, ...).
class RetryInterceptor extends Interceptor {
  final Dio dio;
  final int maxRetries;
  final Duration baseDelay;

  RetryInterceptor(
    this.dio, {
    this.maxRetries = AppConfig.maxRetries,
    this.baseDelay = const Duration(milliseconds: 500),
  });

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final attempt = (err.requestOptions.extra['retries'] as int?) ?? 0;

    if (!shouldRetry(err) || attempt >= maxRetries) {
      handler.next(err);
      return;
    }

    err.requestOptions.extra['retries'] = attempt + 1;
    await Future.delayed(delayFor(attempt));

    try {
      final response = await dio.fetch(err.requestOptions);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Duration delayFor(int attempt) => baseDelay * pow(2, attempt).toInt();

  static bool shouldRetry(DioException err) {
    final status = err.response?.statusCode;
    return err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.sendTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        (status != null && status >= 500);
  }
}
