import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../data/services/api_client.dart';

/// Menampilkan foto bukti meteran baik yang tersimpan di server (`/uploads/...`)
/// maupun file lokal hasil tangkapan kamera/galeri sebelum diunggah.
class MeterPhotoImage extends StatelessWidget {
  final String? fotoPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final Widget? fallback;

  const MeterPhotoImage({
    super.key,
    required this.fotoPath,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
    this.fallback,
  });

  static bool hasDisplayablePath(String? path) {
    if (path == null || path.trim().isEmpty) return false;
    if (ApiClient.instance.isRemoteMediaPath(path)) return true;
    if (kIsWeb) return false;
    return File(path).existsSync();
  }

  @override
  Widget build(BuildContext context) {
    final defaultFallback = fallback ??
        Container(
          width: width ?? 38,
          height: height ?? 38,
          decoration: BoxDecoration(
            color: AppConstants.primaryLightGreen,
            borderRadius: borderRadius,
          ),
          child: const Icon(
            Icons.image_outlined,
            color: AppConstants.primaryGreen,
            size: 18,
          ),
        );

    if (fotoPath == null || fotoPath!.trim().isEmpty) {
      return defaultFallback;
    }

    if (ApiClient.instance.isRemoteMediaPath(fotoPath)) {
      final imageUrl = ApiClient.instance.resolveMediaUrl(fotoPath!);
      return ClipRRect(
        borderRadius: borderRadius,
        child: Image.network(
          imageUrl,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => defaultFallback,
        ),
      );
    }

    if (!kIsWeb && File(fotoPath!).existsSync()) {
      return ClipRRect(
        borderRadius: borderRadius,
        child: Image.file(
          File(fotoPath!),
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => defaultFallback,
        ),
      );
    }

    return defaultFallback;
  }
}
