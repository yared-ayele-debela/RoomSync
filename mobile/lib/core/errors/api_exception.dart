import 'package:dio/dio.dart';

class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.code,
    this.fieldErrors = const {},
  });

  factory ApiException.fromDioException(DioException error) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return const ApiException(
        message:
            'The request timed out. Please check your connection and try again.',
        code: 'TIMEOUT',
      );
    }

    if (error.type == DioExceptionType.connectionError) {
      return const ApiException(
        message: 'Unable to reach the server. Check your internet connection.',
        code: 'CONNECTION_ERROR',
      );
    }

    final response = error.response;
    final statusCode = response?.statusCode;
    final data = response?.data;

    if (data is Map<String, dynamic>) {
      final message =
          data['message'] is String && (data['message'] as String).isNotEmpty
          ? data['message'] as String
          : 'Request failed.';
      final code = data['code'] is String ? data['code'] as String : null;
      final fieldErrors = <String, List<String>>{};

      final rawErrors = data['errors'];
      if (rawErrors is Map<String, dynamic>) {
        for (final entry in rawErrors.entries) {
          final value = entry.value;
          if (value is List) {
            fieldErrors[entry.key] = value
                .map((item) => item.toString())
                .toList();
          }
        }
      }

      return ApiException(
        message: message,
        statusCode: statusCode,
        code: code,
        fieldErrors: fieldErrors,
      );
    }

    return ApiException(
      message: error.message ?? 'An unexpected network error occurred.',
      statusCode: statusCode,
      code: 'UNKNOWN_ERROR',
    );
  }

  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, List<String>> fieldErrors;

  String? firstFieldError(String field) {
    final errors = fieldErrors[field];
    if (errors == null || errors.isEmpty) {
      return null;
    }
    return errors.first;
  }

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}
