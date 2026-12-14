import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../domain/contracts.dart';
import '../domain/enhancements.dart';
import '../domain/models.dart';
import 'widgets.dart';
import 'contacts_screens.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({
    super.key,
    required this.api,
    required this.onRegister,
    this.onOtpLogin,
    this.onForgotPassword,
    this.emailServiceAvailable = true,
  });
  final AuthContactsApi api;
  final VoidCallback onRegister;
  final VoidCallback? onOtpLogin;
  final VoidCallback? onForgotPassword;
  final bool emailServiceAvailable;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (!emailServiceAvailable)
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: const Text(
                'Dịch vụ email chưa cấu hình. Chỉ đăng nhập mật khẩu tài khoản đã có; đăng ký, mã email và khôi phục mật khẩu tạm thời chưa khả dụng.',
              ),
            ),
          ),
        ),
      Expanded(
        child: _AuthForm(
          api: api,
          register: false,
          onAlternate: emailServiceAvailable
              ? onRegister
              : () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Dịch vụ email chưa được cấu hình.'),
                  ),
                ),
          onOtpLogin: emailServiceAvailable ? onOtpLogin : null,
          onForgotPassword: emailServiceAvailable ? onForgotPassword : null,
        ),
      ),
    ],
  );
}

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key, required this.api, required this.onLogin});
  final AuthContactsApi api;
  final VoidCallback onLogin;
  @override
  Widget build(BuildContext context) =>
      _AuthForm(api: api, register: true, onAlternate: onLogin);
}

class _AuthForm extends StatefulWidget {
  const _AuthForm({
    required this.api,
    required this.register,
    required this.onAlternate,
    this.onOtpLogin,
    this.onForgotPassword,
  });
  final AuthContactsApi api;
  final bool register;
  final VoidCallback onAlternate;
  final VoidCallback? onOtpLogin;
  final VoidCallback? onForgotPassword;
  @override
  State<_AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<_AuthForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  EmailOtpChallenge? _registrationChallenge;
  Timer? _codeTimer;
  bool _requestingCode = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  @override
  void dispose() {
    _codeTimer?.cancel();
    _code.dispose();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  VerifiedRegistrationApi get _registration {
    final api = widget.api;
    if (api is VerifiedRegistrationApi) return api as VerifiedRegistrationApi;
    throw const AuthContactsException(
      'registration-unavailable',
      'Chức năng xác nhận đăng ký chưa sẵn sàng.',
    );
  }

  int _resendSeconds(EmailOtpChallenge challenge) =>
      (challenge.resendAt.difference(DateTime.now()).inMilliseconds / 1000)
          .ceil()
          .clamp(0, 60);

  Future<void> _requestRegistrationCode() async {
    if (_busy) return;
    final previous = _registrationChallenge;
    if (previous == null && !_form.currentState!.validate()) return;
    if (previous != null && _resendSeconds(previous) > 0) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _requestingCode = true;
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await _registration.requestRegistrationCode(
        _email.text,
      );
      if (!mounted) return;
      _code.clear();
      _codeTimer?.cancel();
      setState(() => _registrationChallenge = challenge);
      _codeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!DateTime.now().isBefore(challenge.resendAt)) timer.cancel();
        setState(() {});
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

  void _emailChanged(String value) {
    if (_registrationChallenge != null &&
        _registrationChallenge!.email != value.trim().toLowerCase()) {
      _codeTimer?.cancel();
      _code.clear();
      setState(() {
        _registrationChallenge = null;
        _error = null;
      });
    } else if (_error != null) {
      setState(() => _error = null);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final challenge = _registrationChallenge;
    if (widget.register && challenge == null) {
      await _requestRegistrationCode();
      return;
    }
    if (!_form.currentState!.validate()) return;
    if (challenge != null && !DateTime.now().isBefore(challenge.expiresAt)) {
      setState(() => _error = 'Mã đã hết hạn. Hãy gửi lại mã xác nhận.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.register) {
        await _registration.completeRegistration(
          challenge!,
          _code.text,
          _name.text,
          _password.text,
        );
      } else {
        await widget.api.signIn(_email.text, _password.text);
      }
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final challenge = _registrationChallenge;
    final sendingFirstCode = widget.register && challenge == null;
    final resendSeconds = challenge == null ? 0 : _resendSeconds(challenge);
    final compactHero = MediaQuery.sizeOf(context).height < 520;
    final underline = UnderlineInputBorder(
      borderSide: BorderSide(color: colors.outline),
    );
    return Scaffold(
      body: AuthPageFrame(
        header: _CurvedAuthHero(compact: compactHero),
        footer: Center(
          child: TextButton(
            onPressed: _busy ? null : widget.onAlternate,
            style: TextButton.styleFrom(
              foregroundColor: colors.primary,
              textStyle: const TextStyle(
                fontFamily: 'Barlow',
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(
              widget.register
                  ? 'Đã có tài khoản? Đăng nhập'
                  : 'Chưa có tài khoản? Đăng ký',
            ),
          ),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(
            inputDecorationTheme: InputDecorationTheme(
              filled: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              labelStyle: TextStyle(color: colors.onSurfaceVariant),
              border: underline,
              enabledBorder: underline,
              focusedBorder: underline.copyWith(
                borderSide: BorderSide(color: colors.primary, width: 1.8),
              ),
              errorBorder: underline.copyWith(
                borderSide: BorderSide(color: colors.error),
              ),
              focusedErrorBorder: underline.copyWith(
                borderSide: BorderSide(color: colors.error, width: 1.8),
              ),
            ),
          ),
          child: AutofillGroup(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 6),
                  Semantics(
                    header: true,
                    child: Text(
                      widget.register ? 'Bắt đầu kết nối' : 'Chào mừng trở lại',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.18,
                            letterSpacing: -0.45,
                            color: colors.onSurface,
                          ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.register
                        ? 'Tạo tài khoản để tìm bạn học và cùng nhau học tập.'
                        : 'Đăng nhập để tiếp tục kết nối với bạn học.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (widget.register) ...[
                    TextFormField(
                      controller: _name,
                      enabled: !_busy,
                      validator: ProfileValidation.name,
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Họ và tên',
                        prefixIcon: Icon(PhosphorIconsRegular.user),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _email,
                    onChanged: _emailChanged,
                    enabled: !_busy,
                    validator: ProfileValidation.email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      hintText: 'ban@truong.edu.vn',
                      prefixIcon: Icon(PhosphorIconsRegular.at),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _password,
                    enabled: !_busy,
                    obscureText: _obscure,
                    validator: ProfileValidation.password,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    autocorrect: false,
                    autofillHints: [
                      widget.register
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    textInputAction: widget.register
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onFieldSubmitted: (_) {
                      if (!widget.register) _submit();
                    },
                    decoration: InputDecoration(
                      labelText: 'Mật khẩu',
                      helperText: widget.register
                          ? ProfileValidation.passwordHint
                          : null,
                      helperMaxLines: 3,
                      errorMaxLines: 3,
                      prefixIcon: const Icon(PhosphorIconsRegular.lockSimple),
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
                  if (widget.register) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _confirm,
                      enabled: !_busy,
                      obscureText: _obscure,
                      autocorrect: false,
                      textInputAction: TextInputAction.done,
                      validator: (value) =>
                          value != _password.text || (value?.isEmpty ?? true)
                          ? 'Mật khẩu xác nhận chưa khớp.'
                          : null,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Xác nhận mật khẩu',
                        prefixIcon: Icon(PhosphorIconsRegular.lockSimple),
                      ),
                    ),
                  ],
                  if (challenge != null) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _code,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      autofillHints: const [AutofillHints.oneTimeCode],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      validator: (value) => value?.length == 6
                          ? null
                          : 'Vui lòng nhập đủ 6 chữ số.',
                      decoration: const InputDecoration(
                        labelText: 'Mã xác nhận đăng ký',
                        helperText: 'Kiểm tra hộp thư của email vừa nhập.',
                        helperMaxLines: 2,
                        prefixIcon: Icon(PhosphorIconsRegular.hash),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _busy || resendSeconds > 0
                            ? null
                            : _requestRegistrationCode,
                        child: Text(
                          resendSeconds > 0
                              ? 'Gửi lại sau ${resendSeconds}s'
                              : 'Gửi lại mã',
                        ),
                      ),
                    ),
                  ],
                  if (!widget.register && widget.onForgotPassword != null) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                        ),
                        onPressed: _busy ? null : widget.onForgotPassword,
                        child: const Text('Quên mật khẩu?'),
                      ),
                    ),
                  ],
                  if (_error != null)
                    Semantics(
                      container: true,
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: colors.errorContainer.withValues(alpha: .45),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                PhosphorIconsRegular.warningCircle,
                                size: 18,
                                color: colors.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: TextStyle(color: colors.error),
                                  semanticsLabel: 'Lỗi: $_error',
                                ),
                              ),
                            ],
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
                    pill: true,
                    label: sendingFirstCode
                        ? 'Gửi mã xác nhận'
                        : widget.register
                        ? 'Tạo tài khoản'
                        : 'Đăng nhập',
                    onPressed: _submit,
                    icon: sendingFirstCode
                        ? PhosphorIconsRegular.envelopeSimple
                        : PhosphorIconsRegular.arrowRight,
                  ),
                  if (!widget.register && widget.onOtpLogin != null) ...[
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(child: Divider(color: colors.outlineVariant)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Text(
                            'hoặc',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ),
                        Expanded(child: Divider(color: colors.outlineVariant)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _busy ? null : widget.onOtpLogin,
                      icon: const Icon(PhosphorIconsRegular.envelopeSimple),
                      label: const Text('Đăng nhập bằng mã email'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Embed in TV3 router. Child home is supplied by TV3, never created by TV1.
class AuthContactsGate extends StatefulWidget {
  const AuthContactsGate({
    super.key,
    required this.api,
    required this.signedInBuilder,
    required this.signedOutBuilder,
  });
  final AuthContactsApi api;
  final Widget Function(BuildContext, AuthIdentity) signedInBuilder;
  final WidgetBuilder signedOutBuilder;
  @override
  State<AuthContactsGate> createState() => _AuthContactsGateState();
}

class _AuthContactsGateState extends State<AuthContactsGate> {
  late Stream<AuthIdentity?> _auth;
  @override
  void initState() {
    super.initState();
    _auth = widget.api.watchAuthState();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthIdentity?>(
    stream: _auth,
    initialData: widget.api.currentUser,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(body: Center(child: Text(errorText(snapshot.error))));
      }
      if (snapshot.connectionState == ConnectionState.waiting &&
          !snapshot.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final user = snapshot.data;
      if (user == null) return widget.signedOutBuilder(context);
      return _ProfileReady(
        key: ValueKey(user.uid),
        api: widget.api,
        childBuilder: (context) => widget.signedInBuilder(context, user),
      );
    },
  );
}

class _ProfileReady extends StatefulWidget {
  const _ProfileReady({
    super.key,
    required this.api,
    required this.childBuilder,
  });
  final AuthContactsApi api;
  final WidgetBuilder childBuilder;
  @override
  State<_ProfileReady> createState() => _ProfileReadyState();
}

class _ProfileReadyState extends State<_ProfileReady> {
  late Future<StudentProfile?> _ready;
  bool _showCache = false;
  bool _enterOffline = false;
  @override
  void initState() {
    super.initState();
    _ready = _prepare();
  }

  Future<StudentProfile?> _prepare() async {
    try {
      return await widget.api.ensureOwnProfile().timeout(
        const Duration(seconds: 4),
      );
    } on TimeoutException {
      if (widget.api.currentUser != null) return null;
      rethrow;
    } on AuthContactsException catch (error) {
      if (widget.api.currentUser != null &&
          const {'offline', 'network', 'unavailable'}.contains(error.code)) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_enterOffline) return widget.childBuilder(context);
    return FutureBuilder<StudentProfile?>(
      future: _ready,
      builder: (context, snapshot) {
        if (_showCache) {
          return Column(
            children: [
              SafeArea(
                bottom: false,
                child: Material(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Expanded(child: Text('Hồ sơ chưa đồng bộ')),
                        TextButton(
                          onPressed: () => setState(() {
                            _showCache = false;
                            _ready = _prepare();
                          }),
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ContactsScreen(
                  api: widget.api,
                  onOpenProfile: (_) => showModuleMessage(
                    context,
                    'Kết nối và đồng bộ hồ sơ để xem thêm thông tin.',
                  ),
                  onSearch: () => showModuleMessage(
                    context,
                    'Cần kết nối để tìm người dùng.',
                  ),
                ),
              ),
            ],
          );
        }
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError) {
          return widget.childBuilder(context);
        }
        if (!snapshot.hasError) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        // Keep the valid Firebase session offline; cached contacts stay accessible.
        return Scaffold(
          body: ModuleBody(
            child: ListView(
              children: [
                const SectionLabel(
                  'Hoàn tất hồ sơ',
                  'Tài khoản đã đăng nhập. Hồ sơ chưa thể đồng bộ.',
                ),
                StateMessage(
                  icon: PhosphorIconsRegular.cloudSlash,
                  title: 'Cần kết nối để đồng bộ',
                  message: errorText(snapshot.error),
                  action: FilledButton(
                    onPressed: () => setState(() => _ready = _prepare()),
                    child: const Text('Thử lại'),
                  ),
                ),
                OutlinedButton(
                  onPressed: () => setState(() => _enterOffline = true),
                  child: const Text('Vào ứng dụng (ngoại tuyến)'),
                ),
                OutlinedButton(
                  onPressed: () => setState(() => _showCache = true),
                  child: const Text('Xem danh bạ đã lưu'),
                ),
                TextButton(
                  onPressed: () async {
                    try {
                      await widget.api.signOut();
                    } catch (error) {
                      if (context.mounted) {
                        showModuleMessage(context, errorText(error));
                      }
                    }
                  },
                  child: const Text('Đăng xuất'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AuthHeroCurveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()..lineTo(0, size.height);
    path.quadraticBezierTo(
      size.width * 0.08,
      size.height * 0.72,
      size.width * 0.36,
      size.height * 0.74,
    );
    path.quadraticBezierTo(
      size.width * 0.88,
      size.height * 0.78,
      size.width,
      size.height * 0.56,
    );
    path
      ..lineTo(size.width, 0)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _CurvedAuthHero extends StatelessWidget {
  const _CurvedAuthHero({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final heroBg = isDark ? const Color(0xFF143A31) : colors.primary;
    final height = compact ? 150.0 : 210.0;

    return ClipPath(
      clipper: _AuthHeroCurveClipper(),
      child: Container(
        height: height,
        color: heroBg,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'lib/features/auth_contacts/assets/auth_hero.png',
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const [0.0, 0.38, 0.72],
                  colors: [
                    heroBg.withValues(alpha: 0.92),
                    heroBg.withValues(alpha: 0.35),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, compact ? 10 : 16, 24, 0),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                    child: const Text(
                      'CLASSMATE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.6,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
