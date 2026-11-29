import 'package:supabase_flutter/supabase_flutter.dart';

class WalletService {
  final _client = Supabase.instance.client;

  Future<double> getAvailableBalance() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw Exception('Not logged in');

    final profile = await _client
        .from('provider_profiles')
        .select('provider_id')
        .eq('user_id', uid)
        .maybeSingle();

    if (profile == null) return 0.0;
    final providerId = profile['provider_id'].toString();

    final earningsRes = await _client
        .from('provider_earnings')
        .select('net_earnings')
        .eq('provider_id', providerId)
        .eq('payout_status', 'Completed');

    final totalEarnings = earningsRes.fold<double>(
        0.0, (sum, row) => sum + ((row['net_earnings'] as num?)?.toDouble() ?? 0.0));

    final withdrawalsRes = await _client
        .from('provider_withdrawals')
        .select('amount')
        .eq('provider_id', providerId)
        .neq('status', 'Rejected');

    final totalWithdrawn = withdrawalsRes.fold<double>(
        0.0, (sum, row) => sum + ((row['amount'] as num?)?.toDouble() ?? 0.0));

    return totalEarnings - totalWithdrawn;
  }

  Future<void> submitWithdrawal({
    required double amount,
    required String bankName,
    required String accountNumber,
    required String accountHolderName,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw Exception('Not logged in');

    final profile = await _client
        .from('provider_profiles')
        .select('provider_id')
        .eq('user_id', uid)
        .single();
    final providerId = profile['provider_id'].toString();

    await _client.from('provider_withdrawals').insert({
      'provider_id': providerId,
      'amount': amount,
      'bank_name': bankName,
      'account_number': accountNumber,
      'account_holder_name': accountHolderName,
    });
  }
}