import 'dart:io';

import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/api_exception.dart';
import '../models/identity_verification_data.dart';
import '../models/ktp_ocr_data.dart';
import '../services/akesa_api.dart';

class IdentityVerificationPage extends StatefulWidget {
  final ClerkAuthState authState;
  final String verificationId;
  final void Function(XFile file)? onKtpCaptured;

  const IdentityVerificationPage({
    super.key,
    required this.authState,
    required this.verificationId,
    this.onKtpCaptured,
  });

  @override
  State<IdentityVerificationPage> createState() =>
      _IdentityVerificationPageState();
}

class _IdentityVerificationPageState extends State<IdentityVerificationPage> {
  static const Color primaryGreen = Color(0xFF4D8F00);
  static const Color darkGreen = Color(0xFF185C22);
  static const Color textGreen = Color(0xFF294529);

  late final AkesaApi api;

  final ImagePicker _picker = ImagePicker();

  int currentStep = 0;

  XFile? ktpImage;
  XFile? selfieImage;

  bool ktpUploaded = false;
  bool selfieUploaded = false;

  bool uploadingKtp = false;
  bool uploadingSelfie = false;
  bool processingKtpOcr = false;

  bool loadingVerification = true;

  bool ktpConfirmed = false;
  bool ktpNeedsUpload = false;

  bool _hasKtpVerificationConsent = false;

  IdentityVerificationData? verification;
  KtpOcrData? ktpOcrResult;

  late String currentVerificationId;

  @override
  void initState() {
    super.initState();

    api = AkesaApi(authState: widget.authState);
    currentVerificationId = widget.verificationId;

    _loadVerification();
  }

  // ==========================================================
  // Load Verification
  // ==========================================================

  Future<void> _loadVerification() async {
    try {
      final result = await api.getIdentityVerification(currentVerificationId);

      // Jika sesi telah kedaluwarsa di backend, buat sesi baru
      if (result.status.toUpperCase() == 'EXPIRED') {
        final newVerif = await api.createIdentityVerification();
        if (!mounted) return;
        setState(() {
          currentVerificationId = newVerif.id;
          verification = newVerif;
          ktpUploaded = false;
          selfieUploaded = false;
          ktpConfirmed = false;
          ktpNeedsUpload = true;
          currentStep = 0;
          loadingVerification = false;
        });
        return;
      }

      ktpUploaded = result.documentUploaded;
      selfieUploaded = result.selfieUploaded;

      ktpConfirmed = result.documentUploaded;
      ktpNeedsUpload = false;

      currentStep = result.documentUploaded ? 1 : 0;
      loadingVerification = false;

      if (!mounted) return;

      setState(() {
        verification = result;

        ktpUploaded = result.documentUploaded;
        selfieUploaded = result.selfieUploaded;

        if (selfieUploaded) {
          currentStep = 1;
        } else {
          currentStep = 0;
        }

        loadingVerification = false;
      });
    } catch (e) {
      if (e is ApiException &&
          (e.statusCode == 410 ||
              e.message.toLowerCase().contains('verification_expired') ||
              e.statusCode == 404)) {
        try {
          final newVerif = await api.createIdentityVerification();
          if (!mounted) return;
          setState(() {
            currentVerificationId = newVerif.id;
            verification = newVerif;
            ktpUploaded = false;
            selfieUploaded = false;
            ktpConfirmed = false;
            ktpNeedsUpload = true;
            currentStep = 0;
            loadingVerification = false;
          });
          return;
        } catch (_) {}
      }

      if (!mounted) return;

      setState(() {
        loadingVerification = false;
      });

      _showError(_formatError(e));
    }
  }

  // ==========================================================
  // IMAGE PICKER
  // ==========================================================

  Future<void> _pickKtp(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );

      if (file == null) return;

      if (!mounted) return;

      setState(() {
        ktpImage = file;
        ktpConfirmed = false;
        ktpNeedsUpload = true;
      });
    } catch (e) {
      _showError('Gagal mengambil foto KTP.');
    }
  }

  Future<void> _showKtpSourcePicker() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.camera_alt_outlined,
                    color: primaryGreen,
                  ),
                  title: const Text('Ambil Foto KTP'),
                  subtitle: const Text(
                    'Gunakan kamera untuk mengambil foto KTP',
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    _pickKtp(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.photo_library_outlined,
                    color: primaryGreen,
                  ),
                  title: const Text('Upload dari Galeri'),
                  subtitle: const Text('Pilih foto KTP dari perangkat'),
                  onTap: () {
                    Navigator.pop(context);
                    _pickKtp(ImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================================
  // UPLOAD KTP
  // ==========================================================

  Future<bool> _requestKtpVerificationConsent() async {
    if (_hasKtpVerificationConsent) return true;

    bool isChecked = false;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(Icons.verified_user_outlined, color: primaryGreen),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Persetujuan Verifikasi Identitas',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Sebelum melanjutkan, mohon baca dan setujui '
                        'penggunaan data untuk proses verifikasi identitas.',
                        style: TextStyle(height: 1.5),
                      ),
                      const SizedBox(height: 16),

                      const Text(
                        'Data yang diproses',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '• Foto KTP untuk membaca dan memeriksa informasi '
                        'identitas Anda.\n'
                        '• Swafoto untuk mendukung proses pemeriksaan identitas.',
                        style: TextStyle(height: 1.5),
                      ),
                      const SizedBox(height: 16),

                      const Text(
                        'Tujuan penggunaan',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Data digunakan untuk proses verifikasi identitas '
                        'Akesa. Pengiriman dokumen tidak berarti identitas '
                        'otomatis dinyatakan terverifikasi.',
                        style: TextStyle(height: 1.5),
                      ),
                      const SizedBox(height: 16),

                      const Text(
                        'Perlindungan data',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Pastikan KTP dan swafoto yang diberikan adalah '
                        'milik Anda sendiri. Data akan diproses sesuai '
                        'mekanisme akses dan keamanan yang diterapkan Akesa.',
                        style: TextStyle(height: 1.5),
                      ),
                      const SizedBox(height: 12),

                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: primaryGreen,
                        value: isChecked,
                        onChanged: (value) {
                          setDialogState(() {
                            isChecked = value ?? false;
                          });
                        },
                        title: const Text(
                          'Saya telah membaca, memahami, dan menyetujui '
                          'pemrosesan data KTP dan swafoto untuk verifikasi '
                          'identitas.',
                          style: TextStyle(fontSize: 13, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(false);
                  },
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                FilledButton(
                  onPressed: isChecked
                      ? () {
                          Navigator.of(dialogContext).pop(true);
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryGreen,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Saya Setuju dan Lanjutkan'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted || accepted != true) {
      return false;
    }

    setState(() {
      _hasKtpVerificationConsent = true;
    });

    return true;
  }

  Future<void> _uploadKtp() async {
    final image = ktpImage;

    if (image == null) {
      _showError('Silakan pilih foto KTP terlebih dahulu.');
      return;
    }

    if (uploadingKtp || processingKtpOcr) return;

    // Minta persetujuan sebelum KTP diproses.
    final consented = await _requestKtpVerificationConsent();

    if (!consented || !mounted) return;

    setState(() {
      processingKtpOcr = true;
    });

    try {
      final ocrResult = await api.uploadKtpForOcr(image);

      if (!mounted) return;

      setState(() {
        ktpOcrResult = ocrResult;
      });

      final confirmedData = await _confirmOcrResult(ocrResult);

      if (!mounted || confirmedData == null) return;

      setState(() {
        ktpOcrResult = confirmedData;
        ktpConfirmed = true;
        uploadingKtp = true;
      });

      _syncProfileWithConfirmedOcr(confirmedData);

      // Unggah dokumen KTP ke backend menggunakan sesi verifikasi baru
      final documentResult = await _uploadDocumentWithFreshSession(image);

      if (!mounted) return;

      setState(() {
        verification = documentResult;
        ktpUploaded = true;
        ktpNeedsUpload = false;
        currentStep = 1;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Data KTP berhasil dikonfirmasi dan disimpan. '
            'Silakan ambil swafoto untuk melanjutkan.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _showError(_formatError(e));
    } finally {
      if (mounted) {
        setState(() {
          processingKtpOcr = false;
          uploadingKtp = false;
        });
      }
    }
  }

  Future<IdentityVerificationData> _uploadDocumentWithFreshSession(
    XFile ktpFile,
  ) async {
    // 1. Hit endpoint: POST /api/v1/patient/identity/verifications untuk membuat sesi baru
    final newVerification = await api.createIdentityVerification();
    currentVerificationId = newVerification.id;

    // 2. Upload KTP ke: POST /api/v1/patient/identity/verifications/{id_baru}/document
    try {
      final docResult = await api.uploadIdentityDocument(
        verificationId: currentVerificationId,
        file: ktpFile,
      );
      widget.onKtpCaptured?.call(ktpFile);
      return docResult;
    } catch (e) {
      // Jika mendapatkan error verification_expired, buat sesi verifikasi baru lagi dan coba upload ulang
      if (e is ApiException &&
          (e.statusCode == 410 ||
              e.message.toLowerCase().contains('verification_expired'))) {
        final retryVerification = await api.createIdentityVerification();
        currentVerificationId = retryVerification.id;
        final docResult = await api.uploadIdentityDocument(
          verificationId: currentVerificationId,
          file: ktpFile,
        );
        widget.onKtpCaptured?.call(ktpFile);
        return docResult;
      }
      rethrow;
    }
  }

  Future<KtpOcrData?> _confirmOcrResult(KtpOcrData data) {
    return showDialog<KtpOcrData>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return _OcrConfirmationDialog(initialData: data);
      },
    );
  }

  Future<void> _syncProfileWithConfirmedOcr(KtpOcrData ocr) async {
    try {
      final profile = await api.getPatientProfile();

      String normalizedGender = profile.gender ?? 'MALE';
      if (ocr.jenisKelamin != null) {
        final upper = ocr.jenisKelamin!.toUpperCase();
        if (upper.contains('PEREMPUAN') ||
            upper.contains('WANITA') ||
            upper == 'P' ||
            upper == 'FEMALE') {
          normalizedGender = 'FEMALE';
        } else if (upper.contains('LAKI') ||
            upper.contains('PRIA') ||
            upper == 'L' ||
            upper == 'MALE') {
          normalizedGender = 'MALE';
        }
      }

      String dob = profile.dateOfBirth ?? '';
      if (dob.isEmpty) {
        dob = _formatDateForProfile(ocr.tanggalLahir) ?? '';
      }

      await api.updatePatientProfile(
        nik: (ocr.nik != null && ocr.nik!.isNotEmpty)
            ? ocr.nik!
            : (profile.nik ?? ''),
        fullName: (ocr.nama != null && ocr.nama!.isNotEmpty)
            ? ocr.nama!
            : profile.fullName,
        dateOfBirth: dob,
        gender: normalizedGender,
        phoneNumber: profile.phoneNumber ?? '',
        address: (ocr.alamat != null && ocr.alamat!.isNotEmpty)
            ? ocr.alamat!
            : (profile.address ?? ''),
        bloodType: profile.bloodType,
        drugAllergy: profile.drugAllergy,
        medicalHistory: profile.medicalHistory,
        insuranceNumber: profile.insuranceNumber,
        emergencyContactName: profile.emergencyContactName,
        emergencyContactPhone: profile.emergencyContactPhone,
      );
    } catch (e) {
      debugPrint('[IdentityVerification] Gagal sinkronisasi data profil: $e');
    }
  }

  String? _formatDateForProfile(String? ocrDateStr) {
    if (ocrDateStr == null || ocrDateStr.trim().isEmpty) return null;
    final trimmed = ocrDateStr.trim();
    final iso = DateTime.tryParse(trimmed);
    if (iso != null) {
      return '${iso.year.toString().padLeft(4, '0')}-${iso.month.toString().padLeft(2, '0')}-${iso.day.toString().padLeft(2, '0')}';
    }
    final normalized = trimmed.replaceAll('-', '/').replaceAll('.', '/');
    final parts = normalized.split('/');
    if (parts.length == 3) {
      try {
        int day;
        int month;
        int year;
        if (parts[0].length == 4) {
          year = int.parse(parts[0]);
          month = int.parse(parts[1]);
          day = int.parse(parts[2]);
        } else {
          day = int.parse(parts[0]);
          month = int.parse(parts[1]);
          year = int.parse(parts[2]);
        }
        return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      } catch (_) {}
    }
    return null;
  }

  // ==========================================================
  // SELFIE
  // ==========================================================

  Future<void> _uploadSelfie() async {
    final selfie = selfieImage;

    if (selfie == null) {
      _showError('Silakan ambil foto selfie terlebih dahulu.');
      return;
    }

    if (!ktpConfirmed && !ktpUploaded) {
      _showError('Silakan konfirmasi data KTP terlebih dahulu.');
      return;
    }

    if (ktpNeedsUpload && !ktpConfirmed) {
      _showError('Silakan periksa dan konfirmasi foto KTP terbaru.');
      return;
    }

    if (uploadingSelfie) return;

    setState(() {
      uploadingSelfie = true;
    });

    try {
      // Unggah KTP hanya ketika diperlukan (belum terunggah atau ada foto KTP baru).
      if (!ktpUploaded || ktpNeedsUpload) {
        final ktpFile = ktpImage;

        if (ktpFile == null) {
          throw Exception('Foto KTP belum tersedia.');
        }

        final documentResult = await _uploadDocumentWithFreshSession(ktpFile);

        if (!mounted) return;

        if (!documentResult.documentUploaded) {
          throw Exception('Foto KTP belum berhasil disimpan.');
        }

        setState(() {
          verification = documentResult;
          ktpUploaded = true;
          ktpNeedsUpload = false;
        });
      }

      // Unggah swafoto setelah KTP tersedia di backend.
      IdentityVerificationData result;
      try {
        result = await api.uploadIdentitySelfie(
          verificationId: currentVerificationId,
          file: selfie,
        );
      } catch (e) {
        // Jika sesi verifikasi kedaluwarsa saat unggah swafoto
        if (e is ApiException &&
            (e.statusCode == 410 ||
                e.message.toLowerCase().contains('verification_expired'))) {
          final ktpFile = ktpImage;
          if (ktpFile == null) {
            throw Exception(
              'Sesi verifikasi telah kedaluwarsa. Silakan ambil ulang foto KTP.',
            );
          }

          // Buat sesi verifikasi baru dan unggah KTP kembali
          final documentResult = await _uploadDocumentWithFreshSession(ktpFile);
          if (!mounted) return;
          setState(() {
            verification = documentResult;
            ktpUploaded = true;
            ktpNeedsUpload = false;
          });

          // Upload swafoto kembali ke sesi baru
          result = await api.uploadIdentitySelfie(
            verificationId: currentVerificationId,
            file: selfie,
          );
        } else {
          rethrow;
        }
      }

      if (!mounted) return;

      setState(() {
        verification = result;
        selfieUploaded = result.selfieUploaded;
      });

      final statusUpper = result.status.trim().toUpperCase();
      if (!result.documentUploaded ||
          !result.selfieUploaded ||
          (statusUpper != 'MANUAL_REVIEW' &&
              statusUpper != 'PROCESSING' &&
              statusUpper != 'PENDING')) {
        _showError('KTP dan swafoto belum berhasil dikirim untuk ditinjau.');
        return;
      }
    } catch (e) {
      if (!mounted) return;
      _showError(_formatError(e));
      return;
    } finally {
      if (mounted) {
        setState(() {
          uploadingSelfie = false;
        });
      }
    }

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _pickSelfie() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1200,
        preferredCameraDevice: CameraDevice.front,
      );

      if (file == null) return;

      if (!mounted) return;

      setState(() {
        selfieImage = file;
      });
    } catch (e) {
      _showError('Gagal mengambil foto selfie.');
    }
  }

  // ==========================================================
  // UI
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: darkGreen),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Verifikasi Data Diri',
          style: TextStyle(
            color: darkGreen,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: loadingVerification
          ? const Center(child: CircularProgressIndicator())
          : verification == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48),
                    const SizedBox(height: 12),
                    const Text(
                      'Data verifikasi belum dapat dimuat.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _loadVerification,
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                _buildTabs(),
                Expanded(
                  child: IndexedStack(
                    index: currentStep,
                    children: [_buildKtpTab(), _buildSelfieTab()],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildTabs() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE5EAE4))),
      ),
      child: Row(
        children: [
          Expanded(child: _buildTab(label: 'Verifikasi KTP', index: 0)),
          Expanded(
            child: _buildTab(
              label: ktpUploaded ? 'Swafoto' : '🔒 Swafoto',
              index: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab({required String label, required int index}) {
    final selected = currentStep == index;
    final enabled =
        index == 0 || (ktpConfirmed || (ktpUploaded && !ktpNeedsUpload));

    return InkWell(
      onTap: enabled
          ? () {
              setState(() {
                currentStep = index;
              });
            }
          : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? primaryGreen : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected
                ? primaryGreen
                : enabled
                ? const Color(0xFF8A9589)
                : const Color(0xFFC5CCC3),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // KTP TAB
  // ==========================================================

  Widget _buildKtpTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildKtpPreview(),
          const SizedBox(height: 20),

          const Text(
            'Posisikan KTP Anda di Dalam Bingkai',
            style: TextStyle(
              color: textGreen,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 7),

          const Text(
            'Pastikan informasi pada KTP dapat terlihat dengan jelas.',
            style: TextStyle(
              color: Color(0xFF7B877A),
              fontSize: 12,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 12),

          _buildInstruction('Pastikan seluruh bagian KTP terlihat.'),
          _buildInstruction('Gunakan pencahayaan yang cukup.'),
          _buildInstruction('Pastikan foto tidak blur atau terlalu gelap.'),

          const SizedBox(height: 24),

          if (ktpImage == null)
            _buildPrimaryButton(
              label: 'Pilih Foto KTP',
              icon: Icons.add_a_photo_outlined,
              onPressed: _showKtpSourcePicker,
            )
          else ...[
            _buildPrimaryButton(
              label: uploadingKtp
                  ? processingKtpOcr
                        ? 'Membaca Data KTP...'
                        : 'Menyimpan Foto...'
                  : 'Periksa KTP & Lanjut',
              icon: uploadingKtp ? null : Icons.arrow_forward,
              loading: uploadingKtp,
              onPressed: uploadingKtp ? null : _uploadKtp,
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton(
                onPressed: uploadingKtp ? null : _showKtpSourcePicker,
                child: const Text('Ambil Ulang / Ganti Foto'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKtpPreview() {
    if (ktpImage != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: AspectRatio(
          aspectRatio: 1.58,
          child: Image.file(File(ktpImage!.path), fit: BoxFit.cover),
        ),
      );
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF4F7F3),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD9E4D6)),
      ),
      child: AspectRatio(
        aspectRatio: 1.58,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: const BoxDecoration(
                color: Color(0xFFEAF5E8),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.badge_outlined,
                size: 32,
                color: primaryGreen,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Foto KTP belum dipilih',
              style: TextStyle(
                color: textGreen,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstruction(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle_outline, size: 15, color: primaryGreen),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFF657263),
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // SELFIE TAB
  // ==========================================================

  Widget _buildBackToKtpButton() {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton.icon(
        onPressed: uploadingSelfie
            ? null
            : () {
                setState(() {
                  currentStep = 0;
                });
              },
        icon: const Icon(Icons.arrow_back),
        label: const Text(
          'Kembali ke Foto KTP',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryGreen,
          side: const BorderSide(color: Color(0xFFBFD8B9)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildSelfieTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSelfiePreview(),

          const SizedBox(height: 20),

          const Text(
            'Posisikan Wajah Anda',
            style: TextStyle(
              color: textGreen,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 7),

          const Text(
            'Gunakan kamera depan dan pastikan wajah terlihat jelas.',
            style: TextStyle(
              color: Color(0xFF7B877A),
              fontSize: 12,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 12),

          _buildInstruction('Pastikan wajah berada di tengah.'),
          _buildInstruction('Lepaskan masker atau benda yang menutupi wajah.'),
          _buildInstruction('Gunakan pencahayaan yang cukup.'),

          const SizedBox(height: 24),

          if (selfieImage == null)
            _buildPrimaryButton(
              label: 'Ambil Swafoto',
              icon: Icons.camera_front_outlined,
              onPressed: _pickSelfie,
            )
          else ...[
            _buildPrimaryButton(
              label: uploadingSelfie
                  ? 'Mengirim Verifikasi...'
                  : 'Kirim Verifikasi',
              icon: uploadingSelfie ? null : Icons.verified_outlined,
              loading: uploadingSelfie,
              onPressed: uploadingSelfie ? null : _uploadSelfie,
            ),

            const SizedBox(height: 10),

            _buildBackToKtpButton(),

            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton(
                onPressed: uploadingSelfie ? null : _pickSelfie,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFBFD8B9)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Ambil Ulang Swafoto',
                  style: TextStyle(
                    color: primaryGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSelfiePreview() {
    if (selfieImage != null) {
      return Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: 230,
            height: 280,
            child: Image.file(File(selfieImage!.path), fit: BoxFit.cover),
          ),
        ),
      );
    }

    return Center(
      child: Container(
        width: 230,
        height: 280,
        decoration: BoxDecoration(
          color: const Color(0xFFF4F7F3),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD9E4D6)),
        ),
        child: const Icon(
          Icons.face_outlined,
          size: 80,
          color: Color(0xFF91A68D),
        ),
      ),
    );
  }

  // ==========================================================
  // BUTTON
  // ==========================================================

  Widget _buildPrimaryButton({
    required String label,
    required VoidCallback? onPressed,
    IconData? icon,
    bool loading = false,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: primaryGreen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(icon),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }

  // ==========================================================
  // HELPERS
  // ==========================================================

  String _formatError(Object error) {
    if (error is ApiException) {
      if (error.statusCode == 401) {
        return 'Sesi login sudah tidak tersedia.';
      }

      if (error.statusCode == 403) {
        return 'Anda tidak memiliki akses untuk melakukan verifikasi.';
      }

      if (error.statusCode == 410 ||
          error.message.toLowerCase().contains('verification_expired')) {
        return 'Sesi verifikasi sebelumnya telah kedaluwarsa. Sistem telah memperbarui sesi, silakan coba kembali.';
      }

      return error.message;
    }

    return 'Terjadi kesalahan. Silakan coba lagi.';
  }

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }
}

class _OcrConfirmationDialog extends StatefulWidget {
  final KtpOcrData initialData;

  const _OcrConfirmationDialog({required this.initialData});

  @override
  State<_OcrConfirmationDialog> createState() => _OcrConfirmationDialogState();
}

class _OcrConfirmationDialogState extends State<_OcrConfirmationDialog> {
  static const Color primaryGreen = Color(0xFF4D8F00);
  static const Color darkGreen = Color(0xFF185C22);

  final _formKey = GlobalKey<FormState>();

  bool _isEditing = false;

  late final TextEditingController _nikController;
  late final TextEditingController _tanggalLahirController;
  late final TextEditingController _namaController;
  late final TextEditingController _tempatLahirController;
  late final TextEditingController _alamatController;
  String? _selectedGender;

  @override
  void initState() {
    super.initState();
    _nikController = TextEditingController(text: widget.initialData.nik ?? '');
    _tanggalLahirController =
        TextEditingController(text: widget.initialData.tanggalLahir ?? '');
    _namaController =
        TextEditingController(text: widget.initialData.nama ?? '');
    _tempatLahirController =
        TextEditingController(text: widget.initialData.tempatLahir ?? '');
    _alamatController =
        TextEditingController(text: widget.initialData.alamat ?? '');
    _selectedGender = _parseGender(widget.initialData.jenisKelamin);
  }

  @override
  void dispose() {
    _nikController.dispose();
    _tanggalLahirController.dispose();
    _namaController.dispose();
    _tempatLahirController.dispose();
    _alamatController.dispose();
    super.dispose();
  }

  String? _parseGender(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final upper = raw.trim().toUpperCase();
    if (upper.contains('PEREMPUAN') ||
        upper.contains('WANITA') ||
        upper == 'P' ||
        upper == 'FEMALE') {
      return 'PEREMPUAN';
    }
    if (upper.contains('LAKI') ||
        upper.contains('PRIA') ||
        upper == 'L' ||
        upper == 'MALE') {
      return 'LAKI-LAKI';
    }
    return upper;
  }

  KtpOcrData _buildResult() {
    return widget.initialData.copyWith(
      nik: _nikController.text.trim(),
      tanggalLahir: _tanggalLahirController.text.trim(),
      nama: _namaController.text.trim(),
      tempatLahir: _tempatLahirController.text.trim(),
      jenisKelamin: _selectedGender,
      alamat: _alamatController.text.trim(),
    );
  }

  void _resetFields() {
    _namaController.text = widget.initialData.nama ?? '';
    _tempatLahirController.text = widget.initialData.tempatLahir ?? '';
    _alamatController.text = widget.initialData.alamat ?? '';
    _selectedGender = _parseGender(widget.initialData.jenisKelamin);
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: mediaQuery.size.height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: _isEditing ? _buildEditForm() : _buildViewContent(),
                ),
              ),
              const SizedBox(height: 16),
              _buildActions(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF5E8),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            _isEditing ? Icons.edit_note_outlined : Icons.badge_outlined,
            color: primaryGreen,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isEditing ? 'Periksa Ulang Data KTP' : 'Periksa Data KTP',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: darkGreen,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _isEditing
                    ? 'NIK dan tanggal lahir terkunci dari KTP'
                    : 'Pastikan informasi sesuai dengan KTP Anda',
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF7B877A),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 20, color: Colors.grey),
          onPressed: () => Navigator.of(context).pop(null),
          tooltip: 'Tutup',
        ),
      ],
    );
  }

  Widget _buildViewContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _viewRow('NIK', _nikController.text, isLocked: true),
        _viewRow('Tanggal lahir', _tanggalLahirController.text, isLocked: true),
        _viewRow('Nama', _namaController.text),
        _viewRow('Tempat lahir', _tempatLahirController.text),
        _viewRow('Jenis kelamin', _selectedGender ?? widget.initialData.jenisKelamin),
        _viewRow('Alamat', _alamatController.text),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF7FAF6),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2ECE0)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 16, color: primaryGreen),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'NIK dan tanggal lahir tidak dapat diubah. Jika ada kesalahan pada nama, tempat lahir, jenis kelamin, atau alamat, tekan "Periksa Ulang".',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF556353),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _viewRow(String label, String? value, {bool isLocked = false}) {
    final displayValue =
        value == null || value.trim().isEmpty ? 'Tidak terbaca' : value;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isLocked ? const Color(0xFFF6F8F5) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isLocked ? const Color(0xFFE2E8E0) : const Color(0xFFEAEFE9),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: isLocked ? Colors.grey[700] : Colors.grey[600],
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    displayValue,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isLocked ? const Color(0xFF2C3E2D) : darkGreen,
                    ),
                  ),
                ],
              ),
            ),
            if (isLocked)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline, size: 13, color: Colors.grey[600]),
                    const SizedBox(width: 3),
                    Text(
                      'Terkunci',
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF9E6),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFFE082)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_clock_outlined, size: 16, color: Color(0xFFB78103)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'NIK dan tanggal lahir dikunci dari pembacaan KTP dan tidak dapat diedit.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF7A5600),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // NIK (Locked)
          _buildLockedField(
            label: 'NIK',
            value: _nikController.text,
            icon: Icons.credit_card_outlined,
          ),
          const SizedBox(height: 12),

          // Tanggal Lahir (Locked)
          _buildLockedField(
            label: 'Tanggal Lahir',
            value: _tanggalLahirController.text,
            icon: Icons.calendar_today_outlined,
          ),
          const SizedBox(height: 12),

          // Nama Lengkap (Editable)
          TextFormField(
            controller: _namaController,
            style: const TextStyle(fontSize: 13),
            decoration: _inputDecoration(
              label: 'Nama Lengkap *',
              hint: 'Masukkan nama sesuai KTP',
              icon: Icons.person_outline,
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Nama lengkap tidak boleh kosong';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),

          // Tempat Lahir (Editable)
          TextFormField(
            controller: _tempatLahirController,
            style: const TextStyle(fontSize: 13),
            decoration: _inputDecoration(
              label: 'Tempat Lahir',
              hint: 'Contoh: Jakarta',
              icon: Icons.location_city_outlined,
            ),
          ),
          const SizedBox(height: 12),

          // Jenis Kelamin (Editable)
          DropdownButtonFormField<String>(
            initialValue: (_selectedGender == 'LAKI-LAKI' || _selectedGender == 'PEREMPUAN')
                ? _selectedGender
                : null,
            style: const TextStyle(fontSize: 13, color: Colors.black87),
            decoration: _inputDecoration(
              label: 'Jenis Kelamin',
              hint: 'Pilih jenis kelamin',
              icon: Icons.wc_outlined,
            ),
            items: const [
              DropdownMenuItem(
                value: 'LAKI-LAKI',
                child: Text('Laki-laki'),
              ),
              DropdownMenuItem(
                value: 'PEREMPUAN',
                child: Text('Perempuan'),
              ),
            ],
            onChanged: (val) {
              setState(() {
                _selectedGender = val;
              });
            },
          ),
          const SizedBox(height: 12),

          // Alamat (Editable)
          TextFormField(
            controller: _alamatController,
            maxLines: 3,
            style: const TextStyle(fontSize: 13),
            decoration: _inputDecoration(
              label: 'Alamat',
              hint: 'Masukkan alamat sesuai KTP',
              icon: Icons.home_outlined,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLockedField({
    required String label,
    required String value,
    required IconData icon,
  }) {
    final displayValue = value.trim().isEmpty ? 'Tidak terbaca' : value;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F6F4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDCE4DB)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey[600]),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11, color: Colors.grey[700]),
                ),
                const SizedBox(height: 2),
                Text(
                  displayValue,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334533),
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.lock_outline, size: 16, color: Colors.grey),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 18, color: primaryGreen),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFDCE4DB)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFDCE4DB)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: primaryGreen, width: 1.5),
      ),
      filled: true,
      fillColor: Colors.white,
    );
  }

  Widget _buildActions() {
    if (_isEditing) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                _resetFields();
                setState(() {
                  _isEditing = false;
                });
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.grey[700],
                side: const BorderSide(color: Color(0xFFDCE4DB)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
              child: const Text('Batal'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: () {
                if (_formKey.currentState?.validate() ?? true) {
                  Navigator.of(context).pop(_buildResult());
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: primaryGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
              child: const Text('Simpan & Lanjut'),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_buildResult()),
          style: FilledButton.styleFrom(
            backgroundColor: primaryGreen,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          child: const Text('Data Sudah Sesuai'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              _isEditing = true;
            });
          },
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Periksa Ulang'),
          style: OutlinedButton.styleFrom(
            foregroundColor: primaryGreen,
            side: const BorderSide(color: primaryGreen),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(vertical: 11),
          ),
        ),
      ],
    );
  }
}
