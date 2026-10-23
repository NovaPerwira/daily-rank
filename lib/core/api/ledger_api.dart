import 'ledger_models.dart';
import 'ledger_requests.dart';
import 'money.dart';

/// The ledger operations a client can call, as in `API/API_CONTRACT.md` §5. This is only the contract: it has
/// no implementation yet (the Supabase-backed one is written with the transactions module), so screens and tests
/// depend on this interface and a fake can stand in.
///
/// Every method either returns its result or throws an `ApiError`. Money-moving writes take their idempotency key
/// from the request, so retrying a request with the same key can never post twice.
abstract class LedgerApi {
  Future<List<LedgerAccount>> listAccounts();

  /// Transactions newest first, [Page.defaultSize] per page unless [pageSize] is given (max [Page.maxSize]).
  Future<Page<LedgerTransaction>> listTransactions({
    String? accountId,
    DateTime? from,
    DateTime? to,
    String? cursor,
    int? pageSize,
  });

  Future<CreateTransactionResult> createTransaction(
    CreateTransactionRequest request,
  );
  Future<CreateTransferResult> createTransfer(CreateTransferRequest request);
  Future<VoidResult> voidTransaction(VoidTransactionRequest request);

  /// Balance of one account on [on] (default today), computed by the server from posted records.
  Future<Money> accountBalance(String accountId, {DateTime? on});
}
