import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../services/language_provider.dart';
import '../theme/app_theme.dart';

class ProfileAvatar extends StatelessWidget {
  final String? imageUrl;
  final String name;
  final double size;
  final double borderRadius;
  final Gradient? fallbackGradient;

  const ProfileAvatar({
    super.key,
    required this.imageUrl,
    required this.name,
    this.size = 48,
    this.borderRadius = 24,
    this.fallbackGradient,
  });

  String get _initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'K';
    return trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final hasUrl = imageUrl != null && imageUrl!.trim().isNotEmpty;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final avatarGradient = fallbackGradient ??
        (primaryColor == AppColors.slate
            ? AppColors.slateGradient
            : AppColors.terracottaGradient);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: avatarGradient,
        ),
        alignment: Alignment.center,
        child: hasUrl
            ? CachedNetworkImage(
                imageUrl: imageUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                placeholder: (_, __) => Text(
                  _initial,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * 0.4,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                errorWidget: (_, __, ___) => Text(
                  _initial,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * 0.4,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            : Text(
                _initial,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }
}

class ProfileImagePickerSheet {
  static Future<void> show(
    BuildContext context, {
    required bool hasExistingImage,
    required Future<void> Function(XFile file) onPicked,
    Future<void> Function()? onRemove,
  }) async {
    final picker = ImagePicker();
    final lang = context.read<LanguageProvider>();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(
                    Icons.photo_library_outlined,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                  title: Text(lang.t('choose_from_gallery')),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final file = await picker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 85,
                      maxWidth: 1200,
                    );
                    if (file != null) await onPicked(file);
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.camera_alt_outlined,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                  title: Text(lang.t('take_photo')),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final file = await picker.pickImage(
                      source: ImageSource.camera,
                      imageQuality: 85,
                      maxWidth: 1200,
                    );
                    if (file != null) await onPicked(file);
                  },
                ),
                if (hasExistingImage && onRemove != null)
                  ListTile(
                    leading: const Icon(Icons.delete_outline, color: AppColors.danger),
                    title: Text(
                      lang.t('remove_photo'),
                      style: const TextStyle(color: AppColors.danger),
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await onRemove();
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
