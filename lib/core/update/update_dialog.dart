import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'app_updater.dart';

Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppUpdater updater,
  required AppUpdateInfo update,
  InstalledAppVersion? currentVersion,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _AppUpdateDialog(
      updater: updater,
      update: update,
      currentVersion: currentVersion,
    ),
  );
}

class _AppUpdateDialog extends StatefulWidget {
  const _AppUpdateDialog({
    required this.updater,
    required this.update,
    this.currentVersion,
  });

  final AppUpdater updater;
  final AppUpdateInfo update;
  final InstalledAppVersion? currentVersion;

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  bool _downloading = false;
  bool _installing = false;
  bool _needsPermission = false;
  double? _progress;
  String? _downloadedPath;
  String? _error;

  String _formatSize(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  Future<void> _startDownloadAndInstall() async {
    if (_downloading || _installing) return;
    setState(() {
      _downloading = true;
      _needsPermission = false;
      _progress = null;
      _error = null;
    });

    try {
      final path = await widget.updater.downloadApk(
        widget.update,
        onProgress: (p) {
          if (!mounted) return;
          setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadedPath = path;
      });
      await _triggerInstall(path);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = 'Tải bản cập nhật thất bại. Vui lòng thử lại.';
      });
    }
  }

  Future<void> _triggerInstall(String path) async {
    if (_installing) return;
    setState(() {
      _installing = true;
      _error = null;
    });
    try {
      final result = await widget.updater.installDownloadedApk(path);
      if (!mounted) return;
      switch (result) {
        case InstallApkResult.started:
          Navigator.of(context).pop();
        case InstallApkResult.needsPermission:
          setState(() {
            _installing = false;
            _needsPermission = true;
          });
        case InstallApkResult.unsupported:
          setState(() {
            _installing = false;
            _error = 'Thiết bị không hỗ trợ cài đặt APK trực tiếp.';
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _installing = false;
        _error = 'Không thể mở trình cài đặt APK.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentText = widget.currentVersion != null
        ? 'v${widget.currentVersion!.versionName}'
        : null;
    final sizeBytes = widget.update.assetSizeBytes;

    return AlertDialog(
      icon: Center(
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            PhosphorIconsRegular.arrowCircleUp,
            color: theme.colorScheme.primary,
            size: 24,
          ),
        ),
      ),
      title: Text('Có bản cập nhật mới (${widget.update.tagName})'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              currentText != null
                  ? 'Phiên bản hiện tại: $currentText → Mới: v${widget.update.versionName}'
                  : 'Phiên bản mới: v${widget.update.versionName}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (sizeBytes != null && sizeBytes > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Dung lượng: ${_formatSize(sizeBytes)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (widget.update.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Ghi chú phát hành:',
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Text(
                    widget.update.releaseNotes,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: _progress,
                semanticsLabel: 'Tiến độ tải bản cập nhật',
              ),
              const SizedBox(height: 6),
              Text(
                _progress != null
                    ? 'Đang tải xuống... ${(_progress! * 100).round()}%'
                    : 'Đang tải xuống...',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_needsPermission) ...[
              const SizedBox(height: 12),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  'Android cần cấp quyền cài đặt ứng dụng từ nguồn này. Sau khi bật quyền xong, bấm "Cài đặt ngay" bên dưới.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _downloading || _installing
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('Để sau'),
        ),
        if (_downloadedPath != null && (_needsPermission || _error != null))
          FilledButton(
            onPressed: _installing
                ? null
                : () => _triggerInstall(_downloadedPath!),
            child: const Text('Cài đặt ngay'),
          )
        else
          FilledButton(
            onPressed: _downloading || _installing
                ? null
                : _startDownloadAndInstall,
            child: Text(_error != null ? 'Thử lại' : 'Cập nhật ngay'),
          ),
      ],
    );
  }
}
