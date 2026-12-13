import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_app_logo.dart';
import '../../core/widgets/glass_widgets.dart';
import 'auth_controller.dart';
import 'clerk_auth_models.dart';

/// Displays the native Clerk Sign-In / Sign-Up / Email OTP / Google & Apple SSO modal sheet.
Future<void> showClerkSignInSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const ClerkSignInSheet(),
  );
}

class ClerkSignInSheet extends ConsumerStatefulWidget {
  const ClerkSignInSheet({super.key});

  @override
  ConsumerState<ClerkSignInSheet> createState() => _ClerkSignInSheetState();
}

class _ClerkSignInSheetState extends ConsumerState<ClerkSignInSheet> {
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  bool _isSignUp = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submitPrimary() async {
    final notifier = ref.read(authControllerProvider.notifier);
    final authState = ref.read(authControllerProvider);

    if (authState.pendingVerification != PendingVerificationKind.none) {
      final ok = await notifier.verifyPendingCode(_codeController.text);
      if (ok && mounted) Navigator.of(context).pop();
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) return;

    final ok = _isSignUp
        ? await notifier.signUpWithPassword(
            email: email,
            password: password,
            firstName: _firstNameController.text,
            lastName: _lastNameController.text,
          )
        : await notifier.signInWithPassword(email: email, password: password);
    if (ok && mounted) Navigator.of(context).pop();
  }

  Future<void> _sendOtpOnly() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) return;
    await ref.read(authControllerProvider.notifier).sendEmailOtpCode(
          email: email,
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final strings = ref.watch(appStringsProvider);
    final authState = ref.watch(authControllerProvider);
    final isPendingCode =
        authState.pendingVerification != PendingVerificationKind.none;

    // Auto-close if OAuth deep-link completes while sheet is open
    ref.listen<AuthSessionState>(authControllerProvider, (prev, next) {
      if ((prev?.isSignedIn ?? false) == false && next.isSignedIn && mounted) {
        Navigator.of(context).pop();
      }
    });

    return Padding(
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Center(
              child: ElAppAnimatedLogo(size: 62),
            ),
            const SizedBox(height: 12),
            Text(
              _isSignUp ? strings.signUp : strings.signIn,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: colors.foreground,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              strings.guestModeSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: colors.mutedForeground,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            if (!AppConfig.hasClerkPublishableKey) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.warning.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  strings.isAr
                      ? 'ملاحظة للمطور: أضف مفتاح CLERK_PUBLISHABLE_KEY الخاص بـ elapp.ai في ملف .env.json لتفعيل تسجيل الدخول المباشر. يعمل وضع الزائر بكامل الميزات حالياً.'
                      : 'Developer note: Add your elapp.ai CLERK_PUBLISHABLE_KEY to .env.json to enable Clerk login. Full Guest Mode is active right now.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.foreground,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (!isPendingCode) ...[
              OutlinedButton.icon(
                onPressed: authState.isBusy
                    ? null
                    : () => ref
                        .read(authControllerProvider.notifier)
                        .startBrowserSso(isSignUp: _isSignUp),
                icon: Icon(
                  Icons.verified_user_outlined,
                  size: 19,
                  color: colors.primaryCyan,
                ),
                label: Text(
                  strings.continueWithBrowserSso,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.foreground,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: BorderSide(color: colors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: Divider(color: colors.border)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      strings.isAr ? 'أو بالبريد الإلكتروني' : 'OR WITH EMAIL',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ),
                  Expanded(child: Divider(color: colors.border)),
                ],
              ),
              const SizedBox(height: 16),
              if (_isSignUp) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _firstNameController,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: strings.isAr ? 'الاسم الأول' : 'First name',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _lastNameController,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: strings.isAr ? 'اسم العائلة' : 'Last name',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: strings.emailLabel,
                  prefixIcon: const Icon(Icons.alternate_email_rounded, size: 19),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submitPrimary(),
                decoration: InputDecoration(
                  labelText: strings.passwordLabel,
                  prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                    ),
                  ),
                ),
              ),
              if (!_isSignUp)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: authState.isBusy ? null : _sendOtpOnly,
                    child: Text(
                      strings.isAr
                          ? 'إرسال رمز دخول لمرة واحدة للبريد'
                          : 'Email me a one-time sign-in code',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.primaryCyan,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(height: 14),
            ] else ...[
              Text(
                strings.isAr
                    ? 'أدخل الرمز المرسل إلى ${authState.pendingEmail ?? ''}'
                    : 'Enter the 6-digit code sent to ${authState.pendingEmail ?? ''}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: colors.foreground,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                onSubmitted: (_) => _submitPrimary(),
                decoration: InputDecoration(
                  labelText: strings.verificationCodeLabel,
                  prefixIcon: const Icon(Icons.pin_outlined),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (authState.errorMessage != null &&
                authState.errorMessage!.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: colors.danger.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colors.danger.withValues(alpha: 0.30),
                  ),
                ),
                child: Text(
                  authState.errorMessage!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            ElPrimaryButton(
              label: isPendingCode
                  ? strings.verifyCode
                  : (_isSignUp ? strings.signUp : strings.signIn),
              isLoading: authState.isBusy,
              useGradient: true,
              onPressed: _submitPrimary,
            ),
            const SizedBox(height: 10),
            if (isPendingCode)
              TextButton(
                onPressed: () => ref
                    .read(authControllerProvider.notifier)
                    .cancelPendingVerification(),
                child: Text(strings.isAr ? 'رجوع' : 'Back'),
              )
            else
              TextButton(
                onPressed: () => setState(() => _isSignUp = !_isSignUp),
                child: Text(
                  _isSignUp
                      ? (strings.isAr
                          ? 'لديك حساب بالفعل؟ سجّل الدخول'
                          : 'Already have an account? Sign In')
                      : (strings.isAr
                          ? 'ليس لديك حساب؟ أنشئ حساباً جديداً'
                          : "Don't have an account? Create one"),
                  style: TextStyle(
                    color: colors.primaryCyan,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
