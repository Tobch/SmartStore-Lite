/// App-level exceptions produced by the error-mapping interceptor.
/// Screens only show [message]; they never see raw Dio errors.
abstract class AppException implements Exception {
  final String message;
  const AppException(this.message);

  @override
  String toString() => message;
}

class ProductNotFoundException extends AppException {
  const ProductNotFoundException(
      [super.message =
          'Product not found in Open Food Facts. You can enter the details manually.']);
}

class NetworkUnavailableException extends AppException {
  const NetworkUnavailableException(
      [super.message =
          'No internet connection. Check your network or enter the details manually.']);
}

class RequestTimeoutException extends AppException {
  const RequestTimeoutException(
      [super.message = 'The server took too long to respond. Please try again.']);
}

class ServerException extends AppException {
  final int? statusCode;
  const ServerException(
      [super.message = 'The product service is having problems. Please try again later.',
      this.statusCode]);
}

class BadRequestException extends AppException {
  const BadRequestException(
      [super.message = 'The request was rejected by the server.']);
}

class UnknownApiException extends AppException {
  const UnknownApiException(
      [super.message = 'Something went wrong while contacting the server.']);
}
