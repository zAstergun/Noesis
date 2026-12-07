bool get isWindowsDesktopUpdaterSupported => false;

Future<String> downloadWindowsInstaller({
  required String url,
  required String fileName,
  required void Function(double progress) onProgress,
}) async {
  throw UnsupportedError('Desktop updater is only supported on Windows.');
}

Future<void> launchInstallerAndExit(String installerPath) async {
  throw UnsupportedError('Desktop updater is only supported on Windows.');
}
