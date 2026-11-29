import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyp2/shared/localization/app_language.dart';

class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({super.key});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  final _client = Supabase.instance.client;

  List<Map<String, dynamic>> _withdrawals = [];
  bool _loading = true;

  static const _primaryOrange = Color(0xFFFF6B00);
  static const _bgWhite = Color(0xFFF8F9FA);

  @override
  void initState() {
    super.initState();
    _loadReceipts();
  }

  Future<void> _loadReceipts() async {
    if (mounted) setState(() => _loading = true);

    try {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) return;

      final profile = await _client
          .from('provider_profiles')
          .select('provider_id')
          .eq('user_id', uid)
          .maybeSingle();

      if (profile == null) return;
      final providerId = profile['provider_id'].toString();

      final res = await _client
          .from('provider_withdrawals')
          .select()
          .eq('provider_id', providerId)
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        _withdrawals = List<Map<String, dynamic>>.from(res);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load receipts: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    AppLanguage.watch(context);
    final lang = Localizations.localeOf(context).languageCode;
    final isZh = lang == 'zh';
    final isMs = lang == 'ms';

    return Scaffold(
      backgroundColor: _bgWhite,
      appBar: AppBar(
        title: Text(
          isZh ? '提现记录' : (isMs ? 'Sejarah Pengeluaran' : 'Withdrawal Receipts'),
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: _primaryOrange,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _primaryOrange))
          : RefreshIndicator(
        onRefresh: _loadReceipts,
        color: _primaryOrange,
        child: _withdrawals.isEmpty
            ? ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.3),
            const Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            Center(
              child: Text(
                isZh ? '暂无提现记录' : (isMs ? 'Tiada sejarah pengeluaran' : 'No withdrawal records yet'),
                style: const TextStyle(color: Colors.grey, fontSize: 16),
              ),
            ),
          ],
        )
            : ListView.builder(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          itemCount: _withdrawals.length,
          itemBuilder: (context, index) {
            final row = _withdrawals[index];
            return _buildReceiptCard(row, isZh, isMs);
          },
        ),
      ),
    );
  }

  Widget _buildReceiptCard(Map<String, dynamic> row, bool isZh, bool isMs) {
    final amount = (row['amount'] as num?)?.toDouble() ?? 0.0;
    final status = row['status']?.toString() ?? 'Pending';
    final bankName = row['bank_name']?.toString() ?? '-';
    final accountNo = row['account_number']?.toString() ?? '-';
    final accountName = row['account_holder_name']?.toString() ?? '-';

    final createdAtStr = row['created_at']?.toString();
    String dateStr = '-';
    if (createdAtStr != null) {
      final dt = DateTime.tryParse(createdAtStr)?.toLocal();
      if (dt != null) {
        dateStr = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
            '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      }
    }

    Color statusColor;
    String statusText;

    if (status == 'Completed') {
      statusColor = Colors.green;
      statusText = isZh ? '已完成' : (isMs ? 'Selesai' : 'Completed');
    } else if (status == 'Rejected') {
      statusColor = Colors.red;
      statusText = isZh ? '已拒绝' : (isMs ? 'Ditolak' : 'Rejected');
    } else {
      statusColor = Colors.orange;
      statusText = isZh ? '处理中' : (isMs ? 'Diproses' : 'Processing');
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                dateStr,
                style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'RM ${amount.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          _infoRow(
            isZh ? '银行' : (isMs ? 'Bank' : 'Bank'),
            bankName,
          ),
          const SizedBox(height: 8),
          _infoRow(
            isZh ? '账号' : (isMs ? 'No. Akaun' : 'Account No'),
            accountNo,
          ),
          const SizedBox(height: 8),
          _infoRow(
            isZh ? '户名' : (isMs ? 'Nama Pemegang Akaun' : 'Account Name'),
            accountName,
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}