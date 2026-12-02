import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pulse_ring_logo.dart';
import 'user_profile.dart';

const passwordRecoveryRedirect = 'com.example.novafy://reset-password';
const emailConfirmationRedirect = 'com.example.novafy://auth-callback';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.supabaseClient, required this.profileStore});

  final SupabaseClient? supabaseClient;
  final UserProfileStore profileStore;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _nicknameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isCreatingAccount = true;
  bool _isAuthenticating = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _nicknameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _authenticate() async {
    final client = widget.supabaseClient;
    if (client == null) {
      _showMessage(
        'Cloud sign-in is not configured. Build with your Supabase URL and publishable key.',
      );
      return;
    }

    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final nickname = _nicknameController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty ||
        password.isEmpty ||
        (_isCreatingAccount && name.isEmpty) ||
        (_isCreatingAccount && nickname.isEmpty)) {
      _showMessage(
        _isCreatingAccount
            ? 'Enter your name, email, nickname, and password.'
            : 'Enter your email and password.',
      );
      return;
    }

    setState(() => _isAuthenticating = true);
    try {
      if (_isCreatingAccount) {
        final response = await client.auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: emailConfirmationRedirect,
          data: {'name': name, 'nickname': nickname},
        );
        final user = response.user;
        if (user == null) {
          throw StateError('Supabase did not return the created account.');
        }
        if (user.identities != null && user.identities!.isEmpty) {
          if (mounted) setState(() => _isCreatingAccount = false);
          _showMessage(
            'An account already uses this email. Log in with your password instead.',
          );
          return;
        }
        await widget.profileStore.saveProfile(
          name: name,
          email: email,
          nickname: nickname,
        );
        if (!mounted) return;
        if (response.session == null) {
          setState(() => _isCreatingAccount = false);
          _showMessage(
            'Check your email to confirm your account, then log in.',
          );
        }
      } else {
        final response = await client.auth.signInWithPassword(
          email: email,
          password: password,
        );
        final user = response.user;
        if (user == null) {
          throw StateError('Supabase did not return the signed-in account.');
        }

        final metadata = user.userMetadata ?? const <String, dynamic>{};
        final accountName = metadata['name'];
        final accountNickname = metadata['nickname'];
        final savedName = _nameForAccount(email, accountName, name);
        final savedNickname =
            accountNickname is String && accountNickname.trim().isNotEmpty
            ? accountNickname.trim()
            : _nicknameForExistingProfile(email, savedName);

        await widget.profileStore.saveProfile(
          name: savedName,
          email: user.email ?? email,
          nickname: savedNickname,
        );
      }
    } on AuthException catch (error) {
      _showMessage(_authErrorMessage(error));
    } catch (error) {
      _showMessage('Authentication failed: $error');
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  Future<void> _requestPasswordReset() async {
    final client = widget.supabaseClient;
    if (client == null) {
      _showMessage(
        'Cloud sign-in is not configured. Build with your Supabase URL and publishable key.',
      );
      return;
    }

    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showMessage('Enter your account email first.');
      return;
    }

    setState(() => _isAuthenticating = true);
    try {
      await client.auth.resetPasswordForEmail(
        email,
        redirectTo: passwordRecoveryRedirect,
      );
      _showMessage(
        'If an account exists for this email, Supabase will send a password reset link.',
      );
    } on AuthException catch (error) {
      _showMessage('Could not send reset email: ${error.message}');
    } catch (error) {
      _showMessage('Could not send reset email: $error');
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  Future<void> _resendConfirmationEmail() async {
    final client = widget.supabaseClient;
    if (client == null) {
      _showMessage(
        'Cloud sign-in is not configured. Build with your Supabase URL and publishable key.',
      );
      return;
    }

    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showMessage('Enter your account email first.');
      return;
    }

    setState(() => _isAuthenticating = true);
    try {
      await client.auth.resend(
        type: OtpType.signup,
        email: email,
        emailRedirectTo: emailConfirmationRedirect,
      );
      _showMessage(
        'If this account still needs confirmation, Supabase sent a new email. Open it on this device to finish signing in.',
      );
    } on AuthException catch (error) {
      _showMessage('Could not resend confirmation email: ${error.message}');
    } catch (error) {
      _showMessage('Could not resend confirmation email: $error');
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  String _authErrorMessage(AuthException error) {
    final message = error.message.toLowerCase();
    if (_isCreatingAccount &&
        (message.contains('already registered') ||
            message.contains('already exists') ||
            error.code == 'user_already_exists' ||
            error.code == 'email_exists')) {
      if (mounted) setState(() => _isCreatingAccount = false);
      return 'An account already uses this email. Log in with your password instead.';
    }
    if (!_isCreatingAccount &&
        (message.contains('invalid login credentials') ||
            message.contains('invalid credentials') ||
            error.code == 'invalid_credentials')) {
      return 'Email or password is incorrect. Check your password, or create a profile if you have not registered yet.';
    }
    if (!_isCreatingAccount &&
        (message.contains('email not confirmed') ||
            error.code == 'email_not_confirmed')) {
      return 'Confirm your email using the link Supabase sent, then log in.';
    }
    if (_isCreatingAccount &&
        (error.code == 'weak_password' ||
            message.contains('password should be at least'))) {
      return 'Choose a stronger password that meets your Supabase password requirements.';
    }
    if (message.contains('email rate limit exceeded') ||
        error.code == 'over_email_send_rate_limit') {
      return 'Supabase is temporarily limiting confirmation emails. Wait a few minutes, then try again.';
    }
    if (message.contains('database error saving new user')) {
      return 'Supabase could not create the profile. Run the latest supabase/schema.sql in your project’s SQL Editor, then try again.';
    }
    return 'Authentication failed: ${error.message}';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF282828),
      ),
    );
  }

  String _nicknameForExistingProfile(String email, String name) {
    final profile = widget.profileStore.profile;
    if (profile != null &&
        profile.email.toLowerCase() == email.toLowerCase() &&
        profile.nickname.trim().isNotEmpty) {
      return profile.nickname.trim();
    }
    return name;
  }

  String _nameForAccount(
    String email,
    Object? accountName,
    String enteredName,
  ) {
    if (accountName is String && accountName.trim().isNotEmpty) {
      return accountName.trim();
    }
    final profile = widget.profileStore.profile;
    if (profile != null &&
        profile.email.toLowerCase() == email.toLowerCase() &&
        profile.name.trim().isNotEmpty) {
      return profile.name.trim();
    }
    if (enteredName.trim().isNotEmpty) return enteredName.trim();
    return email.split('@').first;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const PulseRingLogo(size: 72),
                  const SizedBox(height: 16),
                  const Text(
                    'Novafy',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Music for your approved community',
                    style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 16),
                  ),
                  const SizedBox(height: 36),
                  if (_isCreatingAccount) ...[
                    _inputField(
                      controller: _nameController,
                      label: 'Name',
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 14),
                  ],
                  _inputField(
                    controller: _emailController,
                    label: 'Email',
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                  ),
                  if (_isCreatingAccount) ...[
                    const SizedBox(height: 14),
                    _inputField(
                      controller: _nicknameController,
                      label: 'Nickname',
                      textInputAction: TextInputAction.next,
                    ),
                  ],
                  const SizedBox(height: 14),
                  _inputField(
                    controller: _passwordController,
                    label: 'Password',
                    obscureText: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _authenticate(),
                  ),
                  const SizedBox(height: 24),
                  _PrimaryButton(
                    label: _isCreatingAccount ? 'Create profile' : 'Log in',
                    onPressed: _isAuthenticating ? null : _authenticate,
                    isLoading: _isAuthenticating,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _isAuthenticating
                        ? null
                        : () => setState(
                            () => _isCreatingAccount = !_isCreatingAccount,
                          ),
                    child: Text(
                      _isCreatingAccount
                          ? 'Already have a profile? Log in'
                          : 'First time here? Create a profile',
                      style: const TextStyle(color: Color(0xFF1ED760)),
                    ),
                  ),
                  if (!_isCreatingAccount)
                    TextButton(
                      onPressed: _isAuthenticating
                          ? null
                          : _resendConfirmationEmail,
                      child: const Text(
                        'Resend confirmation email',
                        style: TextStyle(color: Color(0xFF1ED760)),
                      ),
                    ),
                  if (!_isCreatingAccount)
                    TextButton(
                      onPressed: _isAuthenticating
                          ? null
                          : _requestPasswordReset,
                      child: const Text(
                        'Forgot password?',
                        style: TextStyle(color: Color(0xFF1ED760)),
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your password is never saved on this device. Your Supabase session keeps you signed in.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF888888),
                      fontSize: 12,
                      height: 1.4,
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

  Widget _inputField({
    required TextEditingController controller,
    required String label,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    bool obscureText = false,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      onSubmitted: onSubmitted,
      style: const TextStyle(color: Colors.white),
      decoration: _inputDecoration(label),
    );
  }

  static InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Color(0xFFB3B3B3)),
      filled: true,
      fillColor: const Color(0xFF181818),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF333333)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF1ED760), width: 2),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    required this.isLoading,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF1ED760),
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.black,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }
}
