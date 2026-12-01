import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/evora_colors.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../routes/app_router.dart';
import '../models/auth_state.dart';
import '../providers/auth_provider.dart';
import '../widgets/unregistered_worker_dialog.dart';

enum _AuthMethod { phone, email }

/// Screen where provisioned municipal field workers and supervisors authenticate
/// via registered Phone OTP or Staff Email & Password.
/// Self-registration / account creation is strictly disabled.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  _AuthMethod _selectedMethod = _AuthMethod.phone;

  final TextEditingController _phoneController = TextEditingController();
  final FocusNode _phoneFocusNode = FocusNode();

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _emailFocusNode = FocusNode();
  final FocusNode _passwordFocusNode = FocusNode();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _phoneController.dispose();
    _phoneFocusNode.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _onGetOtpPressed() {
    final rawPhone = _phoneController.text.trim();
    if (rawPhone.isEmpty) return;
    ref.read(authNotifierProvider.notifier).sendOtp(rawPhone);
  }

  void _fillTestNumber() {
    _phoneController.text = '9999999999';
    _phoneFocusNode.unfocus();
    _onGetOtpPressed();
  }

  void _onEmailSignInPressed() {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    ref.read(authNotifierProvider.notifier).signInWithEmail(
          email: email,
          password: password,
        );
  }

  void _fillSupervisorEmail() {
    _emailController.text = 'bhavyapandey22995@gmail.com';
    _passwordFocusNode.requestFocus();
  }

  Future<void> _onForgotPasswordPressed() async {
    final email = _emailController.text.trim();
    final success = await ref
        .read(authNotifierProvider.notifier)
        .sendPasswordResetEmail(email);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Password reset / setup email sent to $email. Check your inbox.',
          ),
          backgroundColor: EvoraColors.pinePrimary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _switchMethod(_AuthMethod method) {
    if (_selectedMethod == method) return;
    ref.read(authNotifierProvider.notifier).clearError();
    setState(() {
      _selectedMethod = method;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final authState = ref.watch(authNotifierProvider);

    ref.listen<AuthState>(authNotifierProvider, (prev, next) {
      if (prev?.status != AuthStatus.otpSent &&
          next.status == AuthStatus.otpSent) {
        context.go(WorkerRoutes.otpVerify);
      } else if (prev?.status != AuthStatus.unregisteredWorker &&
          next.status == AuthStatus.unregisteredWorker &&
          _selectedMethod == _AuthMethod.email) {
        UnregisteredWorkerDialog.show(
          context,
          phoneNumber: next.email ?? _emailController.text.trim(),
          onDismiss: () {
            ref.read(authNotifierProvider.notifier).resetToPhoneInput();
          },
        );
      }
    });

    return Scaffold(
      backgroundColor: EvoraColors.cloudSurface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding:
                const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Header with Transparent Logo
                Center(
                  child: Hero(
                    tag: 'evora_worker_brand_logo',
                    child: Image.asset(
                      AppConstants.logoCroppedAsset,
                      height: 52,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                        Icons.nature_people_rounded,
                        size: 48,
                        color: EvoraColors.pinePrimary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    AppConstants.appName,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: EvoraColors.pinePrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: Text(
                    l10n?.authLoginTitle ?? 'Municipal Field Worker Sign In',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: EvoraColors.slateCharcoal,
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Card Container
                Container(
                  padding: const EdgeInsets.all(22.0),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: EvoraColors.cloudBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Dual Sign-In Method Switcher (Phone OTP | Email)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: EvoraColors.cloudSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: EvoraColors.cloudBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _AuthMethodTab(
                                key: const Key('tab_auth_phone'),
                                icon: Icons.phone_android_rounded,
                                label: 'Phone OTP',
                                selected: _selectedMethod == _AuthMethod.phone,
                                onTap: () => _switchMethod(_AuthMethod.phone),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _AuthMethodTab(
                                key: const Key('tab_auth_email'),
                                icon: Icons.email_outlined,
                                label: 'Email',
                                selected: _selectedMethod == _AuthMethod.email,
                                onTap: () => _switchMethod(_AuthMethod.email),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      if (_selectedMethod == _AuthMethod.phone)
                        ..._buildPhoneSection(l10n, authState)
                      else
                        ..._buildEmailSection(authState),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
                // Security policy footnote
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.lock_outline,
                        size: 14,
                        color: EvoraColors.slateMuted,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          l10n?.authRestrictedNotice ??
                              'Authorized Municipal Staff Only • Self-registration is disabled.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: EvoraColors.slateMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPhoneSection(
      AppLocalizations? l10n, AuthState authState) {
    return [
      Text(
        l10n?.authPhoneLabel ?? 'Mobile Number',
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: EvoraColors.slateCharcoal,
        ),
      ),
      const SizedBox(height: 8),

      // Phone Input Row with Country Code
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: EvoraColors.cloudSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: EvoraColors.cloudBorder),
            ),
            alignment: Alignment.center,
            child: const Text(
              '+91',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: EvoraColors.slateCharcoal,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const Key('input_worker_phone'),
              controller: _phoneController,
              focusNode: _phoneFocusNode,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: EvoraColors.slateCharcoal,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: InputDecoration(
                counterText: '',
                hintText: l10n?.authPhoneHint ?? '98765 43210',
                hintStyle: const TextStyle(
                  color: EvoraColors.slateMuted,
                  fontWeight: FontWeight.w400,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                filled: true,
                fillColor: Colors.white,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: EvoraColors.cloudBorder,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: EvoraColors.emeraldAccent,
                    width: 2.0,
                  ),
                ),
              ),
              onSubmitted: (_) => _onGetOtpPressed(),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),

      // Quick Test Worker Preset Chip
      Align(
        alignment: Alignment.centerLeft,
        child: ActionChip(
          avatar: const Icon(
            Icons.verified_user_outlined,
            size: 16,
            color: EvoraColors.pinePrimary,
          ),
          label: Text(
            l10n?.authTestChip ?? 'Quick Test Worker (9999999999)',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: EvoraColors.pinePrimary,
            ),
          ),
          backgroundColor: EvoraColors.emeraldAccent.withValues(alpha: 0.08),
          side: BorderSide(
            color: EvoraColors.emeraldAccent.withValues(alpha: 0.3),
          ),
          onPressed:
              (authState.isBusy || authState.status == AuthStatus.otpSent)
                  ? null
                  : _fillTestNumber,
        ),
      ),
      const SizedBox(height: 20),

      if (authState.errorMessage != null) ...[
        _buildErrorBanner(authState.errorMessage!),
        const SizedBox(height: 16),
      ],

      // Get OTP Button
      SizedBox(
        height: AppConstants.minTouchTargetSize,
        child: ElevatedButton(
          onPressed:
              (authState.isBusy || authState.status == AuthStatus.otpSent)
                  ? null
                  : _onGetOtpPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: EvoraColors.pinePrimary,
            foregroundColor: Colors.white,
            disabledBackgroundColor:
                EvoraColors.pinePrimary.withValues(alpha: 0.6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            elevation: 0,
          ),
          child: authState.status == AuthStatus.sendingOtp
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Text(
                  l10n?.authGetOtp ?? 'Get Verification OTP',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
    ];
  }

  List<Widget> _buildEmailSection(AuthState authState) {
    return [
      const Text(
        'Municipal Staff / Supervisor Email',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: EvoraColors.slateCharcoal,
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('input_staff_email'),
        controller: _emailController,
        focusNode: _emailFocusNode,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: EvoraColors.slateCharcoal,
        ),
        decoration: InputDecoration(
          prefixIcon: const Icon(
            Icons.email_outlined,
            size: 20,
            color: EvoraColors.slateMuted,
          ),
          hintText: 'bhavyapandey22995@gmail.com',
          hintStyle: const TextStyle(
            color: EvoraColors.slateMuted,
            fontWeight: FontWeight.w400,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          filled: true,
          fillColor: Colors.white,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: EvoraColors.cloudBorder,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: EvoraColors.emeraldAccent,
              width: 2.0,
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        'Password',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: EvoraColors.slateCharcoal,
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('input_staff_password'),
        controller: _passwordController,
        focusNode: _passwordFocusNode,
        obscureText: _obscurePassword,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _onEmailSignInPressed(),
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: EvoraColors.slateCharcoal,
        ),
        decoration: InputDecoration(
          prefixIcon: const Icon(
            Icons.lock_outline_rounded,
            size: 20,
            color: EvoraColors.slateMuted,
          ),
          suffixIcon: IconButton(
            icon: Icon(
              _obscurePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 20,
              color: EvoraColors.slateMuted,
            ),
            onPressed: () {
              setState(() {
                _obscurePassword = !_obscurePassword;
              });
            },
          ),
          hintText: 'Enter account password',
          hintStyle: const TextStyle(
            color: EvoraColors.slateMuted,
            fontWeight: FontWeight.w400,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          filled: true,
          fillColor: Colors.white,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: EvoraColors.cloudBorder,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(
              color: EvoraColors.emeraldAccent,
              width: 2.0,
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),

      // Supervisor Quick Fill + Forgot/Set Password
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 6,
        children: [
          ActionChip(
            avatar: const Icon(
              Icons.admin_panel_settings_outlined,
              size: 16,
              color: EvoraColors.pinePrimary,
            ),
            label: const Text(
              'Supervisor Email',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: EvoraColors.pinePrimary,
              ),
            ),
            backgroundColor: EvoraColors.emeraldAccent.withValues(alpha: 0.08),
            side: BorderSide(
              color: EvoraColors.emeraldAccent.withValues(alpha: 0.3),
            ),
            onPressed: authState.isBusy ? null : _fillSupervisorEmail,
          ),
          TextButton(
            onPressed: authState.isBusy ? null : _onForgotPasswordPressed,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Forgot / Set Password?',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: EvoraColors.pinePrimary,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),

      if (authState.errorMessage != null) ...[
        _buildErrorBanner(authState.errorMessage!),
        const SizedBox(height: 16),
      ],

      // Sign In with Email Button (Sign-In Only, No Create Account)
      SizedBox(
        height: AppConstants.minTouchTargetSize,
        child: ElevatedButton(
          key: const Key('btn_email_sign_in'),
          onPressed: authState.isBusy ? null : _onEmailSignInPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: EvoraColors.pinePrimary,
            foregroundColor: Colors.white,
            disabledBackgroundColor:
                EvoraColors.pinePrimary.withValues(alpha: 0.6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            elevation: 0,
          ),
          child: authState.status == AuthStatus.verifying
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Text(
                  'Sign In with Email',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
    ];
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: Colors.red.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.red.shade900,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthMethodTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AuthMethodTab({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? EvoraColors.pinePrimary : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : EvoraColors.slateMuted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : EvoraColors.slateCharcoal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
