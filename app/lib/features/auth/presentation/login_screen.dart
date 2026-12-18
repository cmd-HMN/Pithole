import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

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
  final _picker = ImagePicker();

  bool _isSignup = false;
  bool _loading = false;
  DateTime? _dob;
  Uint8List? _cnicBytes;
  String? _cnicName;
  String? _error;
  Alignment _bgAlignment = Alignment.center;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 20, now.month, now.day),
      firstDate: DateTime(1930),
      lastDate: DateTime(now.year - 13, now.month, now.day),
    );
    if (picked != null && mounted) {
      setState(() => _dob = picked);
    }
  }

  Future<void> _pickCnic() async {
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 85);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _cnicBytes = bytes;
        _cnicName = file.name;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not open image picker.');
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;

    final accounts = ref.read(accountsProvider.notifier);

    if (_isSignup) {
      if (_dob == null) {
        setState(() {
          _loading = false;
          _error = 'Please select your date of birth.';
        });
        return;
      }
      if (_cnicBytes == null) {
        setState(() {
          _loading = false;
          _error = 'Please upload your CNIC photo for verification.';
        });
        return;
      }
      final (user, err) = accounts.registerCitizen(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
        dateOfBirth: _dob!,
        cnicImageBytes: _cnicBytes!,
      );
      if (err != null || user == null) {
        setState(() {
          _loading = false;
          _error = err ?? 'Could not create account.';
        });
        return;
      }
      ref.read(currentUserIdProvider.notifier).state = user.uid;
      ref.read(appNotificationsProvider.notifier).push(
            userId: 'admin-default',
            title: 'New CNIC Verification Request',
            body: '${user.name} (${user.email}) uploaded CNIC and DOB for approval.',
            type: 'new_signup',
            requiresPopup: true,
            actionRoute: '/admin/users',
            actionLabel: 'Review CNIC',
          );
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Account created. Waiting for admin CNIC approval to submit reports.'),
        ),
      );
      context.go('/citizen/map');
      return;
    }

    var (user, err) = accounts.authenticate(_emailCtrl.text.trim(), _passCtrl.text);
    if (user == null) {
      await accounts.syncFromBackend();
      if (!mounted) return;
      final retry = accounts.authenticate(_emailCtrl.text.trim(), _passCtrl.text);
      user = retry.$1;
      err = retry.$2;
    }
    if (err != null || user == null) {
      setState(() {
        _loading = false;
        _error = err ?? 'Sign in failed.';
      });
      return;
    }
    ref.read(currentUserIdProvider.notifier).state = user.uid;
    setState(() => _loading = false);
    context.go(user.isAdmin ? '/admin' : '/citizen/map');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dobLabel = _dob == null
        ? 'Select Date of Birth'
        : '${_dob!.year}-${_dob!.month.toString().padLeft(2, '0')}-${_dob!.day.toString().padLeft(2, '0')}';

    return Scaffold(
      body: MouseRegion(
        onHover: (event) {
          final size = MediaQuery.sizeOf(context);
          if (size.width <= 0 || size.height <= 0) return;
          final dx = ((event.position.dx / size.width) - 0.5) * 0.18;
          final dy = ((event.position.dy / size.height) - 0.5) * 0.18;
          setState(() => _bgAlignment = Alignment(dx.clamp(-0.2, 0.2), dy.clamp(-0.2, 0.2)));
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: Image.asset(
                'assets/images/login_bg.jpg',
                fit: BoxFit.cover,
                alignment: _bgAlignment,
              ),
            ),
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.74),
                      Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.90),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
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
                          Center(
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: cs.secondaryContainer,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.add_road_rounded, size: 34, color: cs.primary),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _isSignup ? 'Create Citizen Account' : 'Pithole Road Intelligence',
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _isSignup
                                ? 'Upload your CNIC and date of birth to get verified.'
                                : 'Sign in with your email and password.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color),
                          ),
                          const SizedBox(height: 28),
                          if (_isSignup) ...[
                            SoftTextField(
                              controller: _nameCtrl,
                              label: 'Full Name',
                              prefixIcon: Icons.person_outline,
                              validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your full name' : null,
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
                          if (_isSignup) ...[
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: _pickDob,
                              style: OutlinedButton.styleFrom(
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.cake_outlined, size: 20),
                              label: Text(dobLabel),
                            ),
                            const SizedBox(height: 14),
                            if (_cnicBytes != null) ...[
                              Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.memory(_cnicBytes!, height: 140, width: double.infinity, fit: BoxFit.cover),
                                  ),
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: Material(
                                      color: Colors.black54,
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: () => setState(() {
                                          _cnicBytes = null;
                                          _cnicName = null;
                                        }),
                                        child: const Padding(
                                          padding: EdgeInsets.all(6),
                                          child: Icon(Icons.close, color: Colors.white, size: 18),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_cnicName != null) ...[
                                const SizedBox(height: 4),
                                Text('CNIC: $_cnicName', style: const TextStyle(fontSize: 12)),
                              ],
                            ] else
                              OutlinedButton.icon(
                                onPressed: _pickCnic,
                                style: OutlinedButton.styleFrom(
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(Icons.badge_outlined, size: 20),
                                label: const Text('Upload CNIC Photo (Required for Approval)'),
                              ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(_error!, style: TextStyle(color: cs.error, fontSize: 13, fontWeight: FontWeight.w600)),
                          ],
                          const SizedBox(height: 24),
                          SoftButton(
                            label: _isSignup ? 'Create Account' : 'Sign In',
                            isLoading: _loading,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () => setState(() {
                              _isSignup = !_isSignup;
                              _error = null;
                            }),
                            child: Text(_isSignup ? 'Already have an account? Sign In' : 'New citizen? Create an account'),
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
}
