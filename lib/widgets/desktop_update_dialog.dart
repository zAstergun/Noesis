import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/constants.dart';
import '../core/desktop_updater_service.dart';
import '../core/localization/noesis_l10n.dart';
import '../core/theme.dart';

Future<void> showDesktopUpdateModal(BuildContext context) async {
  final updater = DesktopUpdaterService.instance;
  final info = updater.availableUpdateNotifier.value;
  if (info == null || !info.hasUpdate) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: !info.forceUpdate,
    builder: (dialogContext) {
      final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
      final cardCol = AsterTheme.card(dialogContext);
      final textCol = AsterTheme.text(dialogContext);
      final mutedCol = AsterTheme.textMuted(dialogContext);
      final surfaceAlt = AsterTheme.surfaceAlt(dialogContext);

      return ListenableBuilder(
        listenable: Listenable.merge([
          updater.downloadProgressNotifier,
          updater.isInstallingNotifier,
          updater.errorNotifier,
        ]),
        builder: (ctx, _) {
          final progress = updater.downloadProgressNotifier.value;
          final isInstalling = updater.isInstallingNotifier.value;
          final error = updater.errorNotifier.value;
          final pct = progress != null ? (progress * 100).round().clamp(0, 100) : 0;

          return PopScope(
            canPop: !info.forceUpdate && !isInstalling,
            child: Dialog(
              backgroundColor: cardCol,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AsterConstants.lavanda.withValues(alpha: isDark ? 0.22 : 0.14),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.system_update_alt_rounded,
                              color: AsterConstants.lavanda,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ctx.tr('Nova versão do Noesis disponível'),
                                  style: GoogleFonts.manrope(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: textCol,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'v${info.currentVersion}  →  v${info.latestVersion}',
                                  style: GoogleFonts.manrope(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AsterConstants.menta,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (info.releaseNotes.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: surfaceAlt,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 160),
                            child: SingleChildScrollView(
                              child: Text(
                                info.releaseNotes,
                                style: GoogleFonts.manrope(
                                  fontSize: 12.5,
                                  height: 1.45,
                                  color: mutedCol,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (isInstalling) ...[
                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              progress != null && progress >= 1.0
                                  ? ctx.tr('Iniciando instalador...')
                                  : ctx.tr('Baixando atualização...'),
                              style: GoogleFonts.manrope(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: textCol,
                              ),
                            ),
                            Text(
                              '$pct%',
                              style: GoogleFonts.manrope(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AsterConstants.lavanda,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 8,
                            backgroundColor: surfaceAlt,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AsterConstants.lavanda,
                            ),
                          ),
                        ),
                      ],
                      if (error != null && error.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AsterConstants.coral.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            error,
                            style: GoogleFonts.manrope(
                              fontSize: 12,
                              color: AsterConstants.coral,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          if (!info.forceUpdate && !isInstalling)
                            Expanded(
                              child: TextButton(
                                onPressed: () => Navigator.of(dialogContext).pop(),
                                child: Text(
                                  ctx.tr('Depois'),
                                  style: GoogleFonts.manrope(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: mutedCol,
                                  ),
                                ),
                              ),
                            ),
                          if (!info.forceUpdate && !isInstalling) const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              key: const Key('desktop_update_now_button'),
                              onPressed: isInstalling
                                  ? null
                                  : () => unawaited(updater.downloadAndInstallUpdate()),
                              icon: const Icon(Icons.download_rounded, size: 18),
                              label: Text(
                                isInstalling
                                    ? ctx.tr('Atualizando...')
                                    : ctx.tr('Atualizar e Reiniciar'),
                                style: GoogleFonts.manrope(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AsterConstants.lavanda,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
