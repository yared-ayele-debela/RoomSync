import 'package:roomsync/features/bills/domain/bill_models.dart';

abstract interface class BillRepository {
  Future<List<Bill>> listBills(String householdId, {BillFilter filter});

  Future<Bill> createBill({
    required String householdId,
    required BillDraft draft,
  });

  Future<Bill> updateBill({
    required String householdId,
    required String billId,
    required BillDraft draft,
  });

  Future<BillPaymentResult> markPaid({
    required String householdId,
    required String billId,
  });

  Future<Bill> reopenBill({
    required String householdId,
    required String billId,
  });

  Future<void> deleteBill({
    required String householdId,
    required String billId,
  });
}
