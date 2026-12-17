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
  String _selectedRole = 'citizen';
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final email = _emailCtrl.text.trim();
    final isAdmin = _selectedRole == 'admin' || email.toLowerCase().startsWith('admin@');
    final displayName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : email.split('@').first;

    ref.read(currentUserProvider.notifier).state = UserProfile(
      uid: isAdmin ? 'admin-1' : 'citizen-1',
      name: displayName,
      email: email,
      role: isAdmin ? 'admin' : 'citizen',
    );
    if (!mounted) return;
    setState(() => _loading = false);
    context.go(isAdmin ? '/admin' : '/citizen/map');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: cs.secondaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.add_road_rounded, size: 34, color: cs.primary),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _isSignup ? 'Create Account' : 'Pithole Road Intelligence',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isSignup
                          ? 'Report road damage and track municipal repairs.'
                          : 'Sign in to report damage or manage maintenance priorities.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color),
                    ),
                    const SizedBox(height: 24),
                    SoftCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(value: 'citizen', icon: Icon(Icons.person_outline, size: 18), label: Text('Citizen')),
                              ButtonSegment(value: 'admin', icon: Icon(Icons.admin_panel_settings_outlined, size: 18), label: Text('Admin')),
                            ],
                            selected: {_selectedRole},
                            onSelectionChanged: (s) => setState(() => _selectedRole = s.first),
                          ),
                          const SizedBox(height: 16),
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
                            Text(_error!, style: TextStyle(color: cs.error, fontSize: 13)),
                          ],
                          const SizedBox(height: 20),
                          SoftButton(
                            label: _isSignup ? 'Create Account' : 'Sign In',
                            isLoading: _loading,
                            onPressed: _submit,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => setState(() => _isSignup = !_isSignup),
                      child: Text(_isSignup ? 'Already have an account? Sign In' : 'New here? Create an account'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
