import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart' show ShareParams, SharePlus;

import '../domain/contracts.dart';
import '../domain/enhancements.dart';
import '../domain/models.dart';
import 'widgets.dart';

/// Renders the shareable code with a white margin for camera and photo scanning.
Future<Uint8List> renderProfileQrPng(String link) async {
  const codeSize = 400.0;
  const margin = 32.0;
  const imageSize = 464;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(Colors.white, BlendMode.src)
    ..translate(margin, margin);
  QrPainter(
    data: link,
    version: QrVersions.auto,
    errorCorrectionLevel: QrErrorCorrectLevel.M,
  ).paint(canvas, const Size.square(codeSize));
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(imageSize, imageSize);
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw StateError('Không thể tạo ảnh QR.');
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

class ProfileQrScreen extends StatefulWidget {
  const ProfileQrScreen({super.key, required this.profile, this.api});
  final StudentProfile profile;
  final AuthContactsApi? api;
  @override
  State<ProfileQrScreen> createState() => _ProfileQrScreenState();
}

class _ProfileQrScreenState extends State<ProfileQrScreen> {
  bool _sharing = false;

  Future<void> _share(String link) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final png = await renderProfileQrPng(link);
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(png, mimeType: 'image/png')],
          fileNameOverrides: ['classmate-qr.png'],
          title: 'QR hồ sơ Classmate',
        ),
      );
    } catch (_) {
      if (mounted) {
        showModuleMessage(
          context,
          'Không thể chia sẻ ảnh QR. Bạn có thể sao chép liên kết hồ sơ.',
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final profile = widget.profile;
    final link = ProfileQrCodec.encode(profile.uid);
    return Scaffold(
      appBar: AppBar(title: const Text('QR hồ sơ bạn học')),
      body: ModuleBody(
        maxWidth: 480,
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          children: [
            const SectionLabel(
              'Kết nối bằng một lần quét',
              'Bạn học mở Trang chủ, nhấn nút Quét QR ở góc trên bên phải để xem hồ sơ của bạn.',
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                children: [
                  StudentAvatar(
                    avatarId: profile.avatarId,
                    radius: 32,
                    api: widget.api,
                    uid: profile.uid,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    profile.displayName,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${profile.handle}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (profile.className.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      profile.className,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Semantics(
                      label: 'Mã QR hồ sơ ${profile.displayName}',
                      child: QrImageView(
                        data: link,
                        size: 208,
                        errorCorrectionLevel: QrErrorCorrectLevel.M,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SelectableText(
                      link,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            BusyButton(
              busy: _sharing,
              onPressed: () => _share(link),
              icon: PhosphorIconsRegular.shareNetwork,
              label: 'Chia sẻ ảnh QR',
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: link));
                if (context.mounted) {
                  showModuleMessage(context, 'Đã sao chép mã hồ sơ.');
                }
              },
              icon: const Icon(PhosphorIconsRegular.copy, size: 18),
              label: const Text('Sao chép mã hồ sơ'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the profile scanner and reports only a successfully scanned UID.
class ProfileQrScanButton extends StatelessWidget {
  const ProfileQrScanButton({super.key, required this.onFound});

  final ValueChanged<String> onFound;

  Future<void> _scan(BuildContext context) async {
    final uid = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (scanContext) => ScanProfileScreen(
          onFound: (uid) => Navigator.of(scanContext).pop(uid),
        ),
      ),
    );
    if (context.mounted && uid != null) onFound(uid);
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Quét QR bạn học',
    onPressed: () => _scan(context),
    icon: const Icon(PhosphorIconsRegular.scan, size: 22),
  );
}

class ScanProfileScreen extends StatefulWidget {
  const ScanProfileScreen({
    super.key,
    required this.onFound,
    this.scannerBuilder,
    this.readImage,
  });
  final ValueChanged<String> onFound;

  /// Injection for widget tests; real builds use the native camera below.
  final Widget Function(ValueChanged<String>)? scannerBuilder;

  /// Injection for widget tests; real builds pick and analyze a native image.
  final Future<Iterable<String>?> Function()? readImage;
  @override
  State<ScanProfileScreen> createState() => _ScanProfileScreenState();
}

class _ScanProfileScreenState extends State<ScanProfileScreen> {
  final _input = TextEditingController();
  bool _accepted = false;
  bool _readingImage = false;
  String? _error;
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _read(String text) => _readCodes([text]);

  void _readPasted(String text) {
    if (_accepted) return;
    final uri = Uri.tryParse(text.trim());
    final uid = uri == null ? null : ProfileShareLink.decode(uri);
    if (uid == null) {
      _read(text);
      return;
    }
    _accepted = true;
    widget.onFound(uid);
  }

  void _readCodes(Iterable<String> values, {String? emptyMessage}) {
    if (_accepted) return;
    String? message = emptyMessage;
    for (final text in values) {
      final String uid;
      try {
        uid = ProfileQrCodec.decode(text);
      } catch (error) {
        message = errorText(error);
        continue;
      }
      _accepted = true;
      widget.onFound(uid);
      return;
    }
    if (message != null && message != _error) {
      setState(() => _error = message);
    }
  }

  Future<Iterable<String>?> _scanGallery() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
      requestFullMetadata: false,
    );
    if (image == null || !mounted) return null;
    final reader = MobileScannerController(autoStart: false);
    try {
      final capture = await reader.analyzeImage(
        image.path,
        formats: const [BarcodeFormat.qrCode],
      );
      return capture?.barcodes.map((code) => code.rawValue).nonNulls ?? [];
    } finally {
      await reader.dispose();
    }
  }

  Future<void> _readGallery() async {
    if (_accepted || _readingImage) return;
    setState(() {
      _readingImage = true;
      _error = null;
    });
    try {
      final values = await (widget.readImage ?? _scanGallery)();
      if (mounted && values != null) {
        _readCodes(values, emptyMessage: 'Không tìm thấy mã QR trong ảnh.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Không đọc được ảnh. Hãy thử một ảnh QR rõ hơn.',
        );
      }
    } finally {
      if (mounted) setState(() => _readingImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Quét QR bạn học')),
      body: ModuleBody(
        maxWidth: 560,
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Đưa mã QR hồ sơ vào khung.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 270),
                child: SizedBox(
                  height: 270,
                  child:
                      widget.scannerBuilder?.call(_read) ??
                      Semantics(
                        label: 'Khung camera quét mã QR',
                        container: true,
                        child: MobileScanner(
                          onDetect: (capture) {
                            if (_readingImage) return;
                            _readCodes(
                              capture.barcodes
                                  .where(
                                    (code) =>
                                        code.format == BarcodeFormat.qrCode,
                                  )
                                  .map((code) => code.rawValue)
                                  .nonNulls,
                            );
                          },
                          errorBuilder: (context, error) => const Center(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.all(20),
                              child: Text(
                                'Chưa thể dùng camera. Bạn có thể chọn ảnh QR hoặc dán liên kết hồ sơ bên dưới.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _readingImage ? null : _readGallery,
              icon: const Icon(PhosphorIconsRegular.images, size: 18),
              label: Text(_readingImage ? 'Đang đọc ảnh…' : 'Chọn ảnh QR'),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _input,
              decoration: const InputDecoration(
                labelText: 'Dán mã hoặc liên kết hồ sơ',
                prefixIcon: Icon(PhosphorIconsRegular.link, size: 19),
              ),
            ),
            if (_error != null)
              Semantics(
                container: true,
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: TextStyle(color: colors.error)),
                ),
              ),
            const SizedBox(height: 16),
            BusyButton(
              busy: _readingImage,
              label: 'Mở hồ sơ',
              onPressed: () => _readPasted(_input.text),
              icon: PhosphorIconsRegular.magnifyingGlass,
            ),
          ],
        ),
      ),
    );
  }
}
