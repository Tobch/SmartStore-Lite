import 'package:dio/dio.dart';
import '../app_exceptions.dart';

export '../app_exceptions.dart';

/// Converts Dio errors and Open Food Facts' own "status: 0" responses
/// into [AppException] subclasses with user-friendly messages.
class ErrorMappingInterceptor extends Interceptor {
  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final data = response.data;
    if (data is Map && data['status'] == 0) {
      handler.reject(DioException(
        requestOptions: response.requestOptions,
        response: response,
        type: DioExceptionType.badResponse,
        error: const ProductNotFoundException(),
      ));
      return;
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.error is AppException) {
      handler.next(err);
      return;
    }
    handler.next(err.copyWith(error: mapDioException(err)));
  }

  static AppException mapDioException(DioException err) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const RequestTimeoutException();
      case DioExceptionType.connectionError:
        return const NetworkUnavailableException();
      case DioExceptionType.badResponse:
        final status = err.response?.statusCode ?? 0;
        if (status == 404) return const ProductNotFoundException();
        if (status >= 500) {
          return ServerException(
            'The product service is having problems (error $status). Please try again later.',
            status,
          );
        }
        return const BadRequestException();
      case DioExceptionType.cancel:
        return const UnknownApiException('The request was cancelled.');
      default:
        if (err.message?.contains('SocketException') ?? false) {
          return const NetworkUnavailableException();
        }
        return const UnknownApiException();
    }
  }
}
