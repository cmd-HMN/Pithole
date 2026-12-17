import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/app_models.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/widgets/soft_widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _isSignup = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit({required String role}) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final email = _emailCtrl.text.trim();
    final isAdmin = role == 'admin' || email.toLowerCase().contains('admin');
    ref.read(currentUserProvider.notifier).state = UserProfile(
      uid: isAdmin ? 'admin-1' : 'citizen-1',
      name: _nameCtrl.text.trim().isEmpty ? (isAdmin ? 'Municipal Admin' : 'Hafiz Muhammad Noor') : _nameCtrl.text.trim(),
      email: email,
      role: isAdmin ? 'admin' : 'citizen',
    );
    if (!mounted) return;
    setState(() => _loading = false);
    context.go(isAdmin ? '/admin' : '/citizen/map');
  }

  void _quickLogin(String role) {
    final isAdmin = role == 'admin';
    ref.read(currentUserProvider.notifier).state = UserProfile(
      uid: isAdmin ? 'admin-1' : 'citizen-1',
      name: isAdmin ? 'CDA Maintenance Officer' : 'Citizen Reporter',
      email: isAdmin ? 'admin@comsats.edu.pk' : 'citizen@comsats.edu.pk',
      role: role,
    );
    context.go(isAdmin ? '/admin' : '/citizen/map');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                Icon(Icons.add_road_rounded, size: 52, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 12),
                Text(
                  _isSignup ? 'Create Citizen Account' : 'Pithole Road Intelligence',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                SoftCard(
                  child: Column(
                    children: [
                      if (_isSignup) ...[
                        SoftTextField(
                          controller: _nameCtrl,
                          label: 'Full Name',
                          prefixIcon: Icons.person_outline,
                          validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your name' : null,
                        ),
                        const SizedBox(height: 14),
                      ],
                      SoftTextField(
                        controller: _emailCtrl,
                        label: 'Email Address',
                        keyboardType: TextInputType.emailAddress,
                        prefixIcon: Icons.email_outlined,
                        validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
                      ),
                      const SizedBox(height: 14),
                      SoftTextField(
                        controller: _passCtrl,
                        label: 'Password',
                        obscureText: true,
                        prefixIcon: Icons.lock_outline,
                        validator: (v) => (v == null || v.length < 8) ? 'Password must be at least 8 characters' : null,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ],
                      const SizedBox(height: 18),
                      SoftButton(
                        label: _isSignup ? 'Sign Up' : 'Sign In',
                        isLoading: _loading,
                        onPressed: () => _submit(role: 'citizen'),
                      ),
                      const SizedBox(height: 10),
                      SoftButton(
                        label: 'Continue with Google',
                        secondary: true,
                        icon: Icons.g_mobiledata_rounded,
                        onPressed: () => _quickLogin('citizen'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _quickLogin('citizen'),
                        icon: const Icon(Icons.person_rounded, size: 18),
                        label: const Text('Citizen Demo'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _quickLogin('admin'),
                        icon: const Icon(Icons.admin_panel_settings_rounded, size: 18),
                        label: const Text('Admin Demo'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => setState(() => _isSignup = !_isSignup),
                  child: Text(_isSignup ? 'Already have an account? Sign In' : 'New citizen? Create Account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
