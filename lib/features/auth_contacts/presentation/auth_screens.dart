import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  });
  final AuthContactsApi api;
  final VoidCallback onRegister;
  final VoidCallback? onOtpLogin;
  final VoidCallback? onForgotPassword;
  @override
  Widget build(BuildContext context) => _AuthForm(
    api: api,
    register: false,
    onAlternate: onRegister,
    onOtpLogin: onOtpLogin,
    onForgotPassword: onForgotPassword,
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
      if (mounted) setState(() => _busy = false);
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
    return Scaffold(
      body: AuthPageFrame(
        child: ModuleFormStyle(
          child: AutofillGroup(
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'lib/features/auth_contacts/assets/classroom_logo.png',
                          width: 68,
                          height: 68,
                          cacheWidth: 216,
                          fit: BoxFit.cover,
                          semanticLabel: 'Logo Classroom',
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'CLASSMATE',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: colors.primary,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5,
                              ),
                        ),
                      ),
                    ],
                  ),
                  SectionLabel(
                    widget.register ? 'Bắt đầu kết nối' : 'Chào mừng trở lại',
                    widget.register
                        ? 'Tạo tài khoản để tìm bạn học và cùng nhau học tập.'
                        : 'Đăng nhập để tiếp tục kết nối với bạn học.',
                  ),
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
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 18),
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
                      prefixIcon: Icon(Icons.alternate_email),
                    ),
                  ),
                  const SizedBox(height: 18),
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
                      helperText: ProfileValidation.passwordHint,
                      helperMaxLines: 3,
                      errorMaxLines: 3,
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (widget.register) ...[
                    const SizedBox(height: 18),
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
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                  ],
                  if (challenge != null) ...[
                    const SizedBox(height: 18),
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
                        prefixIcon: Icon(Icons.pin_outlined),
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
                  if (!widget.register && widget.onForgotPassword != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _busy ? null : widget.onForgotPassword,
                        child: const Text('Quên mật khẩu?'),
                      ),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Text(
                        _error!,
                        style: TextStyle(color: colors.error),
                        semanticsLabel: 'Lỗi: $_error',
                      ),
                    ),
                  const SizedBox(height: 26),
                  BusyButton(
                    busy: _busy,
                    label: sendingFirstCode
                        ? 'Gửi mã xác nhận'
                        : widget.register
                        ? 'Tạo tài khoản'
                        : 'Đăng nhập',
                    onPressed: _submit,
                    icon: sendingFirstCode
                        ? Icons.mail_outline
                        : Icons.arrow_forward_rounded,
                  ),
                  if (!widget.register && widget.onOtpLogin != null) ...[
                    const SizedBox(height: 22),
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
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : widget.onOtpLogin,
                      icon: const Icon(Icons.password_rounded),
                      label: const Text('Đăng nhập bằng mã email'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: _busy ? null : widget.onAlternate,
                    child: Text(
                      widget.register
                          ? 'Đã có tài khoản? Đăng nhập'
                          : 'Chưa có tài khoản? Đăng ký',
                    ),
                  ),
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
  late Future<StudentProfile> _ready;
  bool _showCache = false;
  @override
  void initState() {
    super.initState();
    _ready = _prepare();
  }

  Future<StudentProfile> _prepare() =>
      widget.api.ensureOwnProfile().timeout(const Duration(seconds: 12));
  @override
  Widget build(BuildContext context) => FutureBuilder<StudentProfile>(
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
                  'Cần kết nối để tìm sinh viên mới.',
                ),
              ),
            ),
          ],
        );
      }
      if (snapshot.hasData) return widget.childBuilder(context);
      if (!snapshot.hasError) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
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
                icon: Icons.sync_problem_outlined,
                title: 'Cần kết nối để đồng bộ',
                message: errorText(snapshot.error),
                action: FilledButton(
                  onPressed: () => setState(() => _ready = _prepare()),
                  child: const Text('Thử lại'),
                ),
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
