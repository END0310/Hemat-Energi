import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../data/services/api_client.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../electricity/view_models/electricity_view_model.dart';

/// Indikator ramah pengguna ketika perangkat sedang tanpa koneksi internet (NFR-05).
class OfflineStatusBanner extends StatefulWidget {
  const OfflineStatusBanner({super.key});

  /// Mencegah perubahan data saat offline dengan pesan singkat yang ramah pengguna.
  static bool ensureOnlineForWrite(BuildContext context) {
    if (!ApiClient.instance.isOffline.value) {
      return true;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Belum dapat menyimpan perubahan saat offline. Periksa koneksi internet Anda.',
          ),
          backgroundColor: Color(0xFF8C6500),
        ),
      );
    return false;
  }

  @override
  State<OfflineStatusBanner> createState() => _OfflineStatusBannerState();
}

class _OfflineStatusBannerState extends State<OfflineStatusBanner> {
  bool _isRetrying = false;

  Future<void> _retryConnection(BuildContext context) async {
    if (_isRetrying) return;
    setState(() => _isRetrying = true);

    final ok = await ApiClient.instance.checkServerHealth();
    if (!mounted) return;
    setState(() => _isRetrying = false);

    if (ok) {
      if (!context.mounted) return;
      final userId = context.read<AuthProvider>().currentUser?.id;
      if (userId != null) {
        await context.read<ElectricityProvider>().loadAllData(userId);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Koneksi kembali tersambung!'),
          backgroundColor: AppConstants.primaryGreen,
        ),
      );
    } else {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Masih offline. Periksa koneksi internet Anda.'),
          backgroundColor: Color(0xFF8C6500),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ApiClient.instance.isOffline,
      builder: (context, offline, _) {
        if (!offline) return const SizedBox.shrink();

        return Material(
          color: AppConstants.warningBg,
          child: SafeArea(
            bottom: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                border: Border(
                  bottom:
                      BorderSide(color: AppConstants.warningBorder, width: 1),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.wifi_off_rounded,
                    size: 17,
                    color: Color(0xFF8C6500),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Sedang offline • Menampilkan data terakhir',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B4E00),
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed:
                        _isRetrying ? null : () => _retryConnection(context),
                    child: _isRetrying
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF8C6500),
                            ),
                          )
                        : const Text(
                            'Muat ulang',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF8C6500),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
