// lib/screens/otp_verification_screen.dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../widgets/auth_backdrop.dart';
import '../widgets/otp_input.dart';
import 'forgot_password_screen.dart';
import 'reset_password_screen.dart';

class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({super.key, required this.email});

  final String email;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  static const int _resendCooldown = 60;

  final OtpInputController _otpController = OtpInputController();
  Timer? _timer;
  int _countdown = _resendCooldown;
  String? _error;
  String? _notice;
  bool _loading = false;
  bool _resending = false;

  @override
  void initState() {
    super.initState();
    _startCountdown(_resendCooldown);

    // Focus the first OTP box once the screen has been laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _otpController.focusNodes.first.requestFocus();
    });
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    _countdown = seconds;
    if (mounted) setState(() {});
    if (seconds <= 0) return;

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _countdown = (_countdown - 1).clamp(0, _resendCooldown).toInt();
      });
      if (_countdown <= 0) timer.cancel();
    });
  }

  String get _formattedCountdown {
    final minutes = _countdown ~/ 60;
    final seconds = _countdown % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _handleVerify() async {
    if (_loading) return;

    final otp = _otpController.text;
    if (!_otpController.isComplete || otp.length != 6) {
      setState(() => _error = 'Enter the complete 6-digit verification code.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _notice = null;
    });

    try {
      final data = await Provider.of<AuthProvider>(
        context,
        listen: false,
      ).verifyPasswordResetOtp(email: widget.email, otp: otp);

      final resetToken = data['resetToken'];
      if (resetToken is! String || resetToken.isEmpty) {
        throw const FormatException(
          'We could not start the password reset. Please request a new code.',
        );
      }

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ResetPasswordScreen(
            email: widget.email,
            resetToken: resetToken,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleResend() async {
    if (_resending || _loading || _countdown > 0) return;

    setState(() {
      _resending = true;
      _error = null;
      _notice = null;
    });

    try {
      final data = await Provider.of<AuthProvider>(
        context,
        listen: false,
      ).requestPasswordReset(widget.email);

      if (!mounted) return;
      _otpController.clear();
      final cooldown = data['resendAfterSeconds'];
      _startCountdown(
        cooldown is num ? cooldown.round().clamp(1, 60).toInt() : _resendCooldown,
      );
      setState(() {
        _notice = 'A new verification code has been sent to your email.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'VERIFY CODE',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
          ),
        ),
        centerTitle: true,
      ),
      body: AuthBackdrop(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.viewPaddingOf(context).top + kToolbarHeight + 12,
              20,
              24,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 30,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      const Text(
                        'Check Your Email',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text.rich(
                        TextSpan(
                          text: 'We sent a 6-digit code to\n',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: Colors.grey[500],
                          ),
                          children: [
                            TextSpan(
                              text: widget.email,
                              style: const TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'The code expires in 5 minutes.',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey[400],
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),

                      if (_error != null) ...[
                        _MessageBox(
                          message: _error!,
                          isSuccess: false,
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (_notice != null) ...[
                        _MessageBox(
                          message: _notice!,
                          isSuccess: true,
                        ),
                        const SizedBox(height: 14),
                      ],

                      OtpInput(
                        controller: _otpController,
                        enabled: !_loading,
                        hasError: _error != null,
                        onChanged: (_) {
                          if (_error != null) {
                            setState(() => _error = null);
                          }
                        },
                      ),
                      const SizedBox(height: 24),

                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _loading ? null : _handleVerify,
                        child: _loading
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'VERIFY CODE',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1,
                                ),
                              ),
                      ),
                      const SizedBox(height: 18),

                      Center(
                        child: _countdown > 0
                            ? Text(
                                'Resend code in $_formattedCountdown',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey[400],
                                ),
                              )
                            : TextButton.icon(
                                onPressed: _resending ? null : _handleResend,
                                icon: _resending
                                    ? const SizedBox(
                                        height: 14,
                                        width: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.black,
                                        ),
                                      )
                                    : const Icon(Icons.refresh, size: 16),
                                label: Text(
                                  _resending ? 'SENDING...' : 'RESEND CODE',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.black,
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),

                      GestureDetector(
                        onTap: () {
                          if (_loading) return;
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ForgotPasswordScreen(),
                            ),
                          );
                        },
                        child: const Text(
                          'Use a different email',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            decoration: TextDecoration.underline,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.lock_outline,
                            size: 14,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Never share this code with anyone',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey[400],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.message, required this.isSuccess});

  final String message;
  final bool isSuccess;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isSuccess ? Colors.black : Colors.grey[100],
        borderRadius: BorderRadius.circular(12),
        border: isSuccess ? null : Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isSuccess ? Icons.check_circle_outline : Icons.error_outline,
            size: 16,
            color: isSuccess ? Colors.white : Colors.black,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isSuccess ? Colors.white : Colors.black,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
