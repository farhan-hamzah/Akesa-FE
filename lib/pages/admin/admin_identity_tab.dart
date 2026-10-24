import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/akesa_api.dart';
import '../../services/akesa_staff_admin_api.dart';
import '../../services/websocket_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/shared/ui_kit.dart';
import '../../models/staff_admin_models.dart';

class AdminIdentityTab extends StatefulWidget {
  final AkesaApi api;

  const AdminIdentityTab({super.key, required this.api});

  @override
  State<AdminIdentityTab> createState() => _AdminIdentityTabState();
}

class _AdminIdentityTabState extends State<AdminIdentityTab> {
  List<AdminIdentityVerification> verifications = [];

  bool loading = false;
  String? error;
  String? busyId;
  String selectedFilter = 'MANUAL_REVIEW';

  static const List<Map<String, String>> filterOptions = [
    {'key': 'MANUAL_REVIEW', 'label': 'Perlu Ditinjau'},
    {'key': 'ALL', 'label': 'Semua'},
    {'key': 'VERIFIED', 'label': 'Disetujui'},
    {'key': 'DOCUMENT_REJECTED', 'label': 'Ditolak'},
  ];

  // Status draft (dokumen belum lengkap) tidak ditampilkan ke admin.
  static const Set<String> _draftStatuses = {'PENDING', 'PROCESSING'};

  String _valueOrFallback(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty
        ? 'Belum tersedia'
        : normalized;
  }

  String _statusLabel(String? value) {
    switch (value?.toUpperCase()) {
      case 'VERIFIED':
        return 'Terverifikasi';
      case 'MANUAL_REVIEW':
        return 'Menunggu pemeriksaan manual';
      case 'PENDING':
        return 'Menunggu proses';
      case 'PROCESSING':
        return 'Sedang diproses';
      case 'FAILED':
        return 'Pemeriksaan gagal';
      case 'PASSED':
        return 'Lolos pemeriksaan';
      case 'REJECTED':
        return 'Ditolak';
      default:
        return 'Belum tersedia';
    }
  }

  String _formatDateTime(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Belum tersedia';
    }

    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      return 'Format waktu tidak valid';
    }

    final date = parsed.toLocal();

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];

    final day = date.day.toString().padLeft(2, '0');
    final month = months[date.month - 1];
    final year = date.year;
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return '$day $month $year, $hour.$minute';
  }

  final Map<String, String> documentErrors = {};
  StreamSubscription? _wsSubscription;

  @override
  void initState() {
    super.initState();
    WebSocketService.instance.connect(widget.api);
    _wsSubscription = WebSocketService.instance.onIdentityVerificationUpdated
        .listen((_) {
          debugPrint('[AdminIdentityTab] Sinyal WebSocket diterima -> reload verifications');
          _loadQueue(silent: true);
        });
    _loadQueue();
  }

  @override
  void dispose() {
    _wsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadQueue({bool silent = false}) async {
    if (!silent) {
      setState(() {
        loading = true;
        error = null;
      });
    }

    try {
      final result = await widget.api.adminGetPendingIdentityVerifications(
        status: selectedFilter == 'ALL' ? null : selectedFilter,
      );

      if (!mounted) return;

      setState(() {
        verifications = result
            .where(
              (v) => !_draftStatuses.contains(v.status.trim().toUpperCase()),
            )
            .toList();
      });
    } catch (e) {
      if (!mounted) return;

      if (!silent) {
        setState(() {
          error = apiErrorMessage(e);
        });
      }
    } finally {
      if (mounted && !silent) {
        setState(() => loading = false);
      }
    }
  }

  void _onFilterSelected(String filterKey) {
    if (selectedFilter == filterKey) return;
    setState(() {
      selectedFilter = filterKey;
    });
    _loadQueue();
  }

  Future<String?> _askReason() async {
    final formKey = GlobalKey<FormState>();
    String reason = '';

    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tolak verifikasi'),
        content: Form(
          key: formKey,
          child: TextFormField(
            autofocus: true,
            maxLines: 3,
            onChanged: (value) {
              reason = value;
            },
            decoration: const InputDecoration(
              labelText: 'Alasan penolakan',
              hintText: 'Contoh: Foto KTP tidak terbaca.',
              alignLabelWithHint: true,
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Alasan penolakan wajib diisi.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, reason.trim());
              }
            },
            child: const Text('Tolak'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmApprove() async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Setujui verifikasi?'),
            content: const Text(
              'Pastikan foto KTP dan selfie telah diperiksa '
              'serta sesuai dengan data pasien.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Setujui'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _run(
    AdminIdentityVerification item, {
    required bool approve,
  }) async {
    if (busyId != null) return;

    String? reason;

    if (approve) {
      if (!await _confirmApprove()) return;
    } else {
      reason = await _askReason();
      if (reason == null) return;
    }

    setState(() {
      busyId = item.id;
      error = null;
    });

    try {
      if (approve) {
        await widget.api.adminApproveIdentity(item.id);
      } else {
        await widget.api.adminRejectIdentity(item.id, reason: reason);
      }

      if (!mounted) return;

      showSnack(
        context,
        approve
            ? 'Verifikasi berhasil disetujui.'
            : 'Verifikasi berhasil ditolak.',
      );

      await _loadQueue();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = apiErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() => busyId = null);
      }
    }
  }

  Future<void> _showDocument(
    AdminIdentityVerification item, {
    required String type,
    required String title,
  }) async {
    if (busyId != null) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 420,
            child: FutureBuilder<Uint8List>(
              future: widget.api.adminGetIdentityDocument(item.id, type: type),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 220,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                if (snapshot.hasError ||
                    !snapshot.hasData ||
                    snapshot.data!.isEmpty) {
                  return const SizedBox(
                    height: 160,
                    child: Center(
                      child: Text(
                        'Dokumen tidak dapat dimuat. '
                        'Coba lagi atau hubungi administrator.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                return ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: Image.memory(
                    snapshot.data!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, error, stackTrace) {
                      return const Text('Format gambar tidak valid.');
                    },
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Tutup'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatusBadge(String status) {
    final s = status.trim().toUpperCase();
    final Color bg;
    final Color border;
    final Color text;
    final IconData icon;
    final String label;

    switch (s) {
      case 'VERIFIED':
        bg = const Color(0xFFE8F5E9);
        border = const Color(0xFF81C784);
        text = const Color(0xFF2E7D32);
        icon = Icons.check_circle_outline_rounded;
        label = 'Terverifikasi';
        break;
      case 'MANUAL_REVIEW':
        bg = const Color(0xFFFFF3E0);
        border = const Color(0xFFFFB74D);
        text = const Color(0xFFE65100);
        icon = Icons.hourglass_top_rounded;
        label = 'Perlu Ditinjau Manual';
        break;
      case 'DOCUMENT_REJECTED':
      case 'REJECTED':
        bg = const Color(0xFFFFEBEE);
        border = const Color(0xFFE57373);
        text = const Color(0xFFC62828);
        icon = Icons.cancel_outlined;
        label = 'Ditolak';
        break;
      case 'PROCESSING':
        bg = const Color(0xFFE1F5FE);
        border = const Color(0xFF81D4FA);
        text = const Color(0xFF0277BD);
        icon = Icons.sync_rounded;
        label = 'Sedang Diproses';
        break;
      case 'PENDING':
        bg = const Color(0xFFEDE7F6);
        border = const Color(0xFFB39DDB);
        text = const Color(0xFF512DA8);
        icon = Icons.pending_actions_rounded;
        label = 'Menunggu Dokumen';
        break;
      default:
        bg = Colors.grey.shade100;
        border = Colors.grey.shade300;
        text = Colors.grey.shade800;
        icon = Icons.info_outline;
        label = _statusLabel(status);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: text),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              softWrap: true,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectionItem(IconData icon, String label, String? statusVal) {
    final s = statusVal?.trim().toUpperCase() ?? '';
    final Color badgeColor;
    final Color textColor;
    if (s == 'PASSED' || s == 'MATCH' || s == 'VERIFIED' || s == 'VALID') {
      badgeColor = const Color(0xFFE8F5E9);
      textColor = const Color(0xFF2E7D32);
    } else if (s == 'FAILED' || s == 'MISMATCH' || s == 'REJECTED' || s == 'INVALID') {
      badgeColor = const Color(0xFFFFEBEE);
      textColor = const Color(0xFFC62828);
    } else {
      badgeColor = const Color(0xFFFFF3E0);
      textColor = const Color(0xFFE65100);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: const Color(0xFF6B8F68)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 4,
              children: [
                Text(
                  '$label:',
                  style: const TextStyle(fontSize: 12, color: Colors.black87),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _statusLabel(statusVal),
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filterOptions.map((opt) {
          final isSelected = selectedFilter == opt['key'];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              selected: isSelected,
              label: Text(opt['label']!),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : Colors.black87,
              ),
              selectedColor: AppColors.primaryGreen,
              backgroundColor: const Color(0xFFF1F5F0),
              checkmarkColor: Colors.white,
              side: BorderSide(
                color: isSelected ? AppColors.primaryGreen : Colors.black12,
              ),
              onSelected: (_) => _onFilterSelected(opt['key']!),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _patientInformation(AdminIdentityVerification item) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Informasi pasien',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        InfoRow(
          Icons.badge_outlined,
          'Kode pasien: ${_valueOrFallback(item.patientCode)}',
        ),
        InfoRow(
          Icons.person_outline,
          'Nama lengkap: ${_valueOrFallback(item.fullName)}',
        ),
        // InfoRow(
        //   Icons.credit_card_outlined,
        //   'NIK: ${_valueOrFallback(item.nik)}',
        // ),
        InfoRow(
          Icons.cake_outlined,
          'Tanggal lahir: ${_valueOrFallback(item.dateOfBirth)}',
        ),
        InfoRow(
          Icons.wc_outlined,
          'Jenis kelamin: ${_valueOrFallback(item.gender)}',
        ),
      ],
    );
  }

  Widget _verificationCard(AdminIdentityVerification item) {
    final isBusy = busyId == item.id;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.verified_user_outlined,
                color: AppColors.primaryGreen,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pengajuan verifikasi identitas',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppColors.textGreen,
                      ),
                    ),
                    const SizedBox(height: 5),
                    _patientInformation(item),
                    const SizedBox(height: 12),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        const Text(
                          'Status:',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        _buildStatusBadge(item.status),
                      ],
                    ),

                    if (item.createdAt != null &&
                        item.createdAt!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.schedule_outlined,
                            size: 16,
                            color: Colors.black54,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Diajukan pada ${_formatDateTime(item.createdAt)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    _showDocument(item, type: 'ktp', title: 'Dokumen KTP'),
                icon: const Icon(Icons.badge_outlined),
                label: const Text('Lihat KTP'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    _showDocument(item, type: 'selfie', title: 'Foto selfie'),
                icon: const Icon(Icons.face_outlined),
                label: const Text('Lihat selfie'),
              ),
            ],
          ),

          if (item.documentStatus != null ||
              item.livenessStatus != null ||
              item.faceMatchStatus != null) ...[
            const SizedBox(height: 14),
            const Text(
              'Informasi pemeriksaan',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 8),

            if (item.documentStatus != null)
              _buildInspectionItem(
                Icons.badge_outlined,
                'Pemeriksaan dokumen',
                item.documentStatus,
              ),

            if (item.livenessStatus != null)
              _buildInspectionItem(
                Icons.face_outlined,
                'Pemeriksaan keaktifan',
                item.livenessStatus,
              ),

            if (item.faceMatchStatus != null)
              _buildInspectionItem(
                Icons.compare_outlined,
                'Pencocokan wajah',
                item.faceMatchStatus,
              ),
          ],

          if (item.failureReason != null && item.failureReason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFEF9A9A)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: Color(0xFFC62828),
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Alasan penolakan: ${item.failureReason}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFC62828),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (item.status.trim().toUpperCase() == 'MANUAL_REVIEW') ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                GreenButton(
                  label: 'Setujui',
                  icon: Icons.check_circle_outline,
                  expanded: false,
                  loading: isBusy,
                  onPressed: busyId != null
                      ? null
                      : () => _run(item, approve: true),
                ),
                GreenButton(
                  label: 'Tolak',
                  icon: Icons.cancel_outlined,
                  expanded: false,
                  danger: true,
                  onPressed: busyId != null
                      ? null
                      : () => _run(item, approve: false),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: item.status.trim().toUpperCase() == 'VERIFIED'
                    ? const Color(0xFFE8F5E9)
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.status.trim().toUpperCase() == 'VERIFIED'
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    size: 15,
                    color: item.status.trim().toUpperCase() == 'VERIFIED'
                        ? const Color(0xFF2E7D32)
                        : Colors.black54,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    item.status.trim().toUpperCase() == 'VERIFIED'
                        ? 'Pengajuan ini telah disetujui'
                        : item.status.trim().toUpperCase().contains('REJECT')
                            ? 'Pengajuan ini telah ditolak'
                            : 'Pengajuan sedang menunggu dokumen/proses',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: item.status.trim().toUpperCase() == 'VERIFIED'
                          ? const Color(0xFF2E7D32)
                          : Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TabPage(
      title: 'Verifikasi Identitas',
      subtitle: 'Periksa KTP dan selfie pasien sebelum mengambil keputusan.',
      child: RefreshIndicator(
        onRefresh: _loadQueue,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          children: [
            AppCard(
              color: const Color(0xFFFFF9E8),
              borderColor: const Color(0xFFF3E2A9),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Color(0xFF9A6700), size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Periksa foto KTP dan selfie dengan teliti. '
                      'Setujui hanya jika data dapat diverifikasi. '
                      'Alasan penolakan wajib diisi.',
                      style: TextStyle(
                        color: Color(0xFF7A5A00),
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _buildFilterChips(),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Antrean (${verifications.length})',
                    style: const TextStyle(
                      color: AppColors.textGreen,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Muat ulang',
                  onPressed: loading ? null : _loadQueue,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              InlineError(error!),
            ],
            if (loading && verifications.isEmpty) ...[
              const SizedBox(height: 28),
              const Center(child: CircularProgressIndicator()),
            ] else if (verifications.isEmpty && error == null) ...[
              const SizedBox(height: 28),
              const Icon(Icons.inbox_outlined, size: 48, color: Colors.black38),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'Belum ada pengajuan yang menunggu pemeriksaan.',
                  textAlign: TextAlign.center,
                ),
              ),
            ] else ...[
              for (final item in verifications) ...[
                const SizedBox(height: 10),
                _verificationCard(item),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
