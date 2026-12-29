import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/core/errors/api_exception.dart';

void main() {
  test('ApiException parses backend validation error envelope', () {
    final request = RequestOptions(path: '/auth/register');
    final dioError = DioException(
      requestOptions: request,
      type: DioExceptionType.badResponse,
      response: Response<Map<String, dynamic>>(
        requestOptions: request,
        statusCode: 422,
        data: {
          'message': 'The email has already been taken.',
          'code': 'VALIDATION_ERROR',
          'errors': {
            'email': ['The email has already been taken.'],
          },
        },
      ),
    );

    final exception = ApiException.fromDioException(dioError);

    expect(exception.statusCode, 422);
    expect(exception.code, 'VALIDATION_ERROR');
    expect(
      exception.firstFieldError('email'),
      'The email has already been taken.',
    );
  });

  test('ApiException maps timeout errors to friendly message', () {
    final dioError = DioException(
      requestOptions: RequestOptions(path: '/households'),
      type: DioExceptionType.connectionTimeout,
    );

    final exception = ApiException.fromDioException(dioError);

    expect(exception.code, 'TIMEOUT');
    expect(exception.message, contains('timed out'));
  });
}
