import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyp2/shared/localization/app_language.dart';
import '../../services/profile_service.dart';

class CashOutScreen extends StatefulWidget {
  const CashOutScreen({super.key});

  @override
  State<CashOutScreen> createState() => _CashOutScreenState();
}

class _CashOutScreenState extends State<CashOutScreen> {
  final _service = ProfileService();
  final _supabase = Supabase.instance.client;

  final _otherBankName = TextEditingController();
  final _bankAccount = TextEditingController();
  final _accountName = TextEditingController();
  final _amount = TextEditingController();

  String? _selectedBank;
  int _currentStep = 0;
  bool _loading = true;
  bool _submitting = false;

  double _availableBalance = 0.0;

  // Result states
  bool _isSuccess = false;
  String _errorMessage = '';
  Map<String, dynamic>? _submittedReceipt;

  static const _primaryOrange = Color(0xFFFF6B00);

  final List<String> _malaysianBanks = [
    'Maybank', 'CIMB Bank', 'Public Bank', 'RHB Bank', 'Hong Leong Bank',
    'AmBank', 'Bank Islam', 'Bank Rakyat', 'Affin Bank', 'Alliance Bank',
    'Bank Muamalat', 'BSN (Bank Simpanan Nasional)', 'HSBC Bank',
    'Standard Chartered', 'OCBC Bank', 'UOB Bank', 'Others',
  ];

  @override
  void initState() {
    super.initState();
    _initData();
  }

  @override
  void dispose() {
    _otherBankName.dispose();
    _bankAccount.dispose();
    _accountName.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    await Future.wait([
      _loadBankDetails(),
      _loadAvailableBalance(),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadAvailableBalance() async {
    try {
      final uid = _supabase.auth.currentUser?.id;
      if (uid == null) return;

      final profile = await _supabase
          .from('provider_profiles')
          .select('provider_id')
          .eq('user_id', uid)
          .maybeSingle();
      if (profile == null) return;
      final providerId = profile['provider_id'].toString();

      final earningsRes = await _supabase
          .from('provider_earnings')
          .select('net_earnings')
          .eq('provider_id', providerId)
          .eq('payout_status', 'Completed');
      final totalEarnings = earningsRes.fold<double>(
        0.0,
            (sum, row) => sum + ((row['net_earnings'] as num?)?.toDouble() ?? 0.0),
      );

      final withdrawalsRes = await _supabase
          .from('provider_withdrawals')
          .select('amount')
          .eq('provider_id', providerId)
          .neq('status', 'Rejected');
      final totalWithdrawn = withdrawalsRes.fold<double>(
        0.0,
            (sum, row) => sum + ((row['amount'] as num?)?.toDouble() ?? 0.0),
      );

      if (mounted) {
        setState(() {
          _availableBalance = totalEarnings - totalWithdrawn;
          if (_availableBalance < 0) _availableBalance = 0.0;
        });
      }
    } catch (e) {
      debugPrint('Error loading balance: $e');
    }
  }

  Future<void> _loadBankDetails() async {
    try {
      final profile = await _service.getMyProfile();
      if (profile != null) {
        setState(() {
          final savedBank = profile['bank_name']?.toString() ?? '';
          if (savedBank.isNotEmpty) {
            if (_malaysianBanks.contains(savedBank) && savedBank != 'Others') {
              _selectedBank = savedBank;
            } else {
              _selectedBank = 'Others';
              _otherBankName.text = savedBank;
            }
          }
          _bankAccount.text = profile['bank_account']?.toString() ?? '';
          _accountName.text = profile['account_name']?.toString() ?? '';
        });
      }
    } catch (e) {
      debugPrint('Error loading bank details: $e');
    }
  }

  void _nextStep() {
    final lang = Localizations.localeOf(context).languageCode;
    final isZh = lang == 'zh';
    final isMs = lang == 'ms';

    if (_currentStep == 0) {
      final error = _validateAmount(_amount.text);
      if (error != null) {
        _showErrorDialog(error);
        return;
      }
      setState(() => _currentStep = 1);
    } else if (_currentStep == 1) {
      if (_selectedBank == null) {
        _showErrorDialog(
          isZh ? '请选择银行。' : (isMs ? 'Sila pilih bank.' : 'Please select a bank.'),
        );
        return;
      }
      if (_selectedBank == 'Others' && _otherBankName.text.trim().isEmpty) {
        _showErrorDialog(
          isZh ? '请输入银行名称。' : (isMs ? 'Sila masukkan nama bank.' : 'Please enter the bank name.'),
        );
        return;
      }
      if (_bankAccount.text.trim().isEmpty) {
        _showErrorDialog(
          isZh ? '请输入银行账号。' : (isMs ? 'Sila masukkan nombor akaun bank.' : 'Please enter the bank account.'),
        );
        return;
      }
      if (_accountName.text.trim().isEmpty) {
        _showErrorDialog(
          isZh ? '请输入账户名称。' : (isMs ? 'Sila masukkan nama akaun.' : 'Please enter the account name.'),
        );
        return;
      }
      _submit();
    }
  }

  void _showErrorDialog(String message) {
    final lang = Localizations.localeOf(context).languageCode;
    final isZh = lang == 'zh';
    final isMs = lang == 'ms';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.red),
            const SizedBox(width: 8),
            Text(
              isZh ? '提示' : (isMs ? 'Notis' : 'Notice'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(message, style: const TextStyle(fontSize: 15)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              isZh ? '确定' : 'OK',
              style: const TextStyle(color: _primaryOrange, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _prevStep() {
    if (_currentStep > 0) {
      setState(() => _currentStep -= 1);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _currentStep = 2;
      _submitting = true;
    });

    try {
      final uid = _supabase.auth.currentUser?.id;
      if (uid == null) throw Exception('Not logged in');

      final finalBankName = _selectedBank == 'Others' ? _otherBankName.text.trim() : _selectedBank!;
      final profile = await _supabase
          .from('provider_profiles')
          .select('provider_id')
          .eq('user_id', uid)
          .single();
      final providerId = profile['provider_id'].toString();

      await _service.updateProfile({
        'bank_name': finalBankName,
        'bank_account': _bankAccount.text.trim(),
        'account_name': _accountName.text.trim(),
      });

      final withdrawalAmount = double.parse(_amount.text.trim());

      // Insert and return the inserted row
      final response = await _supabase.from('provider_withdrawals').insert({
        'provider_id': providerId,
        'amount': withdrawalAmount,
        'bank_name': finalBankName,
        'account_number': _bankAccount.text.trim(),
        'account_holder_name': _accountName.text.trim(),
        'status': 'Pending',
      }).select().single();

      await Future.delayed(const Duration(seconds: 2)); // Simulate processing delay

      if (!mounted) return;

      setState(() {
        _isSuccess = true;
        _submittedReceipt = response;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSuccess = false;
        _errorMessage = e.toString();
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _validateAmount(String? v) {
    final lang = Localizations.localeOf(context).languageCode;
    if (v == null || v.trim().isEmpty) {
      return lang == 'zh'
          ? '请输入提现金额'
          : (lang == 'ms' ? 'Masukkan jumlah pengeluaran' : 'Please enter withdrawal amount');
    }
    final n = double.tryParse(v.trim());
    if (n == null) {
      return lang == 'zh'
          ? '请输入有效的数字'
          : (lang == 'ms' ? 'Masukkan nombor yang sah' : 'Enter a valid number');
    }
    if (n <= 0) {
      return lang == 'zh'
          ? '提现金额必须大于 0'
          : (lang == 'ms' ? 'Jumlah mesti lebih daripada 0' : 'Amount must be greater than 0');
    }
    if (n > _availableBalance) {
      return lang == 'zh'
          ? '提现金额不能超过您的可用余额'
          : (lang == 'ms' ? 'Jumlah tidak boleh melebihi baki tersedia anda' : 'Amount cannot exceed your available balance');
    }
    return null;
  }

  void _showBankPicker() {
    final lang = Localizations.localeOf(context).languageCode;
    final isZh = lang == 'zh';
    final isMs = lang == 'ms';

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  isZh ? '选择银行' : (isMs ? 'Pilih Bank' : 'Select Bank'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  itemCount: _malaysianBanks.length,
                  itemBuilder: (context, index) {
                    final bank = _malaysianBanks[index];
                    final isSelected = _selectedBank == bank;
                    return ListTile(
                      title: Text(
                        bank == 'Others'
                            ? (isZh ? '其他 (Others)' : (isMs ? 'Lain-lain (Others)' : 'Others'))
                            : bank,
                      ),
                      trailing: isSelected ? const Icon(Icons.check, color: _primaryOrange) : null,
                      onTap: () {
                        setState(() => _selectedBank = bank);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    AppLanguage.watch(context);
    final lang = Localizations.localeOf(context).languageCode;
    final isZh = lang == 'zh';
    final isMs = lang == 'ms';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          isZh ? '提现' : (isMs ? 'Pengeluaran' : 'Cash Out'),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: _primaryOrange,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _primaryOrange))
          : SafeArea(
        child: Column(
          children: [
            if (_currentStep < 2) ...[
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_primaryOrange, Color(0xFFFF8C42)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: _primaryOrange.withValues(alpha: 0.3),
                        blurRadius: 15,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isZh ? '可用余额' : (isMs ? 'Baki Tersedia' : 'Available Balance'),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const Icon(Icons.account_balance_wallet_outlined, color: Colors.white70),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'RM ${_availableBalance.toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Row(
                  children: [
                    _buildStepIndicator(0, isZh ? '金额' : (isMs ? 'Jumlah' : 'Amount')),
                    _buildStepLine(0),
                    _buildStepIndicator(1, isZh ? '银行信息' : (isMs ? 'Bank' : 'Bank Details')),
                    _buildStepLine(1),
                    _buildStepIndicator(2, isZh ? '处理中' : (isMs ? 'Proses' : 'Processing')),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
            ],
            Expanded(
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.all(16),
                child: _buildCurrentStepContent(isZh, isMs),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepIndicator(int step, String label) {
    bool isActive = _currentStep == step;
    bool isCompleted = _currentStep > step;
    Color circleColor = isCompleted
        ? Colors.green
        : (isActive ? _primaryOrange : Colors.grey.shade300);

    return Column(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: circleColor,
            shape: BoxShape.circle,
            boxShadow: isActive
                ? [
              BoxShadow(
                color: _primaryOrange.withValues(alpha: 0.4),
                blurRadius: 8,
                spreadRadius: 2,
              )
            ]
                : [],
          ),
          child: Center(
            child: isCompleted
                ? const Icon(Icons.check, color: Colors.white, size: 18)
                : Text(
              '${step + 1}',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            color: isActive ? Colors.black87 : Colors.grey,
          ),
        ),
      ],
    );
  }

  Widget _buildStepLine(int index) {
    bool isCompleted = _currentStep > index;
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 20),
        color: isCompleted ? Colors.green : Colors.grey.shade300,
      ),
    );
  }

  Widget _buildCurrentStepContent(bool isZh, bool isMs) {
    if (_currentStep == 0) {
      return _buildAmountForm(isZh, isMs);
    } else if (_currentStep == 1) {
      return _buildBankForm(isZh, isMs);
    } else if (_currentStep == 2) {
      return _submitting ? _buildProcessing(isZh, isMs) : _buildResultScreen(isZh, isMs);
    }
    return const SizedBox.shrink();
  }

  Widget _buildAmountForm(bool isZh, bool isMs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isZh ? '请输入提现金额' : (isMs ? 'Masukkan jumlah pengeluaran' : 'Enter withdrawal amount'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 20),
        _label(isZh ? '金额 (RM)' : (isMs ? 'Jumlah (RM)' : 'Amount (RM)')),
        TextFormField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
          decoration: _inputDecoration(hint: '0.00', icon: Icons.attach_money),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _nextStep,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryOrange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(isZh ? '下一步' : (isMs ? 'Seterusnya' : 'Next')),
          ),
        ),
      ],
    );
  }

  Widget _buildBankForm(bool isZh, bool isMs) {
    String displayBankText;
    if (_selectedBank == null) {
      displayBankText = isZh ? '选择银行' : (isMs ? 'Pilih bank' : 'Select a bank');
    } else if (_selectedBank == 'Others') {
      displayBankText = isZh ? '其他 (Others)' : (isMs ? 'Lain-lain (Others)' : 'Others');
    } else {
      displayBankText = _selectedBank!;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isZh ? '填写银行信息' : (isMs ? 'Isi butiran bank' : 'Enter bank details'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 20),
        _label(isZh ? '银行名称' : (isMs ? 'Nama Bank' : 'Bank Name')),
        InkWell(
          onTap: _submitting ? null : _showBankPicker,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: _inputDecoration(
              hint: isZh ? '选择银行' : (isMs ? 'Pilih bank' : 'Select a bank'),
              icon: Icons.account_balance_outlined,
            ).copyWith(contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    displayBankText,
                    style: TextStyle(fontSize: 16, color: _selectedBank == null ? Colors.grey : Colors.black87),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down, color: Colors.grey),
              ],
            ),
          ),
        ),
        if (_selectedBank == 'Others') ...[
          const SizedBox(height: 16),
          _label(isZh ? '填写银行名称' : (isMs ? 'Masukkan Nama Bank' : 'Enter Bank Name')),
          TextFormField(
            controller: _otherBankName,
            decoration: _inputDecoration(
              hint: isZh ? '例如：MyBank' : (isMs ? 'cth. MyBank' : 'e.g. MyBank'),
              icon: Icons.edit_outlined,
            ),
          ),
        ],
        const SizedBox(height: 16),
        _label(isZh ? '银行账号' : (isMs ? 'Nombor Akaun' : 'Bank Account')),
        TextFormField(
          controller: _bankAccount,
          keyboardType: TextInputType.number,
          decoration: _inputDecoration(
            hint: isZh ? '例如：1234567890' : (isMs ? 'cth. 1234567890' : 'e.g. 1234567890'),
            icon: Icons.numbers,
          ),
        ),
        const SizedBox(height: 16),
        _label(isZh ? '账户名称' : (isMs ? 'Nama Akaun' : 'Account Name')),
        TextFormField(
          controller: _accountName,
          decoration: _inputDecoration(
            hint: isZh ? '例如：Pingu Sdn Bhd' : (isMs ? 'cth. Pingu Sdn Bhd' : 'e.g. Pingu Sdn Bhd'),
            icon: Icons.person_outline,
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: _submitting ? null : _prevStep,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.grey.shade700,
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(isZh ? '上一步' : (isMs ? 'Kembali' : 'Back')),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _nextStep,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryOrange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(isZh ? '确认提现' : (isMs ? 'Sahkan' : 'Confirm')),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProcessing(bool isZh, bool isMs) {
    return Column(
      children: [
        const SizedBox(height: 60),
        const Center(
          child: SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(strokeWidth: 5, color: _primaryOrange),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: Text(
            isZh
                ? '正在处理您的提现请求...'
                : (isMs ? 'Memproses permintaan pengeluaran anda...' : 'Processing your withdrawal request...'),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            isZh ? '请勿关闭此页面' : (isMs ? 'Jangan tutup halaman ini' : 'Please do not close this page'),
            style: const TextStyle(color: Colors.grey, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _buildResultScreen(bool isZh, bool isMs) {
    if (!_isSuccess) {
      return Column(
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.error_outline, color: Colors.red, size: 80),
          const SizedBox(height: 16),
          Text(
            isZh ? '提现失败' : (isMs ? 'Pengeluaran Gagal' : 'Withdrawal Failed'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(_errorMessage, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: () => setState(() => _currentStep = 1), // Go back to bank details
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryOrange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(isZh ? '重试' : (isMs ? 'Cuba Lagi' : 'Try Again')),
            ),
          ),
        ],
      );
    }

    // Success + Receipt
    final receipt = _submittedReceipt!;
    final amount = (receipt['amount'] as num?)?.toDouble() ?? 0.0;
    final bankName = receipt['bank_name']?.toString() ?? '-';
    final accountNo = receipt['account_number']?.toString() ?? '-';
    final accountName = receipt['account_holder_name']?.toString() ?? '-';
    final dateStr = receipt['created_at']?.toString() ?? '';

    String formattedDate = '-';
    if (dateStr.isNotEmpty) {
      final dt = DateTime.tryParse(dateStr)?.toLocal();
      if (dt != null) {
        formattedDate =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
            '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        const Center(
          child: Icon(Icons.check_circle_outline, color: Colors.green, size: 80),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            isZh ? '提现申请已提交' : (isMs ? 'Permohonan berjaya dihantar' : 'Withdrawal Submitted'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.green),
          ),
        ),
        const SizedBox(height: 32),
        Text(
          isZh ? '收据' : (isMs ? 'Resit' : 'Receipt'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
        ),
        const SizedBox(height: 12),
        Container(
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
                      color: Colors.orange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isZh ? '处理中' : (isMs ? 'Diproses' : 'Processing'),
                      style: const TextStyle(color: Colors.orange, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Text(formattedDate, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'RM ${amount.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),
              _infoRow(isZh ? '银行' : (isMs ? 'Bank' : 'Bank'), bankName),
              const SizedBox(height: 8),
              _infoRow(isZh ? '账号' : (isMs ? 'No. Akaun' : 'Account No'), accountNo),
              const SizedBox(height: 8),
              _infoRow(isZh ? '户名' : (isMs ? 'Nama Pemegang Akaun' : 'Account Name'), accountName),
            ],
          ),
        ),
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryOrange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(isZh ? '返回个人资料' : (isMs ? 'Kembali ke Profil' : 'Back to Profile')),
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
        Text(
          value,
          style: const TextStyle(color: Colors.black87, fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
    ),
  );

  InputDecoration _inputDecoration({required String hint, required IconData icon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.grey),
      prefixIcon: Icon(icon, color: Colors.grey),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryOrange, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.red, width: 2),
      ),
    );
  }
}