import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:flutter/services.dart';

import '../domain/contracts.dart';
import '../domain/enhancements.dart';
import '../domain/models.dart';
import 'widgets.dart';

AuthContactsEnhancements accountFeatures(AuthContactsApi api) {
  if (api is AuthContactsEnhancements) return api as AuthContactsEnhancements;
  throw const AuthContactsException(
    'unavailable',
    'Chức năng nâng cấp chưa được tích hợp.',
  );
}

class EmailOtpScreen extends StatefulWidget {
  const EmailOtpScreen({super.key, required this.api});
  final AuthContactsApi api;
  @override
  State<EmailOtpScreen> createState() => _EmailOtpScreenState();
}

class _EmailOtpScreenState extends State<EmailOtpScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  EmailOtpChallenge? _challenge;
  Timer? _timer;
  bool _requestingCode = false;
  bool _busy = false;
  String? _error;
  int _seconds(DateTime at) =>
      (at.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(
        0,
        3600,
      );
  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _request() async {
    if (_busy) return;
    final error = ProfileValidation.email(_email.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _requestingCode = true;
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await accountFeatures(widget.api)
          .requestEmailOtp(_email.text);
      if (!mounted) return;
      _code.clear();
      setState(() => _challenge = challenge);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    } finally {
      if (mounted) {
        setState(() {
          _requestingCode = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _verify() async {
    if (_busy || _challenge == null) return;
    if (!RegExp(r'^\d{6}$').hasMatch(_code.text)) {
      setState(() => _error = 'Vui lòng nhập đủ 6 chữ số.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      await accountFeatures(widget.api)
          .signInWithEmailOtp(_challenge!, _code.text);
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final challenge = _challenge;
    final remaining = challenge == null ? 0 : _seconds(challenge.resendAt);
    final expires = challenge == null ? 0 : _seconds(challenge.expiresAt);
    return Scaffold(
      appBar: AppBar(title: const Text('Đăng nhập bằng mã email')),
      body: ModuleBody(
        maxWidth: 480,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            SectionLabel(
              challenge == null
                  ? 'Một mã, một lần đăng nhập'
                  : 'Kiểm tra hộp thư của bạn',
              challenge == null
                  ? 'Dùng email đã đăng ký để nhận mã đăng nhập gồm 6 chữ số.'
                  : 'Nếu email đã đăng ký, mã đã được gửi. Hãy kiểm tra cả thư rác.',
            ),
            TextField(
              controller: _email,
              enabled: !_busy && challenge == null,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email đăng nhập',
                prefixIcon: Icon(PhosphorIconsRegular.at),
              ),
            ),
            if (challenge != null) ...[
              const SizedBox(height: 24),
              TextField(
                controller: _code,
                enabled: !_busy && expires > 0,
                maxLength: 6,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onSubmitted: (_) => _verify(),
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(letterSpacing: 8),
                decoration: const InputDecoration(
                  labelText: 'Mã xác nhận 6 số',
                  hintText: '000000',
                  prefixIcon: Icon(PhosphorIconsRegular.hash),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                expires > 0
                    ? 'Mã còn hiệu lực ${expires ~/ 60}:${(expires % 60).toString().padLeft(2, '0')}'
                    : 'Mã đã hết hạn. Hãy gửi lại mã mới.',
              ),
            ],
            if (_error != null)
              Semantics(
                container: true,
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            BusyButton(
              busyLabel: _requestingCode
                  ? 'Đang gửi mã, có thể mất một phút…'
                  : 'Đang xử lý…',
              busy: _busy,
              label: challenge == null
                  ? 'Gửi mã đăng nhập'
                  : 'Xác nhận và đăng nhập',
              icon: challenge == null
                  ? PhosphorIconsRegular.envelopeSimple
                  : PhosphorIconsRegular.signIn,
              onPressed: challenge == null
                  ? _request
                  : expires > 0
                  ? _verify
                  : null,
            ),
            if (challenge != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: _busy || remaining > 0 ? null : _request,
                child: Text(
                  remaining > 0 ? 'Gửi lại mã sau ${remaining}s' : 'Gửi lại mã',
                ),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        _timer?.cancel();
                        setState(() {
                          _challenge = null;
                          _error = null;
                        });
                      },
                child: const Text('Dùng email khác'),
              ),
            ],
            const SizedBox(height: 20),
            const Text(
              'Không chia sẻ mã đăng nhập cho người khác. Đăng nhập bằng mã giữ nguyên tài khoản và danh bạ của bạn.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.api});
  final AuthContactsApi api;
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  String? _error;
  Timer? _timer;
  int _cooldown = 0;
  @override
  void dispose() {
    _email.dispose();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || _cooldown > 0) return;
    final error = ProfileValidation.email(_email.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await accountFeatures(widget.api).requestPasswordReset(_email.text);
      if (!mounted) return;
      setState(() {
        _sent = true;
        _cooldown = 60;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _cooldown <= 1) {
          timer.cancel();
          if (mounted) setState(() => _cooldown = 0);
        } else {
          setState(() => _cooldown--);
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Quên mật khẩu')),
    body: ModuleBody(
      maxWidth: 480,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SectionLabel(
            'Lấy lại quyền truy cập',
            'Nhập email đã đăng ký. Bạn sẽ nhận liên kết để tạo mật khẩu mới.',
          ),
          TextField(
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Email đã đăng ký',
              prefixIcon: Icon(PhosphorIconsRegular.at),
            ),
          ),
          if (_sent)
            const StateMessage(
              icon: PhosphorIconsRegular.envelopeOpen,
              title: 'Kiểm tra email của bạn',
              message: 'Nếu email đã đăng ký, liên kết đặt lại mật khẩu sẽ được gửi. Mở liên kết, nhập mật khẩu mới và xác nhận. Hãy kiểm tra cả thư rác.',
            ),
          if (_error != null)
            Semantics(
              container: true,
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          const SizedBox(height: 24),
          BusyButton(
            busy: _busy,
            label: _cooldown > 0
                ? 'Gửi lại sau ${_cooldown}s'
                : _sent
                ? 'Gửi lại liên kết'
                : 'Gửi liên kết đặt lại mật khẩu',
            onPressed: _cooldown > 0 ? null : _send,
            icon: PhosphorIconsRegular.link,
          ),
          const SizedBox(height: 16),
          const Text(
            'Liên kết chỉ sử dụng một lần. Mật khẩu hiện tại của bạn chỉ thay đổi khi hoàn tất bước đặt lại.',
          ),
        ],
      ),
    ),
  );
}

class AccountSecurityScreen extends StatefulWidget {
  const AccountSecurityScreen({super.key, required this.api});
  final AuthContactsApi api;
  @override
  State<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends State<AccountSecurityScreen> {
  bool _busy = false;
  late bool _verified = widget.api.currentUser?.emailVerified ?? false;
  int _cooldown = 0;
  Timer? _timer;
  String? _message;
  bool _error = false;
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _act(bool send) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _error = false;
    });
    try {
      if (send) {
        await accountFeatures(widget.api).requestEmailVerification();
        if (!mounted) return;
        _cooldown = 60;
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (!mounted || _cooldown <= 1) {
            timer.cancel();
            if (mounted) setState(() => _cooldown = 0);
          } else {
            setState(() => _cooldown--);
          }
        });
        setState(
          () => _message =
              'Đã gửi liên kết xác minh. Vui lòng kiểm tra hộp thư và thư rác.',
        );
      } else {
        final user = await accountFeatures(widget.api).refreshAccount();
        if (mounted) {
          setState(() {
            _verified = user.emailVerified;
            _message = _verified ? 'Email đã được xác minh.' : 'Email chưa được xác minh. Hãy mở liên kết trong thư rồi thử lại.';
          });
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = true;
          _message = errorText(error);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Scaffold(
      appBar: AppBar(title: const Text('An toàn tài khoản')),
      body: ModuleBody(
        maxWidth: 560,
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          children: [
            const SectionLabel(
              'Bảo vệ kết nối của bạn',
              'Quản lý mật khẩu và xác nhận địa chỉ email.',
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _verified
                          ? colors.primaryContainer
                          : colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _verified
                          ? PhosphorIconsRegular.sealCheck
                          : PhosphorIconsRegular.envelope,
                      size: 20,
                      color: _verified
                          ? colors.primary
                          : colors.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _verified
                              ? 'Email đã xác minh'
                              : 'Email chưa xác minh',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.api.currentUser?.email ?? '',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!_verified) ...[
              const SizedBox(height: 16),
              BusyButton(
                busy: _busy,
                label: _cooldown > 0
                    ? 'Gửi lại sau ${_cooldown}s'
                    : 'Gửi liên kết xác minh email',
                onPressed: _cooldown > 0 ? null : () => _act(true),
                icon: PhosphorIconsRegular.envelopeSimple,
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _busy ? null : () => _act(false),
                child: const Text('Tôi đã xác minh · Kiểm tra lại'),
              ),
            ],
            if (_message != null)
              Semantics(
                container: true,
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    _message!,
                    style: TextStyle(
                      color: _error ? colors.error : colors.primary,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            Text('Mật khẩu', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Dùng mật khẩu riêng cho tài khoản Classmate và thay đổi khi cần.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChangePasswordScreen(api: widget.api),
                      ),
                    ),
              icon: const Icon(
                PhosphorIconsRegular.arrowCounterClockwise,
                size: 18,
              ),
              label: const Text('Đổi mật khẩu'),
            ),
          ],
        ),
      ),
    );
  }
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.api});
  final AuthContactsApi api;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _done = false;
  bool _obscure = true;
  String? _error;
  @override
  void dispose() {
    _old.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      await accountFeatures(widget.api)
          .changePassword(_old.text, _password.text);
      if (mounted) {
        setState(() {
          _done = true;
          _old.clear();
          _password.clear();
          _confirm.clear();
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Đổi mật khẩu')),
    body: ModuleBody(
      maxWidth: 480,
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            const SectionLabel(
              'Làm mới mật khẩu',
              'Xác nhận mật khẩu hiện tại trước khi đặt mật khẩu mới.',
            ),
            if (_done)
              const StateMessage(
                icon: PhosphorIconsRegular.checkCircle,
                title: 'Đã đổi mật khẩu',
                message:
                    'Hãy sử dụng mật khẩu mới cho các lần đăng nhập tiếp theo.',
              )
            else ...[
              TextFormField(
                controller: _old,
                enabled: !_busy,
                obscureText: _obscure,
                autocorrect: false,
                validator: (value) =>
                    (value?.isEmpty ?? true) ? 'Nhập mật khẩu hiện tại.' : null,
                decoration: const InputDecoration(
                  labelText: 'Mật khẩu hiện tại',
                  prefixIcon: Icon(PhosphorIconsRegular.lockSimple),
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: _obscure,
                autocorrect: false,
                validator: ProfileValidation.password,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                decoration: InputDecoration(
                  labelText: 'Mật khẩu mới',
                  helperText: ProfileValidation.passwordHint,
                  helperMaxLines: 3,
                  errorMaxLines: 3,
                  prefixIcon: const Icon(
                    PhosphorIconsRegular.arrowCounterClockwise,
                  ),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? PhosphorIconsRegular.eye
                          : PhosphorIconsRegular.eyeSlash,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _confirm,
                enabled: !_busy,
                obscureText: _obscure,
                autocorrect: false,
                validator: (value) => value != _password.text
                    ? 'Mật khẩu xác nhận chưa khớp.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Xác nhận mật khẩu mới',
                  prefixIcon: Icon(PhosphorIconsRegular.lockSimple),
                ),
              ),
              if (_error != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 26),
              BusyButton(
                busy: _busy,
                label: 'Lưu mật khẩu mới',
                onPressed: _save,
                icon: PhosphorIconsRegular.check,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
