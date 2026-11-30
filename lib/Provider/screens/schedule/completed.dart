import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyp2/Provider/services/booking_service.dart';
import 'package:fyp2/shared/localization/app_language.dart';

class CompletedScreen extends StatefulWidget {
  final String bookingId;
  final String providerId;
  const CompletedScreen({
    super.key,
    required this.bookingId,
    required this.providerId,
  });

  @override
  State<CompletedScreen> createState() => _CompletedScreenState();
}

class _CompletedScreenState extends State<CompletedScreen> {
  final _notesController = TextEditingController();
  final _service = BookingService();
  final _client = Supabase.instance.client;
  final _picker = ImagePicker();

  List<Map<String, dynamic>> _images = [];
  bool _isLoading = false;

  static const _primaryOrange = Color(0xFFFF6B00);
  static const _borderOrange = Color(0xFFFFE0CC);

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  void _showImageSourceSheet() {
    final lang = Localizations.localeOf(context).languageCode;
    final isZh = lang == 'zh';
    final isMs = lang == 'ms';

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library, color: _primaryOrange),
              title: Text(isZh ? '从相册选择' : (isMs ? 'Pilih dari Galeri' : 'Choose from Gallery')),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: _primaryOrange),
              title: Text(isZh ? '拍照' : (isMs ? 'Ambil Gambar' : 'Take a Photo')),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      if (source == ImageSource.camera) {
        final picked = await _picker.pickImage(
          source: source,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 80,
        );
        if (picked != null && mounted) {
          final bytes = await picked.readAsBytes();
          setState(() => _images = [..._images, {'file': picked, 'bytes': bytes}].take(3).toList());
        }
      } else {
        final picked = await _picker.pickMultiImage(
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 80,
        );
        if (picked.isNotEmpty && mounted) {
          List<Map<String, dynamic>> newImages = [];
          for (var img in picked) {
            final bytes = await img.readAsBytes();
            newImages.add({'file': img, 'bytes': bytes});
          }
          setState(() => _images = [..._images, ...newImages].take(3).toList());
        }
      }
    } catch (e) {
      if (!mounted) return;
      final lang = Localizations.localeOf(context).languageCode;
      final isZh = lang == 'zh';
      final isMs = lang == 'ms';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              isZh ? '选择图片失败: $e' : (isMs ? 'Gagal memilih gambar: $e' : 'Error picking image: $e')
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _submit() async {
    final lang = Localizations.localeOf(context).languageCode;
    final isZh = lang == 'zh';
    final isMs = lang == 'ms';

    if (_notesController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              isZh ? '请输入完工报告。' : (isMs ? 'Sila masukkan laporan kerja.' : 'Please enter completion notes.')
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      List<String> imageUrls = [];

      for (var imgMap in _images) {
        final XFile image = imgMap['file'];
        final Uint8List bytes = imgMap['bytes'];

        final path = 'completions/${widget.bookingId}/${DateTime.now().millisecondsSinceEpoch}_${image.name}';

        if (kIsWeb) {
          await _client.storage.from('booking_photos').uploadBinary(path, bytes);
        } else {
          await _client.storage.from('booking_photos').upload(path, File(image.path));
        }

        imageUrls.add(_client.storage.from('booking_photos').getPublicUrl(path));
      }

      // 1. 写入完工报告
      await _client.from('booking_completions').insert({
        'booking_id': widget.bookingId,
        'provider_id': widget.providerId,
        'completion_notes': _notesController.text.trim(),
        'completion_photos': imageUrls,
      });

      // 2. 更新订单状态为 Completed
      await _service.updateStatus(widget.bookingId, 'Completed');

      // 3. 获取这笔订单的金额，并立刻同步到 provider_earnings
      final bookingRow = await _client
          .from('bookings')
          .select('total_amount, provider_id')
          .eq('booking_id', widget.bookingId)
          .maybeSingle();

      if (bookingRow != null) {
        final providerId = bookingRow['provider_id']?.toString() ?? widget.providerId;
        final grossAmount = (bookingRow['total_amount'] as num?)?.toDouble() ?? 0.0;

        // 检查是否已经存在收益记录，防止重复插入
        final existing = await _client
            .from('provider_earnings')
            .select('earnings_id')
            .eq('booking_id', widget.bookingId)
            .maybeSingle();

        if (existing == null) {
          const platformFeePercent = 0.10;
          final platformFee = grossAmount * platformFeePercent;

          await _client.from('provider_earnings').insert({
            'provider_id': providerId,
            'booking_id': widget.bookingId,
            'gross_amount': grossAmount,
            'platform_fee': platformFee,
            'payout_status': 'Pending',
            'created_at': DateTime.now().toUtc().toIso8601String(),
          });
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                isZh ? '工作已成功完成！' : (isMs ? 'Kerja berjaya diselesaikan!' : 'Job completed successfully!')
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                isZh ? '错误: $e' : (isMs ? 'Ralat: $e' : 'Error: $e')
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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
          isZh ? '完成服务' : (isMs ? 'Selesai Kerja' : 'Complete Job'),
          style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
        ),
        backgroundColor: _primaryOrange,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _borderOrange),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isZh ? '完工报告 *' : (isMs ? 'Laporan Kerja *' : 'Completion Notes *'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notesController,
                  maxLines: 4,
                  maxLength: 4000,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: isZh ? '请输入您完成的工作内容...' : (isMs ? 'Masukkan butiran kerja yang diselesaikan...' : 'Describe what you did...'),
                    hintStyle: const TextStyle(color: Colors.grey),
                    counterText: '',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.all(14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _borderOrange),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _primaryOrange, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${_notesController.text.length}/4000',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Text(
            isZh ? '上传照片（选填）' : (isMs ? 'Muat Naik Gambar (Pilihan)' : 'Photos (optional)'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            isZh ? '最多 3 张照片 · 每张不超过 5MB' : (isMs ? 'Maksimum 3 gambar · 5MB setiap satu' : 'Up to 3 photos · 5 MB each'),
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isLoading ? null : _showImageSourceSheet,
                  icon: const Icon(Icons.add_a_photo_outlined, color: _primaryOrange),
                  label: Text(
                    isZh ? '添加照片' : (isMs ? 'Tambah Gambar' : 'Add Photo'),
                    style: const TextStyle(color: _primaryOrange, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: _primaryOrange),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),

          if (_images.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _images
                  .map(
                    (imgMap) => Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: kIsWeb
                          ? Image.memory(
                        imgMap['bytes'],
                        width: 90,
                        height: 90,
                        fit: BoxFit.cover,
                      )
                          : Image.file(
                        File(imgMap['file'].path),
                        width: 90,
                        height: 90,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: GestureDetector(
                        onTap: () => setState(() => _images.remove(imgMap)),
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close, color: Colors.white, size: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              )
                  .toList(),
            ),
          ],

          const SizedBox(height: 32),

          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryOrange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 2,
              ),
              child: _isLoading
                  ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
              )
                  : Text(
                isZh ? '提交并完成' : (isMs ? 'Hantar & Selesai' : 'Submit & Complete'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}