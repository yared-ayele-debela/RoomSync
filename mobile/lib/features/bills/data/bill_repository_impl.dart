import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/bills/domain/bill_models.dart';
import 'package:roomsync/features/bills/domain/bill_repository.dart';

class DioBillRepository implements BillRepository {
  DioBillRepository({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<List<Bill>> listBills(
    String householdId, {
    BillFilter filter = const BillFilter(),
  }) async {
    try {
      final queryParameters = <String, dynamic>{};
      if (filter.status == BillStatusFilter.pending) {
        queryParameters['status'] = 'pending';
      } else if (filter.status == BillStatusFilter.paid) {
        queryParameters['status'] = 'paid';
      }
      if (filter.overdueOnly) {
        queryParameters['overdue'] = 1;
      }
      if (filter.dueSoonOnly) {
        queryParameters['due_soon'] = 1;
      }

      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/bills',
        queryParameters: queryParameters.isEmpty ? null : queryParameters,
      );

      final rawList = response.data?['data'];
      if (rawList is! List) {
        return const [];
      }
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(Bill.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Bill> createBill({
    required String householdId,
    required BillDraft draft,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/bills',
        data: draft.toJson(),
      );
      return Bill.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Bill> updateBill({
    required String householdId,
    required String billId,
    required BillDraft draft,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/households/$householdId/bills/$billId',
        data: draft.toJson(),
      );
      return Bill.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<BillPaymentResult> markPaid({
    required String householdId,
    required String billId,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/bills/$billId/pay',
      );
      final data = _requireDataMap(response.data);
      final bill = Bill.fromJson(data['bill'] as Map<String, dynamic>);
      final rawNext = data['next_bill'];
      final nextBill = rawNext is Map<String, dynamic>
          ? Bill.fromJson(rawNext)
          : null;
      return BillPaymentResult(bill: bill, nextBill: nextBill);
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Bill> reopenBill({
    required String householdId,
    required String billId,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/bills/$billId/reopen',
      );
      return Bill.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> deleteBill({
    required String householdId,
    required String billId,
  }) async {
    try {
      await _dio.delete<void>('/households/$householdId/bills/$billId');
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  Map<String, dynamic> _requireDataMap(Map<String, dynamic>? body) {
    final data = body?['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    throw const ApiException(
      message: 'Unexpected response format from server.',
    );
  }
}

final billRepositoryProvider = Provider<BillRepository>((ref) {
  return DioBillRepository(dio: ref.watch(dioProvider));
});
