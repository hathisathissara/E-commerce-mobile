import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../services/app_update_manager.dart';
import '../widgets/app_update_dialog.dart';

class StartupGate extends StatefulWidget {
  final Widget child;

  const StartupGate({super.key, required this.child});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> with WidgetsBindingObserver {
  late final AppUpdateManager _updateManager;
  late final Future<void> _preferencesReady;
  AppUpdateInfo? _mandatoryUpdate;
  AppUpdateInfo? _optionalUpdate;
  int? _dismissedOptionalBuild;
  DateTime? _lastUpdateCheckAt;
  int? _dialogBuildNumber;
  int _dialogRequestId = 0;
  bool _dialogRoutePresented = false;
  bool _dialogMandatory = false;
  bool _updateDialogVisible = false;
  bool _checkingForUpdate = false;

  @override
  void initState() {
    super.initState();
    _updateManager = AppUpdateManager();
    _preferencesReady = _loadUpdatePreferences();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AuthProvider>().initialize();
      unawaited(_checkForUpdate(force: true));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updateManager.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final auth = context.read<AuthProvider>();
    if (auth.isInitialized && auth.isLoggedIn) {
      unawaited(auth.refreshUser());
    }
    unawaited(_checkForUpdate());
  }

  Future<void> _loadUpdatePreferences() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      _dismissedOptionalBuild = preferences.getInt(
        'dismissed_optional_update_build',
      );
      final lastChecked = preferences.getInt('last_app_update_check_ms');
      if (lastChecked != null) {
        _lastUpdateCheckAt = DateTime.fromMillisecondsSinceEpoch(lastChecked);
      }
    } catch (error) {
      debugPrint('Could not restore app update preferences: $error');
    }
  }

  Future<void> _checkForUpdate({bool force = false}) async {
    if (_checkingForUpdate) return;
    _checkingForUpdate = true;
    await _preferencesReady;
    if (!mounted) {
      _checkingForUpdate = false;
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastUpdateCheckAt != null &&
        now.difference(_lastUpdateCheckAt!) < const Duration(hours: 6)) {
      _checkingForUpdate = false;
      return;
    }

    final result = await _updateManager.checkForUpdate();
    _checkingForUpdate = false;
    if (!mounted) return;
    _lastUpdateCheckAt = now;
    unawaited(_storeLastUpdateCheck(now));

    if (result.error != null) {
      if (context.read<AuthProvider>().isInitialized) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Could not check for app updates.'),
              action: SnackBarAction(
                label: 'RETRY',
                onPressed: () => unawaited(_checkForUpdate(force: true)),
              ),
            ),
          );
        });
      }
      return;
    }

    final update = result.update;
    if (update == null) {
      _mandatoryUpdate = null;
      _optionalUpdate = null;
      if (_updateDialogVisible) {
        if (_dialogRoutePresented) {
          Navigator.of(context, rootNavigator: true).pop();
        } else {
          _dialogRequestId += 1;
          _updateDialogVisible = false;
          _dialogBuildNumber = null;
        }
      }
      return;
    }

    if (result.mandatory) {
      _mandatoryUpdate = update;
      _optionalUpdate = null;
      _showUpdateDialog(update, mandatory: true);
    } else {
      _optionalUpdate = update;
      if (context.read<AuthProvider>().isInitialized &&
          _dismissedOptionalBuild != update.latestBuildNumber) {
        _showUpdateDialog(update, mandatory: false);
      }
    }
  }

  Future<void> _storeDismissedOptionalBuild(int buildNumber) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setInt(
        'dismissed_optional_update_build',
        buildNumber,
      );
      if (!saved) debugPrint('Could not save dismissed app update version.');
    } catch (error) {
      debugPrint('Could not save dismissed app update version: $error');
    }
  }

  Future<void> _storeLastUpdateCheck(DateTime checkedAt) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setInt(
        'last_app_update_check_ms',
        checkedAt.millisecondsSinceEpoch,
      );
      if (!saved) debugPrint('Could not save the last app update check time.');
    } catch (error) {
      debugPrint('Could not save the last app update check time: $error');
    }
  }

  void _showUpdateDialog(AppUpdateInfo update, {required bool mandatory}) {
    if (!mounted) return;
    if (_updateDialogVisible) {
      if (_dialogBuildNumber == update.latestBuildNumber &&
          _dialogMandatory == mandatory) {
        return;
      }
      if (_dialogRoutePresented) {
        Navigator.of(context, rootNavigator: true).pop();
        return;
      }
      _updateDialogVisible = false;
    }

    _updateDialogVisible = true;
    _dialogBuildNumber = update.latestBuildNumber;
    _dialogMandatory = mandatory;
    final requestId = ++_dialogRequestId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || requestId != _dialogRequestId) return;
      _dialogRoutePresented = true;
      showDialog<void>(
        context: context,
        barrierDismissible: !mandatory,
        builder: (dialogContext) => AppUpdateDialog(
          update: update,
          manager: _updateManager,
          mandatory: mandatory,
          onLater: () {
            _dismissedOptionalBuild = update.latestBuildNumber;
            unawaited(_storeDismissedOptionalBuild(update.latestBuildNumber));
            Navigator.of(dialogContext).pop();
          },
        ),
      ).whenComplete(() {
        if (!mounted) return;
        if (!_dialogMandatory &&
            _dialogBuildNumber != null &&
            _dismissedOptionalBuild != _dialogBuildNumber) {
          _dismissedOptionalBuild = _dialogBuildNumber;
          unawaited(_storeDismissedOptionalBuild(_dialogBuildNumber!));
        }
        _dialogRoutePresented = false;
        setState(() {
          _updateDialogVisible = false;
          _dialogBuildNumber = null;
        });
        final pendingMandatory = _mandatoryUpdate;
        if (pendingMandatory != null) {
          _showUpdateDialog(pendingMandatory, mandatory: true);
          return;
        }

        final pendingOptional = _optionalUpdate;
        if (pendingOptional != null &&
            _dismissedOptionalBuild != pendingOptional.latestBuildNumber) {
          _showUpdateDialog(pendingOptional, mandatory: false);
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        if (auth.isInitialized &&
            _optionalUpdate != null &&
            _dismissedOptionalBuild != _optionalUpdate!.latestBuildNumber) {
          _showUpdateDialog(_optionalUpdate!, mandatory: false);
        }
        if (!auth.isInitialized) {
          return const _StartupSplash();
        }
        if (auth.initializationError != null) {
          return _StartupFailure(auth: auth);
        }
        return widget.child;
      },
    );
  }
}

class _StartupSplash extends StatelessWidget {
  const _StartupSplash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Image.asset(
                'assets/images/app_icon.png',
                width: 96,
                height: 96,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'THE LUMOS STORE',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.4,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Preparing your store...',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 26),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartupFailure extends StatelessWidget {
  final AuthProvider auth;

  const _StartupFailure({required this.auth});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset(
                    'assets/images/app_icon.png',
                    width: 82,
                    height: 82,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  "We couldn't start the app",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                Text(
                  auth.initializationError ??
                      'Something went wrong while preparing the store.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 26),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: () => auth.initialize(force: true),
                    child: const Text(
                      'RETRY',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.black,
                      side: BorderSide(
                        color: Colors.black.withValues(alpha: 0.18),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: () => auth.continueAsGuest(),
                    child: const Text(
                      'CONTINUE AS GUEST',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
