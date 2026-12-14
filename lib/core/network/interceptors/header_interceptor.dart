import 'package:dio/dio.dart';
import '../../../app_config.dart';

/// Adds the User-Agent that Open Food Facts asks apps to send.
class HeaderInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['User-Agent'] = AppConfig.appUserAgent;
    options.headers.addAll(AppConfig.defaultHeaders);
    handler.next(options);
  }
}
