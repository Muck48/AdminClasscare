import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key});

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage>
    with SingleTickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();

  bool _isLoading = false;
  bool _isCheckingSession = true;
  bool _isPasswordVisible = false;
  bool _emailHasError = false;
  bool _passwordHasError = false;
  String? _emailErrorText;
  String? _passwordErrorText;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  final supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );
    _animationController.forward();
    _checkSessionAndRedirect();
  }

  Future<void> _checkSessionAndRedirect() async {
    final session = supabase.auth.currentSession;
    if (!mounted) return;

    if (session != null) {
      Navigator.pushReplacementNamed(context, '/dashboard');
      return;
    }

    setState(() => _isCheckingSession = false);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    _animationController.dispose();
    super.dispose();
  }

  bool _validateFields() {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    final emailEmpty = email.isEmpty;
    final passwordEmpty = password.isEmpty;

    setState(() {
      _emailHasError = emailEmpty;
      _passwordHasError = passwordEmpty;
      _emailErrorText = emailEmpty ? 'Please enter your email.' : null;
      _passwordErrorText = passwordEmpty ? 'Please enter your password.' : null;
    });

    return !(emailEmpty || passwordEmpty);
  }

  Future<void> _handleLogin() async {
    if (!_validateFields()) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await supabase.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      if (response.user != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Login successful! Welcome back."),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
          Navigator.pushReplacementNamed(context, '/dashboard');
        }
      }
    } on AuthException catch (e) {
      setState(() {
        _emailHasError = true;
        _passwordHasError = true;
        _emailErrorText = 'Invalid credentials.';
        _passwordErrorText = 'Invalid credentials.';
      });
      _showErrorSnackBar(e.message);
    } catch (e) {
      _showErrorSnackBar("An unexpected error occurred.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFB23A3A),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    if (_isCheckingSession) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Row(
          children: [
            if (size.width > 800)
              Expanded(
                flex: 2,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFB23A3A), Color(0xFF8B2626)],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: -100,
                        left: -100,
                        child: Container(
                          width: 300,
                          height: 300,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 60.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 100,
                              width: 100,
                              child: Image.asset(
                                'assets/images/classcare_logo.png',
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) {
                                  return const Icon(Icons.shield_rounded,
                                      color: Color(0xFFFFD700), size: 100);
                                },
                              ),
                            ),
                            const SizedBox(height: 30),
                            const Text(
                              "ClassCare",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 56,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5,
                              ),
                            ),
                            const Text(
                              "Admin Management Portal",
                              style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 20,
                                  letterSpacing: 0.5),
                            ),
                            const SizedBox(height: 60),
                            _buildFeatureItem(Icons.security_outlined,
                                "Authenticated Access Control"),
                            _buildFeatureItem(Icons.analytics_outlined,
                                "Real-time Report Tracking"),
                            _buildFeatureItem(
                                Icons.assignment_turned_in_outlined,
                                "Official Case Resolution"),
                            _buildFeatureItem(
                                Icons.notifications_active_outlined,
                                "Instant AI Flag Alerts"),
                            const SizedBox(height: 100),
                            const Text(
                              "© 2026 ClassCare University System",
                              style: TextStyle(
                                  color: Colors.white38, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              flex: 3,
              child: Container(
                color: const Color(0xFFF8F9FB),
                child: Center(
                  child: SingleChildScrollView(
                    child: Container(
                      width: 450,
                      padding: const EdgeInsets.all(50),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.04),
                            blurRadius: 30,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            "Admin Login",
                            style: TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF333333)),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            "Enter credentials to manage reports",
                            style: TextStyle(color: Colors.grey, fontSize: 14),
                          ),
                          const SizedBox(height: 45),
                          _buildInputLabel("Username / Email"),
                          const SizedBox(height: 10),
                          _buildTextField(
                            controller: _emailController,
                            hint: "admin@classcare.com",
                            icon: Icons.email_outlined,
                            hasError: _emailHasError,
                            errorText: _emailErrorText,
                            textInputAction: TextInputAction.next,
                            onSubmitted: (_) {
                              _passwordFocusNode.requestFocus();
                            },
                          ),
                          const SizedBox(height: 25),
                          _buildInputLabel("Password"),
                          const SizedBox(height: 10),
                          _buildTextField(
                            controller: _passwordController,
                            hint: "••••••",
                            icon: Icons.lock_outline,
                            isPassword: true,
                            hasError: _passwordHasError,
                            errorText: _passwordErrorText,
                            focusNode: _passwordFocusNode,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _handleLogin(),
                          ),
                          const SizedBox(
                              height: 45), // เพิ่มระยะห่างแทนที่ปุ่มที่เอาออก
                          SizedBox(
                            width: double.infinity,
                            height: 55,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _handleLogin,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFB23A3A),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(15)),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text(
                                      "Sign In",
                                      style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold),
                                    ),
                            ),
                          ),
                        ],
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

  Widget _buildInputLabel(String label) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: Color(0xFF444444)),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool isPassword = false,
    bool hasError = false,
    String? errorText,
    FocusNode? focusNode,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      onChanged: (_) {
        if (!hasError) return;
        setState(() {
          if (controller == _emailController) {
            _emailHasError = false;
            _emailErrorText = null;
          } else if (controller == _passwordController) {
            _passwordHasError = false;
            _passwordErrorText = null;
          }
        });
      },
      obscureText: isPassword && !_isPasswordVisible,
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        errorText: errorText,
        hintStyle: const TextStyle(color: Colors.grey, fontSize: 14),
        prefixIcon: Icon(icon, size: 22, color: Colors.grey),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  _isPasswordVisible ? Icons.visibility : Icons.visibility_off,
                  size: 20,
                  color: Colors.grey,
                ),
                onPressed: () =>
                    setState(() => _isPasswordVisible = !_isPasswordVisible),
              )
            : null,
        filled: true,
        fillColor: const Color(0xFFF5F6F9),
        contentPadding: const EdgeInsets.symmetric(vertical: 18),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(
            color: hasError ? const Color(0xFFB23A3A) : Colors.transparent,
            width: hasError ? 1.4 : 1,
          ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Color(0xFFB23A3A), width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Color(0xFFB23A3A), width: 1.8),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(
            color: hasError ? const Color(0xFFB23A3A) : const Color(0xFFB23A3A),
            width: hasError ? 1.8 : 1.5,
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w400),
            ),
          ),
        ],
      ),
    );
  }
}
