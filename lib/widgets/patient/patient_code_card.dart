import 'package:flutter/material.dart';

class PatientCodeCard extends StatelessWidget {
  final String patientCode;
  final bool qrLoading;
  final bool isVerified;
  final VoidCallback? onCopyCode;
  final VoidCallback? onShowQr;
  final VoidCallback? onVerifyTap;

  const PatientCodeCard({
    super.key,
    required this.patientCode,
    required this.qrLoading,
    this.isVerified = true,
    required this.onCopyCode,
    required this.onShowQr,
    this.onVerifyTap,
  });

  static const Color primaryGreen = Color(0xFF4D8F00);
  static const Color lightGreen = Color(0xFFEAF5E8);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: primaryGreen,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: primaryGreen.withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isVerified ? Icons.badge_outlined : Icons.lock_outline_rounded,
                size: 20,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    const Text(
                      'KODE UNIK PASIEN',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: Colors.white,
                      ),
                    ),
                    if (!isVerified) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.25),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'TERKUNCI',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _ActionButton(
                icon: Icons.copy_rounded,
                tooltip: isVerified ? 'Salin kode' : 'Verifikasi KTP untuk membuka',
                onTap: onCopyCode,
              ),
              const SizedBox(width: 8),
              _ActionButton(
                icon: isVerified ? Icons.qr_code_2_rounded : Icons.lock_rounded,
                tooltip: isVerified ? 'Tampilkan QR' : 'Verifikasi KTP untuk membuka QR',
                onTap: onShowQr,
                loading: qrLoading,
                highlighted: true,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.20),
              borderRadius: BorderRadius.circular(16),
            ),
            child: isVerified
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      patientCode,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: lightGreen,
                      ),
                    ),
                  )
                : Row(
                    children: [
                      const Text(
                        '•••• •••• ••••',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2.0,
                          color: lightGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '(Perlu Verifikasi)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: lightGreen.withOpacity(0.75),
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isVerified
                    ? Icons.verified_user_outlined
                    : Icons.shield_outlined,
                size: 16,
                color: lightGreen.withOpacity(0.85),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isVerified
                      ? 'Tunjukkan kode ini ke Petugas RS saat pendaftaran, atau '
                          'ketuk ikon QR di atas untuk menampilkan QR pasien.'
                      : 'Kode pasien dan QR terlindungi. Lakukan verifikasi KTP '
                          'dan swafoto agar dapat digunakan saat pendaftaran RS.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: lightGreen.withOpacity(0.85),
                  ),
                ),
              ),
            ],
          ),
          if (!isVerified && onVerifyTap != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onVerifyTap,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.black.withOpacity(0.18),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                label: const Text(
                  'Verifikasi Sekarang',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool loading;
  final bool highlighted;

  const _ActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.loading = false,
    this.highlighted = false,
  });

  static const Color primaryGreen = Color(0xFF4D8F00);
  static const Color darkGreen = Color(0xFF185C22);

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: highlighted ? primaryGreen : Colors.white.withOpacity(0.75),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Center(
              child: loading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: highlighted ? Colors.white : primaryGreen,
                      ),
                    )
                  : Icon(
                      icon,
                      size: 18,
                      color: highlighted ? Colors.white : darkGreen,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
