import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/expressive_shapes.dart';

/// Mẫu ảnh đại diện có sẵn để chọn nhanh trong Hồ sơ.
class AvatarPreset {
  final String id;
  final String label;
  final String glyph;
  final Color color;

  const AvatarPreset({
    required this.id,
    required this.label,
    required this.glyph,
    required this.color,
  });
}

const List<AvatarPreset> kAvatarPresets = [
  AvatarPreset(id: 'preset:panda', label: 'Gấu trúc', glyph: '熊', color: AppColors.clay),
  AvatarPreset(id: 'preset:dragon', label: 'Rồng', glyph: '龙', color: AppColors.fig),
  AvatarPreset(id: 'preset:lotus', label: 'Hoa sen', glyph: '莲', color: AppColors.heather),
  AvatarPreset(id: 'preset:tea', label: 'Trà đạo', glyph: '茶', color: AppColors.olive),
  AvatarPreset(id: 'preset:sky', label: 'Mây trời', glyph: '云', color: AppColors.sky),
  AvatarPreset(id: 'preset:star', label: 'Sao sáng', glyph: '星', color: AppColors.cactus),
];

AvatarPreset? findAvatarPreset(String? avatarUrl) {
  if (avatarUrl == null) return null;
  for (final p in kAvatarPresets) {
    if (p.id == avatarUrl) return p;
  }
  return null;
}

/// Hiển thị ảnh đại diện từ preset, URL mạng hoặc chữ cái đầu tên người dùng.
class UserAvatarBadge extends StatelessWidget {
  final String? avatarUrl;
  final String name;
  final double size;

  const UserAvatarBadge({
    super.key,
    required this.avatarUrl,
    required this.name,
    this.size = 72,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preset = findAvatarPreset(avatarUrl);
    if (preset != null) {
      return _CookieGlyphAvatar(
        size: size,
        color: preset.color,
        glyph: preset.glyph,
      );
    }

    final url = avatarUrl?.trim() ?? '';
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _fallbackAvatar(theme),
          ),
        ),
      );
    }

    return _fallbackAvatar(theme);
  }

  Widget _fallbackAvatar(ThemeData theme) {
    final trimmed = name.trim();
    final initial = trimmed.isNotEmpty ? trimmed.characters.first.toUpperCase() : 'C';
    return _CookieGlyphAvatar(
      size: size,
      color: theme.colorScheme.primary,
      glyph: initial,
    );
  }
}

class _CookieGlyphAvatar extends StatelessWidget {
  final double size;
  final Color color;
  final String glyph;

  const _CookieGlyphAvatar({
    required this.size,
    required this.color,
    required this.glyph,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: color.withValues(alpha: 0.16),
          shape: const CookieBorder(lobes: 12),
        ),
        child: Center(
          child: Text(
            glyph,
            style: TextStyle(
              color: color,
              fontSize: size * 0.42,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
