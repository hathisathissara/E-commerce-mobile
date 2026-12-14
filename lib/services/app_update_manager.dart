import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'api_service.dart';

typedef PackageInfoLoader = Future<PackageInfo> Function();
typedef TempDirectoryLoader = Future<Directory> Function();

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final int latestBuildNumber;
  final String minimumVersion;
  final int minimumBuildNumber;
  final bool forceUpdate;
  final String updateMessage;
  final String apkUrl;
  final int fileSize;
  final String sha256;
  final String releaseNotes;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.minimumVersion,
    required this.minimumBuildNumber,
    required this.forceUpdate,
    required this.updateMessage,
    required this.apkUrl,
    required this.fileSize,
    required this.sha256,
    required this.releaseNotes,
  });

  factory AppUpdateInfo.fromJson(
    Map<String, dynamic> json, {
    required String currentVersion,
  }) {
    final latestBuild = json['latestBuildNumber'];
    final minimumBuild = json['minimumBuildNumber'];
    final fileSize = json['fileSize'];
    final apkUrl = json['apkUrl'];
    final checksum = json['sha256'];
    final uri = apkUrl is String ? Uri.tryParse(apkUrl) : null;

    if (json['available'] != true ||
        json['latestVersion'] is! String ||
        latestBuild is! int ||
        json['minimumVersion'] is! String ||
        minimumBuild is! int ||
        json['forceUpdate'] is! bool ||
        fileSize is! int ||
        fileSize < 1 ||
        checksum is! String ||
        !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(checksum) ||
        uri == null ||
        (!uri.hasScheme && uri.hasAuthority) ||
        (uri.hasScheme && uri.scheme != 'https') ||
        latestBuild < 1 ||
        minimumBuild < 1 ||
        minimumBuild > latestBuild) {
      throw const FormatException(
        'The update server returned invalid release data.',
      );
    }

    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: json['latestVersion'] as String,
      latestBuildNumber: latestBuild,
      minimumVersion: json['minimumVersion'] as String,
      minimumBuildNumber: minimumBuild,
      forceUpdate: json['forceUpdate'] as bool,
      updateMessage: json['updateMessage'] is String
          ? json['updateMessage'] as String
          : '',
      apkUrl: apkUrl as String,
      fileSize: fileSize,
      sha256: checksum.toLowerCase(),
      releaseNotes: json['releaseNotes'] is String
          ? json['releaseNotes'] as String
          : '',
    );
  }
}

class UpdateDecision {
  final bool available;
  final bool mandatory;

  const UpdateDecision({required this.available, required this.mandatory});
}

class AppUpdateCheckResult {
  final AppUpdateInfo? update;
  final String? error;
  final bool mandatory;

  const AppUpdateCheckResult({this.update, this.error, this.mandatory = false});
}

class UpdateInstallPermissionRequired implements Exception {
  const UpdateInstallPermissionRequired();

  @override
  String toString() =>
      'Allow this app to install unknown apps in Android settings, then retry.';
}

class UpdateIntegrityException implements Exception {
  const UpdateIntegrityException();

  @override
  String toString() =>
      'The downloaded APK did not match this app or its signing certificate.';
}

class AppUpdateManager {
  static const MethodChannel _defaultInstallerChannel = MethodChannel(
    'com.example.ecommerce_app/apk_installer',
  );
  static const Duration _downloadTimeout = Duration(minutes: 5);

  final http.Client _client;
  final MethodChannel _installerChannel;
  final PackageInfoLoader _packageInfoLoader;
  final TempDirectoryLoader _tempDirectoryLoader;
  final bool Function() _isAndroid;
  final Uri _updateUri;

  AppUpdateManager({
    http.Client? client,
    MethodChannel? installerChannel,
    PackageInfoLoader? packageInfoLoader,
    TempDirectoryLoader? tempDirectoryLoader,
    bool Function()? isAndroid,
    Uri? updateUri,
  }) : _client = client ?? http.Client(),
       _installerChannel = installerChannel ?? _defaultInstallerChannel,
       _packageInfoLoader = packageInfoLoader ?? PackageInfo.fromPlatform,
       _tempDirectoryLoader = tempDirectoryLoader ?? getTemporaryDirectory,
       _isAndroid = isAndroid ?? (() => Platform.isAndroid),
       _updateUri =
           updateUri ??
           Uri.parse(
             '${ApiService.baseUrl}/mobile/app-update?platform=android',
           );

  static UpdateDecision decide({
    required int installedBuildNumber,
    required AppUpdateInfo release,
  }) {
    final available = installedBuildNumber < release.latestBuildNumber;
    return UpdateDecision(
      available: available,
      mandatory:
          available &&
          (release.forceUpdate ||
              installedBuildNumber < release.minimumBuildNumber),
    );
  }

  Future<AppUpdateCheckResult> checkForUpdate() async {
    if (!_isAndroid()) return const AppUpdateCheckResult();

    try {
      final packageInfo = await _packageInfoLoader();
      final installedBuild = int.tryParse(packageInfo.buildNumber);
      if (installedBuild == null || installedBuild < 0) {
        throw const FormatException(
          'The installed app build number is invalid.',
        );
      }

      final response = await _client
          .get(_updateUri)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw ApiException(
          'Update check failed with HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('The update server response is invalid.');
      }
      if (decoded['available'] == false) {
        return const AppUpdateCheckResult();
      }

      final release = AppUpdateInfo.fromJson(
        decoded,
        currentVersion: packageInfo.version,
      );
      final decision = AppUpdateManager.decide(
        installedBuildNumber: installedBuild,
        release: release,
      );
      return AppUpdateCheckResult(
        update: decision.available ? release : null,
        mandatory: decision.available && decision.mandatory,
      );
    } catch (error) {
      return AppUpdateCheckResult(
        error: error is ApiException || error is FormatException
            ? error.toString()
            : 'Could not check for app updates. Check your connection and retry.',
      );
    }
  }

  Future<void> downloadAndInstall(
    AppUpdateInfo release, {
    required void Function(double progress) onProgress,
  }) async {
    final canInstall =
        await _installerChannel.invokeMethod<bool>('canInstallPackages') ??
        false;
    if (!canInstall) {
      await _installerChannel.invokeMethod<bool>('requestInstallPermission');
      throw const UpdateInstallPermissionRequired();
    }

    final apkFile = await _downloadAndVerify(release, onProgress);
    final verified =
        await _installerChannel.invokeMethod<bool>('verifyApk', {
          'path': apkFile.path,
        }) ??
        false;
    if (!verified) {
      await apkFile.delete().catchError((_) => apkFile);
      throw const UpdateIntegrityException();
    }

    final started =
        await _installerChannel.invokeMethod<bool>('installApk', {
          'path': apkFile.path,
        }) ??
        false;
    if (!started) throw const UpdateInstallPermissionRequired();
  }

  Future<File> _downloadAndVerify(
    AppUpdateInfo release,
    void Function(double progress) onProgress,
  ) async {
    final directory = await _tempDirectoryLoader();
    final updateDirectory = Directory(
      '${directory.path}${Platform.pathSeparator}app-updates',
    );
    await updateDirectory.create(recursive: true);

    final destination = File(
      '${updateDirectory.path}${Platform.pathSeparator}release-${release.latestBuildNumber}.apk',
    );
    if (await destination.exists()) {
      final valid = await _isValidCachedApk(destination, release);
      if (valid) {
        onProgress(1);
        return destination;
      }
      await destination.delete();
    }

    final partial = File('${destination.path}.part');
    if (await partial.exists()) await partial.delete();
    final downloadUri = Uri.parse(release.apkUrl);
    final request = http.Request(
      'GET',
      downloadUri.hasScheme ? downloadUri : _updateUri.resolveUri(downloadUri),
    );
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw ApiException(
        'APK download failed with HTTP ${response.statusCode}.',
      );
    }
    if (response.contentLength != null &&
        response.contentLength != release.fileSize) {
      throw const UpdateIntegrityException();
    }

    final sink = partial.openWrite();
    var sinkClosed = false;
    var complete = false;
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(_downloadTimeout)) {
        received += chunk.length;
        if (received > release.fileSize) {
          throw const UpdateIntegrityException();
        }
        sink.add(chunk);
        onProgress((received / release.fileSize).clamp(0, 1).toDouble());
      }
      await sink.flush();
      await sink.close();
      sinkClosed = true;

      if (received != release.fileSize) {
        throw const UpdateIntegrityException();
      }
      final actualHash = await _sha256File(partial);
      if (actualHash != release.sha256) {
        throw const UpdateIntegrityException();
      }

      await partial.rename(destination.path);
      complete = true;
      onProgress(1);
      return destination;
    } finally {
      if (!sinkClosed) await sink.close();
      if (!complete && await partial.exists()) await partial.delete();
    }
  }

  Future<bool> _isValidCachedApk(File file, AppUpdateInfo release) async {
    try {
      return await file.length() == release.fileSize &&
          await _sha256File(file) == release.sha256;
    } on FileSystemException {
      return false;
    }
  }

  Future<String> _sha256File(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  void dispose() {
    _client.close();
  }
}
