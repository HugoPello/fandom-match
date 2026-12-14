import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../supabase/supabase_provider.dart';
import '../theme/app_colors.dart';

/// Banner discreto mostrado cuando la app arranca sin credenciales de Supabase.
class SupabaseStatusBanner extends ConsumerWidget {
  const SupabaseStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isConfigured = ref.watch(isSupabaseConfiguredProvider);
    if (isConfigured) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.clashAccent.withValues(alpha: 0.45),
        ),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 18,
            color: AppColors.clashAccent,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Modo local sin --dart-define de Supabase. Usando datos de vista previa.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
