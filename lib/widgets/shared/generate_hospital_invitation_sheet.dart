import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/staff_admin_models.dart';
import '../../services/akesa_api.dart';
import '../../services/akesa_staff_admin_api.dart';
import '../../theme/app_colors.dart';
import 'ui_kit.dart';

class GenerateHospitalInvitationSheet extends StatefulWidget {
  final AkesaApi api;

  const GenerateHospitalInvitationSheet({
    super.key,
    required this.api,
  });

  @override
  State<GenerateHospitalInvitationSheet> createState() =>
      _GenerateHospitalInvitationSheetState();
}

class _GenerateHospitalInvitationSheetState
    extends State<GenerateHospitalInvitationSheet> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  int _expiresInHours = 72; // default 72 jam (3 hari)
  bool _loading = false;
  String? _serverError;
  AdminGenerateInvitationResponse? _result;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _serverError = null;
    });

    try {
      final res = await widget.api.adminGenerateHospitalInvitation(
        email: _emailController.text.trim(),
        expiresInHours: _expiresInHours,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = apiErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label berhasil disalin ke clipboard'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year;
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year, $hour:$minute WIB';
  }

  @override
  Widget build(BuildContext context) {
    if (_result != null) {
      return _buildSuccessView();
    }
    return _buildFormView();
  }

  Widget _buildFormView() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.lightGreen,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.vpn_key_rounded,
                  color: AppColors.primaryGreen,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Generate Invite Key RS',
                      style: TextStyle(
                        color: AppColors.textGreen,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Buat kode pendaftaran resmi untuk faskes baru',
                      style: TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 16),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              final val = (v ?? '').trim();
              if (val.isEmpty) return 'Email wajib diisi';
              if (!val.contains('@') || !val.contains('.')) {
                return 'Format email tidak valid';
              }
              return null;
            },
            decoration: const InputDecoration(
              labelText: 'Email Narahubung / Calon Faskes',
              hintText: 'contoh: kontak@rs-harapan.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Masa Berlaku Kode:',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textGreen,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _durationChip('24 Jam (1 Hari)', 24),
                const SizedBox(width: 8),
                _durationChip('72 Jam (3 Hari)', 72),
                const SizedBox(width: 8),
                _durationChip('168 Jam (7 Hari)', 168),
              ],
            ),
          ),
          if (_serverError != null) ...[
            const SizedBox(height: 14),
            InlineError(_serverError!),
          ],
          const SizedBox(height: 20),
          GreenButton(
            label: 'Buat Kode Undangan',
            icon: Icons.vpn_key_rounded,
            loading: _loading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }

  Widget _durationChip(String label, int hours) {
    final selected = _expiresInHours == hours;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.lightGreen,
      labelStyle: TextStyle(
        color: selected ? AppColors.darkGreen : AppColors.secondaryText,
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
      onSelected: (_) => setState(() => _expiresInHours = hours),
    );
  }

  Widget _buildSuccessView() {
    final res = _result!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Color(0xFFE8F6ED),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF12824C),
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Invite Key Berhasil Dibuat!',
                    style: TextStyle(
                      color: AppColors.textGreen,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Salin dan berikan kepada perwakilan calon faskes',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF6FAF5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFDCE8DA)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'KODE UNDANGAN (KEY CODE)',
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w700,
                  color: AppColors.secondaryText,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBFD8B9)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        res.keyCode,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkGreen,
                          letterSpacing: 1.2,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.copy_rounded,
                        color: AppColors.primaryGreen,
                        size: 20,
                      ),
                      tooltip: 'Salin Kode',
                      onPressed: () => _copy(res.keyCode, 'Kode undangan'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(
                    Icons.email_outlined,
                    size: 14,
                    color: AppColors.secondaryText,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Email Tujuan: ',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.secondaryText,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      res.targetEmail,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textGreen,
                      ),
                    ),
                  ),
                ],
              ),
              if (res.expiresAt != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.timer_outlined,
                      size: 14,
                      color: AppColors.secondaryText,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Berlaku hingga: ',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryText,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        _formatDateTime(res.expiresAt!),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F8F2),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2EBE0)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 16,
                color: AppColors.primaryGreen,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Calon faskes dapat memasukkan kode ini pada menu: Profile > Pendaftaran Faskes Mandiri > Daftar Baru di aplikasi Akesa.',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: AppColors.textGreen,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  setState(() {
                    _result = null;
                    _emailController.clear();
                  });
                },
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFBFD8B9)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Buat Key Lainnya'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Selesai'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
