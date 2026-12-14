import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:lumos_store/services/app_update_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:lumos_store/widgets/app_update_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const installerChannel = MethodChannel('app-update-test');
  final managers = <AppUpdateManager>[];
  final temporaryDirectories = <Directory>[];

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(installerChannel, (call) async => true);
  });

  tearDown(() async {
    for (final manager in managers) {
      manager.dispose();
    }
    managers.clear();
    for (final directory in temporaryDirectories) {
      if (await directory.exists()) await directory.delete(recursive: true);
    }
    temporaryDirectories.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(installerChannel, null);
  });

  AppUpdateInfo release({
    int latestBuild = 2,
    int minimumBuild = 1,
    bool forceUpdate = false,
    int fileSize = 4,
    String? checksum,
    String apkUrl = 'https://updates.example.com/app.apk',
  }) {
    return AppUpdateInfo(
      currentVersion: '1.0.0',
      latestVersion: '1.0.1',
      latestBuildNumber: latestBuild,
      minimumVersion: '1.0.0',
      minimumBuildNumber: minimumBuild,
      forceUpdate: forceUpdate,
      updateMessage: 'Update available',
      apkUrl: apkUrl,
      fileSize: fileSize,
      sha256: checksum ?? List.filled(64, '0').join(),
      releaseNotes: '',
    );
  }

  AppUpdateManager createManager({
    int installedBuild = 1,
    required http.Client client,
    TempDirectoryLoader? tempDirectoryLoader,
    MethodChannel? channel,
  }) {
    final manager = AppUpdateManager(
      client: client,
      installerChannel: channel ?? installerChannel,
      packageInfoLoader: () async => PackageInfo(
        appName: 'Store',
        packageName: 'com.example.ecommerce_app',
        version: '1.0.0',
        buildNumber: '$installedBuild',
        buildSignature: '',
      ),
      tempDirectoryLoader: tempDirectoryLoader,
      isAndroid: () => true,
      updateUri: Uri.parse('https://api.example.com/mobile/app-update'),
    );
    managers.add(manager);
    return manager;
  }

  Map<String, Object> responseJson({
    int latestBuild = 2,
    int minimumBuild = 1,
    bool forceUpdate = false,
  }) => {
    'available': true,
    'latestVersion': '1.0.1',
    'latestBuildNumber': latestBuild,
    'minimumVersion': '1.0.0',
    'minimumBuildNumber': minimumBuild,
    'forceUpdate': forceUpdate,
    'updateMessage': 'Update available',
    'apkUrl': 'https://updates.example.com/app.apk',
    'fileSize': 4,
    'sha256': List.filled(64, '0').join(),
    'releaseNotes': '',
  };

  test(
    'optional releases remain optional when minimum build is satisfied',
    () async {
      final manager = createManager(
        client: MockClient(
          (_) async => http.Response(jsonEncode(responseJson()), 200),
        ),
      );

      final result = await manager.checkForUpdate();

      expect(result.error, isNull);
      expect(result.update, isNotNull);
      expect(result.mandatory, isFalse);
    },
  );

  test(
    'force update and minimum build both make the update mandatory',
    () async {
      final forced = AppUpdateManager.decide(
        installedBuildNumber: 1,
        release: release(forceUpdate: true),
      );
      final belowMinimum = AppUpdateManager.decide(
        installedBuildNumber: 1,
        release: release(minimumBuild: 2),
      );

      expect(forced.mandatory, isTrue);
      expect(belowMinimum.mandatory, isTrue);
    },
  );

  test(
    'server minimum build makes an older installed build mandatory',
    () async {
      final manager = createManager(
        client: MockClient(
          (_) async =>
              http.Response(jsonEncode(responseJson(minimumBuild: 2)), 200),
        ),
      );

      final result = await manager.checkForUpdate();

      expect(result.update, isNotNull);
      expect(result.mandatory, isTrue);
    },
  );

  test('no update is offered when installed build is current', () async {
    final manager = createManager(
      installedBuild: 2,
      client: MockClient(
        (_) async => http.Response(jsonEncode(responseJson()), 200),
      ),
    );

    final result = await manager.checkForUpdate();

    expect(result.error, isNull);
    expect(result.update, isNull);
    expect(result.mandatory, isFalse);
  });

  test('server can report that no active update is available', () async {
    final manager = createManager(
      client: MockClient(
        (_) async => http.Response('{"available":false}', 200),
      ),
    );

    final result = await manager.checkForUpdate();

    expect(result.error, isNull);
    expect(result.update, isNull);
  });

  test('network failure is returned as a retryable check error', () async {
    final manager = createManager(
      client: MockClient((_) async => throw const SocketException('offline')),
    );

    final result = await manager.checkForUpdate();

    expect(result.update, isNull);
    expect(result.error, isNotNull);
  });

  test('valid APK checksum is verified before installer is opened', () async {
    final bytes = [0x50, 0x4b, 0x03, 0x04];
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'apk-update-test-',
    );
    temporaryDirectories.add(temporaryDirectory);
    final calls = <String>[];
    final channel = MethodChannel('app-update-success-test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return true;
        });

    final manager = createManager(
      client: MockClient((_) async => http.Response.bytes(bytes, 200)),
      tempDirectoryLoader: () async => temporaryDirectory,
      channel: channel,
    );

    await manager.downloadAndInstall(
      release(
        fileSize: bytes.length,
        checksum: sha256.convert(bytes).toString(),
      ),
      onProgress: (_) {},
    );

    expect(calls, ['canInstallPackages', 'verifyApk', 'installApk']);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'relative APK proxy URLs resolve against the mobile API origin',
    () async {
      final bytes = [0x50, 0x4b, 0x03, 0x04];
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'apk-update-test-',
      );
      temporaryDirectories.add(temporaryDirectory);
      Uri? requestedUri;
      final manager = createManager(
        client: MockClient((request) async {
          requestedUri = request.url;
          return http.Response.bytes(bytes, 200);
        }),
        tempDirectoryLoader: () async => temporaryDirectory,
      );

      await manager.downloadAndInstall(
        release(
          fileSize: bytes.length,
          checksum: sha256.convert(bytes).toString(),
          apkUrl: '/api/mobile/app-update/download?build=2',
        ),
        onProgress: (_) {},
      );

      expect(requestedUri?.scheme, 'https');
      expect(requestedUri?.host, 'api.example.com');
      expect(requestedUri?.path, '/api/mobile/app-update/download');
      expect(requestedUri?.queryParameters['build'], '2');
    },
  );

  test(
    'checksum mismatch stops before APK verification or installation',
    () async {
      final bytes = [0x50, 0x4b, 0x03, 0x04];
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'apk-update-test-',
      );
      temporaryDirectories.add(temporaryDirectory);
      final calls = <String>[];
      final channel = MethodChannel('app-update-checksum-test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return true;
          });
      final manager = createManager(
        client: MockClient((_) async => http.Response.bytes(bytes, 200)),
        tempDirectoryLoader: () async => temporaryDirectory,
        channel: channel,
      );

      await expectLater(
        manager.downloadAndInstall(
          release(
            fileSize: bytes.length,
            checksum: List.filled(64, '0').join(),
          ),
          onProgress: (_) {},
        ),
        throwsA(isA<UpdateIntegrityException>()),
      );

      expect(calls, ['canInstallPackages']);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    },
  );

  test('package or signing-certificate mismatch stops installation', () async {
    final bytes = [0x50, 0x4b, 0x03, 0x04];
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'apk-update-test-',
    );
    temporaryDirectories.add(temporaryDirectory);
    final calls = <String>[];
    final channel = MethodChannel('app-update-package-test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return call.method != 'verifyApk';
        });
    final manager = createManager(
      client: MockClient((_) async => http.Response.bytes(bytes, 200)),
      tempDirectoryLoader: () async => temporaryDirectory,
      channel: channel,
    );

    await expectLater(
      manager.downloadAndInstall(
        release(
          fileSize: bytes.length,
          checksum: sha256.convert(bytes).toString(),
        ),
        onProgress: (_) {},
      ),
      throwsA(isA<UpdateIntegrityException>()),
    );

    expect(calls, ['canInstallPackages', 'verifyApk']);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'interrupted download is rejected and permission denial is surfaced',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'apk-update-test-',
      );
      temporaryDirectories.add(temporaryDirectory);
      final manager = createManager(
        client: MockClient((_) async => http.Response.bytes([1, 2], 200)),
        tempDirectoryLoader: () async => temporaryDirectory,
      );

      await expectLater(
        manager.downloadAndInstall(
          release(checksum: List.filled(64, '2').join()),
          onProgress: (_) {},
        ),
        throwsA(isA<UpdateIntegrityException>()),
      );

      final deniedChannel = MethodChannel('app-update-denied-test');
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(deniedChannel, (call) async {
            calls.add(call.method);
            return false;
          });
      final deniedManager = createManager(
        client: MockClient((_) async => fail('Download must not start')),
        channel: deniedChannel,
      );

      await expectLater(
        deniedManager.downloadAndInstall(release(), onProgress: (_) {}),
        throwsA(isA<UpdateInstallPermissionRequired>()),
      );
      expect(calls, ['canInstallPackages', 'requestInstallPermission']);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(deniedChannel, null);
    },
  );

  testWidgets('mandatory update hides Later and blocks back navigation', (
    tester,
  ) async {
    final manager = createManager(
      client: MockClient((_) async => http.Response('', 500)),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppUpdateDialog(
          update: release(),
          manager: manager,
          mandatory: true,
          onLater: () {},
        ),
      ),
    );

    expect(find.text('LATER'), findsNothing);
    expect(find.text('UPDATE NOW'), findsOneWidget);
    expect(find.text('Current version 1.0.0'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(find.byType(AppUpdateDialog), findsOneWidget);
  });
}
