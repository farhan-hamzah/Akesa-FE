import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/api_config.dart';
import '../../services/akesa_api.dart';
import '../../theme/app_colors.dart';
import 'ui_kit.dart';

bool _isPdfBytes(Uint8List bytes) {
  return bytes.length >= 4 &&
      bytes[0] == 0x25 && // %
      bytes[1] == 0x50 && // P
      bytes[2] == 0x44 && // D
      bytes[3] == 0x46; // F
}

Future<void> showLicenseDocumentDialog({
  required BuildContext context,
  required String title,
  required Future<Uint8List> Function() loadDocumentBytes,
  required AkesaApi api,
  required String endpointPath,
  String? externalOrStoredUrl,
  String filePrefix = 'izin_operasional',
}) async {
  final rawUrl = (externalOrStoredUrl ?? '').trim();
  final isExternalLink =
      rawUrl.toLowerCase().startsWith('http://') ||
      rawUrl.toLowerCase().startsWith('https://');

  if (isExternalLink) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tautan berkas legalitas eksternal:',
              style: TextStyle(fontSize: 12, color: kMuted),
            ),
            const SizedBox(height: 8),
            SelectableText(
              rawUrl,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0B5CAD),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              final uri = Uri.tryParse(rawUrl);
              if (uri != null) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text('Buka Tautan'),
          ),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: rawUrl));
              Navigator.pop(ctx);
              showSnack(context, 'Tautan dokumen disalin ke clipboard.');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Salin Tautan'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
    return;
  }

  final documentFuture = loadDocumentBytes();

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 440,
          child: FutureBuilder<Uint8List>(
            future: documentFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 220,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primaryGreen,
                    ),
                  ),
                );
              }

              if (snapshot.hasError ||
                  !snapshot.hasData ||
                  snapshot.data!.isEmpty) {
                return const SizedBox(
                  height: 160,
                  child: Center(
                    child: Text(
                      'Berkas legalitas tidak dapat dimuat.\nPastikan berkas dokumen PDF yang valid telah diunggah.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }

              final bytes = snapshot.data!;
              if (_isPdfBytes(bytes)) {
                final sizeKb = (bytes.length / 1024).toStringAsFixed(1);
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDF7F7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF5C6CB)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEBEE),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.picture_as_pdf_rounded,
                          color: Color(0xFFD32F2F),
                          size: 36,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Surat Izin Operasional (PDF)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textGreen,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ukuran berkas: $sizeKb KB • Siap dibuka',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.secondaryText,
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () async {
                            try {
                              if (!kIsWeb &&
                                  (Platform.isWindows ||
                                      Platform.isMacOS ||
                                      Platform.isLinux)) {
                                final tempDir = await getTemporaryDirectory();
                                final safePrefix = filePrefix.replaceAll(
                                  RegExp(r'[^a-zA-Z0-9_-]'),
                                  '_',
                                );
                                final pdfFile = File(
                                  '${tempDir.path}/$safePrefix.pdf',
                                );
                                await pdfFile.writeAsBytes(bytes, flush: true);
                                final opened = await launchUrl(
                                  Uri.file(pdfFile.path),
                                );
                                if (!opened && context.mounted) {
                                  showSnack(
                                    context,
                                    'Gagal membuka aplikasi pembaca PDF.',
                                    error: true,
                                  );
                                }
                              } else {
                                final token = await api.getSessionToken() ?? '';
                                final uri = Uri.parse(
                                  '${ApiConfig.baseUrl}$endpointPath?token=${Uri.encodeQueryComponent(token)}',
                                );
                                final opened = await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                                if (!opened && context.mounted) {
                                  showSnack(
                                    context,
                                    'Gagal membuka berkas PDF di peramban.',
                                    error: true,
                                  );
                                }
                              }
                            } catch (e) {
                              if (context.mounted) {
                                showSnack(
                                  context,
                                  'Gagal membuka berkas PDF: $e',
                                  error: true,
                                );
                              }
                            }
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD32F2F),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: const Text(
                            'Buka Dokumen PDF',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 460),
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Format berkas tidak dapat ditampilkan secara langsung.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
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

