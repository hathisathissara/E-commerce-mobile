import 'package:material_ui/material_ui.dart';

import '../services/app_update_manager.dart';

class AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo update;
  final AppUpdateManager manager;
  final bool mandatory;
  final VoidCallback onLater;

  const AppUpdateDialog({
    super.key,
    required this.update,
    required this.manager,
    required this.mandatory,
    required this.onLater,
  });

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _error;
  String? _status;

  Future<void> _startUpdate() async {
    setState(() {
      _downloading = true;
      _error = null;
      _status = 'Preparing secure download...';
      _progress = 0;
    });

    try {
      _status = 'Downloading update...';
      await widget.manager.downloadAndInstall(
        widget.update,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      if (mounted) {
        setState(() {
          _status = 'Finish installation in Android, or return to retry.';
          _downloading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _status = null;
          _downloading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final releaseNotes = widget.update.releaseNotes
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    return PopScope(
      canPop: !widget.mandatory,
      child: AlertDialog(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titlePadding: const EdgeInsets.fromLTRB(24, 26, 24, 0),
        contentPadding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
        actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        title: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.system_update_alt_rounded,
                color: colors.primary,
                size: 25,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.mandatory ? 'Update required' : 'Update available',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    'Version ${widget.update.latestVersion}',
                    style: TextStyle(
                      color: colors.onSurface.withValues(alpha: 0.6),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Current version ${widget.update.currentVersion}',
                    style: TextStyle(
                      color: colors.onSurface.withValues(alpha: 0.5),
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.52,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.update.updateMessage.isEmpty
                      ? 'A newer version of The Lumos Store is ready.'
                      : widget.update.updateMessage,
                  style: TextStyle(
                    color: colors.onSurface.withValues(alpha: 0.8),
                    height: 1.45,
                    fontSize: 13,
                  ),
                ),
                if (releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    'WHAT’S NEW',
                    style: TextStyle(
                      color: colors.onSurface.withValues(alpha: 0.55),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...releaseNotes.map(
                    (note) => Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Icon(
                              Icons.circle,
                              size: 6,
                              color: colors.primary,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              note.replaceFirst(RegExp(r'^[-*]\s*'), ''),
                              style: TextStyle(
                                color: colors.onSurface.withValues(alpha: 0.72),
                                height: 1.4,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_status != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _status!,
                    style: TextStyle(
                      color: colors.onSurface.withValues(alpha: 0.65),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _progress == 0 ? null : _progress,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(8),
                    color: colors.primary,
                    backgroundColor: colors.onSurface.withValues(alpha: 0.08),
                  ),
                  if (_progress > 0) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${(_progress * 100).round()}%',
                        style: TextStyle(
                          color: colors.onSurface.withValues(alpha: 0.55),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: colors.error,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (!widget.mandatory)
            TextButton(
              onPressed: _downloading ? null : widget.onLater,
              child: const Text('LATER'),
            ),
          FilledButton(
            onPressed: _downloading ? null : _startUpdate,
            style: FilledButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            ),
            child: Text(
              _error == null ? 'UPDATE NOW' : 'RETRY',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.7,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
