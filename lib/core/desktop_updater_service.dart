import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'constants.dart';
import 'desktop_updater_stub.dart'
    if (dart.library.io) 'desktop_updater_io.dart' as platform_updater;
import 'localization/noesis_l10n.dart';
import 'noesis_crm_service.dart';

class DesktopUpdateInfo {
  const DesktopUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.installerUrl,
    required this.forceUpdate,
  });

  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final String installerUrl;
  final bool forceUpdate;

  bool get hasUpdate =>
      DesktopUpdaterService.compareVersions(latestVersion, currentVersion) > 0;
}

class DesktopUpdaterService {
  DesktopUpdaterService._();
  static final DesktopUpdaterService instance = DesktopUpdaterService._();

  final ValueNotifier<DesktopUpdateInfo?> availableUpdateNotifier =
      ValueNotifier<DesktopUpdateInfo?>(null);
  final ValueNotifier<double?> downloadProgressNotifier =
      ValueNotifier<double?>(null);
  final ValueNotifier<bool> isCheckingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isInstallingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String?> errorNotifier = ValueNotifier<String?>(null);

  Timer? _periodicTimer;
  DateTime? _lastCheckAt;
  String? _lastGithubEtag;
  Map<String, dynamic>? _cachedGithubJson;

  bool get isSupported =>
      !kIsWeb && platform_updater.isWindowsDesktopUpdaterSupported;

  /// Inicia verificação periódica em segundo plano usando ETag do GitHub (sem consultar Supabase).
  void startPeriodicChecks({Duration interval = const Duration(minutes: 10)}) {
    if (!isSupported) return;
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(interval, (_) {
      unawaited(checkForUpdates(silent: true));
    });
  }

  void stopPeriodicChecks() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  static List<int> _parseSemver(String raw) {
    final clean = raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
    final parts = clean.split('.');
    return List<int>.generate(3, (i) {
      if (i >= parts.length) return 0;
      return int.tryParse(parts[i].trim()) ?? 0;
    });
  }

  static int compareVersions(String a, String b) {
    final pa = _parseSemver(a);
    final pb = _parseSemver(b);
    for (int i = 0; i < 3; i++) {
      if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
    }
    return 0;
  }

  /// Verifica atualizações combinando `version_control` em memória e GitHub Releases (com ETag/304).
  Future<DesktopUpdateInfo?> checkForUpdates({bool silent = true, bool force = false}) async {
    if (!isSupported || isCheckingNotifier.value) {
      return availableUpdateNotifier.value;
    }

    final now = DateTime.now();
    if (silent &&
        !force &&
        _lastCheckAt != null &&
        now.difference(_lastCheckAt!) < const Duration(minutes: 2)) {
      return availableUpdateNotifier.value;
    }

    isCheckingNotifier.value = true;
    errorNotifier.value = null;

    try {
      _lastCheckAt = now;
      const currentVersion = AsterConstants.appVersion;
      final vc = NoesisCrmService.instance.configNotifier.value.versionControl;
      var latestVersion = (vc['latest_version'] ?? '').toString().trim();
      final minSupported = (vc['min_supported_version'] ?? '').toString().trim();
      var forceUpdate = vc['force_update'] == true;
      var releaseNotes = (vc['release_notes'] ?? '').toString().trim();
      var installerUrl = (vc['download_url'] ?? '').toString().trim();

      if (minSupported.isNotEmpty && compareVersions(minSupported, currentVersion) > 0) {
        forceUpdate = true;
      }

      // Consulta GitHub Releases com ETag (304 Not Modified não consome cota da API do GitHub e não usa Supabase)
      try {
        final headers = <String, String>{
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'Noesis-Desktop-Updater',
          'If-None-Match': ?_lastGithubEtag,
        };
        final ghRes = await http
            .get(
              Uri.parse(AsterConstants.githubReleasesApiLatestUrl),
              headers: headers,
            )
            .timeout(const Duration(seconds: 8));

        Map<String, dynamic>? json;
        if (ghRes.statusCode == 200) {
          final decoded = jsonDecode(ghRes.body);
          if (decoded is Map) {
            json = Map<String, dynamic>.from(decoded);
            _cachedGithubJson = json;
            final etag = ghRes.headers['etag'];
            if (etag != null && etag.isNotEmpty) {
              _lastGithubEtag = etag;
            }
          }
        } else if (ghRes.statusCode == 304 && _cachedGithubJson != null) {
          json = _cachedGithubJson;
        }

        if (json != null) {
          final tagName = (json['tag_name'] ?? '').toString().trim();
          final cleanTag = tagName.replaceFirst(RegExp(r'^[vV]'), '');
          if (cleanTag.isNotEmpty &&
              (latestVersion.isEmpty || compareVersions(cleanTag, latestVersion) > 0)) {
            latestVersion = cleanTag;
            final bodyNotes = (json['body'] ?? '').toString().trim();
            if (bodyNotes.isNotEmpty) {
              releaseNotes = bodyNotes;
            }
          }
          final assets = json['assets'];
          if (assets is List) {
            for (final asset in assets) {
              if (asset is! Map) continue;
              final name = (asset['name'] ?? '').toString().toLowerCase();
              final dl = (asset['browser_download_url'] ?? '').toString().trim();
              if (name.endsWith('-windows-x64-setup.exe') || name.endsWith('.exe')) {
                if (dl.isNotEmpty) {
                  installerUrl = dl;
                  break;
                }
              }
            }
          }
        }
      } catch (_) {
        // Fallback silencioso: mantém dados em memória se o GitHub estiver inacessível
      }

      if (latestVersion.isEmpty) {
        latestVersion = currentVersion;
      }

      if (installerUrl.isEmpty || !installerUrl.toLowerCase().endsWith('.exe')) {
        installerUrl =
            'https://github.com/zAstergun/Noesis/releases/download/v$latestVersion/noesis-v$latestVersion-windows-x64-setup.exe';
      }

      final info = DesktopUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: latestVersion,
        releaseNotes: releaseNotes,
        installerUrl: installerUrl,
        forceUpdate: forceUpdate,
      );

      availableUpdateNotifier.value = info.hasUpdate ? info : null;
      return info;
    } catch (e) {
      if (!silent) {
        errorNotifier.value = NoesisL10n.tr('Não foi possível verificar atualizações: {err}', {
          'err': '$e',
        });
      }
      return null;
    } finally {
      isCheckingNotifier.value = false;
    }
  }

  /// Baixa o instalador Windows e executa a atualização silenciosa com reinício automático.
  Future<bool> downloadAndInstallUpdate() async {
    final info = availableUpdateNotifier.value;
    if (!isSupported || info == null || isInstallingNotifier.value) return false;

    isInstallingNotifier.value = true;
    errorNotifier.value = null;
    downloadProgressNotifier.value = 0.0;

    try {
      final path = await platform_updater.downloadWindowsInstaller(
        url: info.installerUrl,
        fileName: 'noesis-v${info.latestVersion}-windows-x64-setup.exe',
        onProgress: (p) {
          downloadProgressNotifier.value = p;
        },
      );
      await platform_updater.launchInstallerAndExit(path);
      return true;
    } catch (e) {
      errorNotifier.value = NoesisL10n.tr('Falha ao baixar ou instalar atualização: {err}', {
        'err': '$e',
      });
      downloadProgressNotifier.value = null;
      isInstallingNotifier.value = false;
      return false;
    }
  }
}
