import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import '../../../core/nav/nav.dart';
import '../../../core/services/supa.dart';
import '../../../core/ui/components.dart';
import '../../../core/ui/fintech.dart';
import '../auth_store.dart';

final _emailRegex = RegExp(r'^[\w.-]+@([\w-]+\.)+[\w-]{2,4}$');

/// Login/register frame as designed: a light page with the round logo, a bold title and the form below.
class AuthLayout extends StatelessWidget {
  final String title;
  final String accent;
  final String subtitle;
  final VoidCallback? onBack;
  final List<Widget> children;
  const AuthLayout({
    super.key,
    required this.title,
    required this.accent,
    required this.subtitle,
    this.onBack,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (onBack != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: true,
                  label: 'Kembali',
                  child: GestureDetector(
                    onTap: onBack,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        shape: BoxShape.circle,
                        boxShadow: softShadow(),
                      ),
                      child: Icon(
                        Icons.arrow_back_rounded,
                        size: 20,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(height: onBack != null ? 16 : 24),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
                child: const Text(
                  'D',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '$title $accent',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 28),
            ...children,
          ],
        ),
      ),
    ),
  );
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    // Wait for the stored session to be restored (bounded).
    for (
      var i = 0;
      i < 30 && AuthStore.current.status == AuthStatus.initial;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    AppNav.go(
      AuthStore.current.isAuthenticated ? Routes.dashboard : Routes.welcome,
    );
  }

  @override
  Widget build(BuildContext context) => DarkHeaderRegistration(
    child: Scaffold(
      body: HeroBackground(
        child: SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const LogoCircle(size: 110, iconSize: 48),
              const SizedBox(height: 24),
              const Appear(
                delayMs: 300,
                durationMs: 600,
                slideY: 0.3,
                child: Text(
                  'kavushion',
                  style: TextStyle(
                    color: HeaderColors.text,
                    fontSize: 38,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 3,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Appear(
                delayMs: 500,
                durationMs: 600,
                child: Text(
                  'Pahami uangmu',
                  style: TextStyle(
                    color: HeaderColors.accent,
                    fontSize: 14,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 60),
              Appear(
                delayMs: 700,
                child: SizedBox(
                  width: 120,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      color: HeaderColors.accent,
                      backgroundColor: Colors.white.al(0.15),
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

class _PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? error;
  final VoidCallback? onDone;
  final String? helper;
  const _PasswordField({
    required this.controller,
    required this.label,
    this.error,
    this.onDone,
    this.helper,
  });

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => AppTextField(
    controller: widget.controller,
    label: widget.label,
    hint: '••••••••',
    leadingIcon: Icon(Icons.lock_outline_rounded, color: AppColors.primary),
    trailingIcon: IconButton(
      tooltip: _obscure ? 'Tampilkan password' : 'Sembunyikan password',
      onPressed: () => setState(() => _obscure = !_obscure),
      icon: Icon(
        _obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
        color: AppColors.textSecondary,
      ),
    ),
    keyboardType: TextInputType.visiblePassword,
    obscure: _obscure,
    isError: widget.error != null,
    supportingText: widget.error ?? widget.helper,
    containerColor: AppColors.fill,
    imeAction: widget.onDone != null
        ? TextInputAction.done
        : TextInputAction.next,
    onSubmitted: widget.onDone,
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitted = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String? get _emailError {
    if (_email.text.trim().isEmpty) return 'Email wajib diisi';
    if (!_emailRegex.hasMatch(_email.text.trim()))
      return 'Format email belum benar, contoh: nama@email.com';
    return null;
  }

  String? get _passwordError =>
      _password.text.isEmpty ? 'Password wajib diisi' : null;

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (_emailError != null || _passwordError != null) return;
    FocusScope.of(context).unfocus();
    if (await AuthStore.instance.login(_email.text.trim(), _password.text))
      AppNav.go(Routes.setup);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AuthStore.instance,
    builder: (context, _) {
      final auth = AuthStore.current;
      return AuthLayout(
        title: 'Selamat',
        accent: 'datang kembali',
        subtitle: 'Masuk untuk melanjutkan progresmu.',
        children: [
          if (auth.errorMessage != null) ErrorBanner(auth.errorMessage!),
          Appear(
            delayMs: 100,
            durationMs: 500,
            child: _FormCard(
              children: [
                AppTextField(
                  controller: _email,
                  label: 'Email',
                  hint: 'email@kamu.com',
                  leadingIcon: Icon(
                    Icons.mail_outline_rounded,
                    color: AppColors.primary,
                  ),
                  keyboardType: TextInputType.emailAddress,
                  containerColor: AppColors.fill,
                  isError: _submitted && _emailError != null,
                  supportingText: _submitted ? _emailError : null,
                ),
                const SizedBox(height: 12),
                _PasswordField(
                  controller: _password,
                  label: 'Kata sandi',
                  error: _submitted ? _passwordError : null,
                  onDone: _submit,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppTextButton(
                    'Lupa kata sandi?',
                    onPressed: () => AppNav.push(Routes.recover),
                    fontSize: 13,
                    weight: FontWeight.w600,
                  ),
                ),
                PrimaryButton(
                  'Masuk',
                  onPressed: _submit,
                  loading: auth.status == AuthStatus.loading,
                  height: 54,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Appear(
            delayMs: 200,
            durationMs: 500,
            child: AuthMethodButtons(
              emailDividerLabel: 'atau masuk dengan',
              dividerOnTop: true,
            ),
          ),
          const SizedBox(height: 20),
          Appear(
            delayMs: 300,
            durationMs: 500,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Belum punya akun? ',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                  ),
                ),
                _LinkText('Daftar', onTap: () => AppNav.push(Routes.register)),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      );
    },
  );
}

class _LinkText extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  const _LinkText(this.text, {required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
      ),
    ),
  );
}

class _FormCard extends StatelessWidget {
  final List<Widget> children;
  const _FormCard({required this.children});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _agree = false;
  bool _submitted = false;

  @override
  void dispose() {
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String? get _nameError {
    final u = _username.text;
    if (u.isEmpty) return 'Nama wajib diisi';
    if (u.length < 3) return 'Minimal 3 karakter';
    return null;
  }

  String? get _emailError {
    if (_email.text.trim().isEmpty) return 'Email wajib diisi';
    if (!_emailRegex.hasMatch(_email.text.trim()))
      return 'Format email belum benar, contoh: nama@email.com';
    return null;
  }

  String? get _passwordError {
    if (_password.text.isEmpty) return 'Password wajib diisi';
    if (_password.text.length < 8) return 'Minimal 8 karakter';
    return null;
  }

  String? get _agreeError =>
      _agree ? null : 'Setujui ketentuan dan kebijakan privasi dulu';

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if ([
      _nameError,
      _emailError,
      _passwordError,
      _agreeError,
    ].any((e) => e != null))
      return;
    FocusScope.of(context).unfocus();
    final r = await AuthStore.instance.register(
      _email.text.trim(),
      _password.text,
      _username.text.trim(),
    );
    switch (r) {
      case RegistrationResult.success:
        AppNav.go(Routes.setup);
      case RegistrationResult.needsVerification:
        AppNav.go(Routes.verifyEmail);
      case RegistrationResult.failure:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AuthStore.instance,
    builder: (context, _) {
      final auth = AuthStore.current;
      return AuthLayout(
        title: 'Buat',
        accent: 'akun',
        subtitle: 'Hasil assessment kamu akan tersimpan di akun ini.',
        onBack: () => AppNav.popOr(Routes.login),
        children: [
          if (auth.errorMessage != null) ErrorBanner(auth.errorMessage!),
          Appear(
            delayMs: 100,
            durationMs: 500,
            child: _FormCard(
              children: [
                AppTextField(
                  controller: _username,
                  label: 'Nama lengkap',
                  hint: 'Nama lengkapmu',
                  leadingIcon: Icon(
                    Icons.person_outline_rounded,
                    color: AppColors.primary,
                  ),
                  containerColor: AppColors.fill,
                  isError: _submitted && _nameError != null,
                  supportingText: _submitted ? _nameError : null,
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _email,
                  label: 'Email',
                  hint: 'email@kamu.com',
                  leadingIcon: Icon(
                    Icons.mail_outline_rounded,
                    color: AppColors.primary,
                  ),
                  keyboardType: TextInputType.emailAddress,
                  containerColor: AppColors.fill,
                  isError: _submitted && _emailError != null,
                  supportingText: _submitted ? _emailError : null,
                ),
                const SizedBox(height: 16),
                _PasswordField(
                  controller: _password,
                  label: 'Kata sandi',
                  error: _submitted ? _passwordError : null,
                  helper: 'Gunakan huruf besar, angka, dan simbol.',
                  onDone: _submit,
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _agree = !_agree),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: _agree
                              ? AppColors.primary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                          border: _agree
                              ? null
                              : Border.all(
                                  color: AppColors.cardBorder,
                                  width: 1.5,
                                ),
                        ),
                        child: _agree
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 16,
                              )
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Saya setuju dengan Ketentuan dan Kebijakan Privasi',
                          style: TextStyle(
                            color: _submitted && !_agree
                                ? AppColors.danger
                                : AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                PrimaryButton(
                  'Buat akun',
                  onPressed: _submit,
                  loading: auth.status == AuthStatus.loading,
                  height: 54,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Sudah punya akun? ',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
              ),
              _LinkText('Masuk', onTap: () => AppNav.popOr(Routes.login)),
            ],
          ),
          const SizedBox(height: 24),
        ],
      );
    },
  );
}

/// Email verification resend, or password recovery (request link / set new password).
class EmailActionScreen extends StatefulWidget {
  final bool recovery;
  const EmailActionScreen({super.key, this.recovery = false});
  @override
  State<EmailActionScreen> createState() => _EmailActionScreenState();
}

class _EmailActionScreenState extends State<EmailActionScreen> {
  late final TextEditingController _email = TextEditingController(
    text: AuthStore.current.pendingEmail ?? '',
  );
  final _password = TextEditingController();
  int _cooldown = 0;
  Timer? _timer;
  bool _busy = false;
  String? _message;

  bool get _reset => widget.recovery && AuthStore.current.recoveryPending;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldown = 60;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  Future<void> _submit() async {
    if (_busy || _cooldown > 0) return;
    if (_reset && _password.text.length < 8) {
      setState(() => _message = 'Gunakan setidaknya 8 karakter.');
      return;
    }
    if (!_reset && !_email.text.contains('@')) {
      setState(() => _message = 'Isi email yang valid.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_reset) {
        await Supa.client.auth.updateUser(
          UserAttributes(password: _password.text),
        );
        AuthStore.instance.clearRecovery();
        AppNav.go(Routes.setup);
        return;
      } else if (widget.recovery) {
        await Supa.client.auth.resetPasswordForEmail(
          _email.text.trim(),
          redirectTo: Supa.oauthRedirect,
        );
      } else {
        await Supa.client.auth.resend(
          type: OtpType.signup,
          email: _email.text.trim(),
          emailRedirectTo: Supa.oauthRedirect,
        );
      }
      _message =
          'Jika akun memenuhi syarat, email telah dikirim. Buka tautan, lalu masuk. Draft tetap tersimpan di perangkat ini.';
      _startCooldown();
    } catch (_) {
      _message =
          'Permintaan belum berhasil. Periksa koneksi atau coba lagi nanti.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reset = _reset;
    final recovery = widget.recovery;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar(
        recovery ? 'Pulihkan akses' : 'Verifikasi email',
        onBack: AppNav.canPop ? AppNav.pop : null,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Verifikasi tidak sama dengan gagal daftar. Jangan bagikan tautan atau kode kepada siapa pun.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            if (reset)
              AppTextField(
                controller: _password,
                label: 'Password baru',
                obscure: true,
                keyboardType: TextInputType.visiblePassword,
              )
            else
              AppTextField(
                controller: _email,
                label: 'Email (dapat diubah)',
                keyboardType: TextInputType.emailAddress,
              ),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(_message!, style: TextStyle(color: AppColors.textSecondary)),
            ],
            const SizedBox(height: 12),
            PrimaryButton(
              _cooldown > 0
                  ? 'Tunggu ${_cooldown}s'
                  : reset
                  ? 'Simpan password'
                  : recovery
                  ? 'Kirim tautan pemulihan'
                  : 'Kirim ulang verifikasi',
              onPressed: _submit,
              enabled: !_busy && _cooldown == 0,
            ),
            AppTextButton(
              'Sudah verifikasi — masuk',
              onPressed: () => AppNav.go(Routes.login),
            ),
          ],
        ),
      ),
    );
  }
}

/// Google + Web3 wallet options shown above the email form on Login and Register.
class AuthMethodButtons extends StatelessWidget {
  final String emailDividerLabel;
  final bool dividerOnTop;
  const AuthMethodButtons({
    super.key,
    this.emailDividerLabel = 'atau pakai email',
    this.dividerOnTop = false,
  });

  Widget _divider() => Row(
    children: [
      const Expanded(child: AppDivider()),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          emailDividerLabel,
          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
      ),
      const Expanded(child: AppDivider()),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dividerOnTop) ...[_divider(), const SizedBox(height: 16)],
        // Not available yet: shown disabled until Google sign-in is ready.
        _MethodButton(
          background: AppColors.card,
          foreground: AppColors.textPrimary,
          border: AppColors.cardBorder,
          leading: GradientText(
            'G',
            gradient: const SweepGradient(
              colors: [
                Color(0xFFEA4335),
                Color(0xFFFBBC05),
                Color(0xFF34A853),
                Color(0xFF4285F4),
                Color(0xFFEA4335),
              ],
            ),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          title: 'Lanjut dengan Google',
          subtitle: 'Segera hadir',
        ),
        const SizedBox(height: 12),
        // Not available yet: shown disabled until wallet sign-in is ready.
        _MethodButton(
          background: AppColors.card,
          foreground: AppColors.textPrimary,
          border: AppColors.primary.al(0.5),
          leading: Icon(
            Icons.account_balance_wallet_rounded,
            color: AppColors.primaryLight,
          ),
          title: 'Lanjut dengan Web3 Wallet',
          subtitle: 'Segera hadir',
        ),
        if (!dividerOnTop) ...[
          const SizedBox(height: 24),
          _divider(),
          const SizedBox(height: 20),
        ],
      ],
    );
  }
}

class _MethodButton extends StatelessWidget {
  final VoidCallback? onTap;
  final Color background;
  final Color foreground;
  final Widget leading;
  final String title;
  final Color? border;
  final String? subtitle;
  final bool busy;
  const _MethodButton({
    this.onTap,
    required this.background,
    required this.foreground,
    required this.leading,
    required this.title,
    this.border,
    this.subtitle,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(30);
    final enabled = onTap != null || busy;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: background,
              borderRadius: r,
              border: border == null ? null : Border.all(color: border!),
            ),
            child: Row(
              children: [
                SizedBox(width: 24, height: 24, child: Center(child: leading)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (busy)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: foreground,
                      strokeWidth: 2,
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
