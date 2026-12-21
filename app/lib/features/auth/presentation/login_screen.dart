import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/widgets/glass_widgets.dart';
import '../../../core/widgets/soft_widgets.dart';
import 'help_center_sheet.dart';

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
  bool _obscurePass = true;
  DateTime? _dob;
  Uint8List? _cnicBytes;
  String? _cnicName;
  String? _error;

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
      final sizeBytes = await file.length();
      if (sizeBytes > 5 * 1024 * 1024) {
        if (mounted) setState(() => _error = 'CNIC photo must be 5 MB or smaller.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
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

  Future<void> _openServerUrlDialog(BuildContext context) async {
    final ctrl = TextEditingController(text: ref.read(apiBaseUrlProvider));
    String? statusMsg;
    bool okStatus = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Backend Server URL'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter your FastAPI backend URL (LAN IP, Cloudflare Tunnel, or Cloud Docker URL).',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: 'API Base URL',
                  hintText: 'https://your-server.trycloudflare.com',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (statusMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  statusMsg!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: okStatus ? Colors.green : Theme.of(ctx).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final synced = await ref.read(apiBaseUrlProvider.notifier).syncFromFirebase();
                if (synced != null) {
                  ctrl.text = synced;
                  final healthy = await ref.read(apiClientProvider).checkHealth();
                  setDlg(() {
                    okStatus = healthy;
                    statusMsg = healthy ? 'Synced from Firebase & connected!' : 'Synced $synced (server waking up).';
                  });
                } else {
                  setDlg(() {
                    okStatus = false;
                    statusMsg = 'No live URL found in Firebase app_config/server.';
                  });
                }
              },
              child: const Text('Sync Firebase'),
            ),
            TextButton(
              onPressed: () async {
                final candidate = ctrl.text.trim();
                if (!candidate.startsWith('http://') && !candidate.startsWith('https://')) {
                  setDlg(() {
                    statusMsg = 'URL must start with http:// or https://';
                    okStatus = false;
                  });
                  return;
                }
                await ref.read(apiBaseUrlProvider.notifier).setUrl(candidate);
                final healthy = await ref.read(apiClientProvider).checkHealth();
                setDlg(() {
                  okStatus = healthy;
                  statusMsg = healthy ? 'Connected! Server is healthy.' : 'Saved, but /health could not be reached.';
                });
              },
              child: const Text('Save & Test'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    ref.read(sessionRevokedNoticeProvider.notifier).state = null;
    setState(() {
      _loading = true;
      _error = null;
    });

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
      final (user, err) = await accounts.registerWithServer(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
        dateOfBirth: _dob!,
        cnicImageBytes: _cnicBytes!,
      );
      if (!mounted) return;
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

    final (user, err) = await accounts.loginWithServer(_emailCtrl.text.trim(), _passCtrl.text);
    if (!mounted) return;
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
    final revokedNotice = ref.watch(sessionRevokedNoticeProvider);
    final dobLabel = _dob == null
        ? 'Select Date of Birth'
        : '${_dob!.year}-${_dob!.month.toString().padLeft(2, '0')}-${_dob!.day.toString().padLeft(2, '0')}';

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Organic curved wave top header with crisp road photo
            Builder(
              builder: (ctx) {
                final h = MediaQuery.sizeOf(ctx).height;
                final waveH = _isSignup ? (h * 0.30).clamp(220.0, 290.0) : (h * 0.46).clamp(320.0, 440.0);
                return SizedBox(
                  height: waveH,
                  child: Stack(
                    children: [
                      ClipPath(
                        clipper: _WaveHeaderClipper(),
                        child: SizedBox(
                          height: waveH - 14,
                          width: double.infinity,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                'assets/images/login_bg.jpg',
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [cs.primary, cs.primaryContainer],
                                    ),
                                  ),
                                ),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      cs.primary.withValues(alpha: 0.28),
                                      Colors.black.withValues(alpha: 0.32),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Subtle decorative floating accents along the wave edge
                      Positioned(
                        left: 36,
                        bottom: 20,
                        child: Transform.rotate(
                          angle: 0.55,
                          child: Container(
                            width: 44,
                            height: 11,
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 92,
                        bottom: 8,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.28),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            // Frosted glass bottom login form
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: GlassSurface(
                  margin: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                  borderRadius: 26,
                  strong: true,
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _isSignup ? 'Create Account' : 'Log In',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: cs.primary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isSignup
                              ? 'Upload your CNIC and date of birth to get verified.'
                              : 'Pithole Road Intelligence',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(height: 22),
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
                          label: 'Email',
                          keyboardType: TextInputType.emailAddress,
                          prefixIcon: Icons.email_outlined,
                          validator: (v) {
                            final email = (v ?? '').trim();
                            if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                              return 'Enter a valid email address';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _passCtrl,
                          obscureText: _obscurePass,
                          validator: (v) => (v == null || v.length < 8) ? 'Password must be at least 8 characters' : null,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(_obscurePass ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                              onPressed: () => setState(() => _obscurePass = !_obscurePass),
                            ),
                            filled: true,
                            fillColor: cs.surface,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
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
                                  child: Image.memory(_cnicBytes!, height: 140, width: double.infinity, fit: BoxFit.cover, cacheWidth: 600),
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
                        if (revokedNotice != null) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: cs.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.devices_other_rounded, size: 18, color: cs.onErrorContainer),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    revokedNotice,
                                    style: TextStyle(color: cs.onErrorContainer, fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(_error!, style: TextStyle(color: cs.error, fontSize: 13, fontWeight: FontWeight.w600)),
                          if (_error!.toLowerCase().contains('suspend') || _error!.toLowerCase().contains('ban'))
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                                onPressed: () => showHelpCenterSheet(context, ref, initialEmail: _emailCtrl.text.trim()),
                                icon: const Icon(Icons.support_agent_rounded, size: 18),
                                label: const Text('Appeal Suspension in Help Center'),
                              ),
                            ),
                        ],
                        const SizedBox(height: 22),
                        SoftButton(
                          label: _isSignup ? 'Sign Up' : 'Sign In',
                          isLoading: _loading,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: TextButton(
                            onPressed: () => setState(() {
                              _isSignup = !_isSignup;
                              _error = null;
                            }),
                            child: Text(
                              _isSignup ? 'Already have an account? Sign In' : "Don't have an account? Sign Up",
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                        ),
                        Center(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 4,
                            children: [
                              TextButton.icon(
                                onPressed: () => showHelpCenterSheet(context, ref, initialEmail: _emailCtrl.text.trim()),
                                icon: const Icon(Icons.help_outline_rounded, size: 18),
                                label: const Text('Help Center'),
                              ),
                              TextButton.icon(
                                onPressed: () => _openServerUrlDialog(context),
                                icon: const Icon(Icons.dns_outlined, size: 18),
                                label: const Text('Server URL'),
                              ),
                            ],
                          ),
                        ),
                      ],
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

class _WaveHeaderClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.94)
      ..quadraticBezierTo(
        size.width * 0.50,
        size.height * 0.88,
        size.width * 0.14,
        size.height * 0.64,
      )
      ..quadraticBezierTo(
        0,
        size.height * 0.54,
        0,
        size.height * 0.34,
      )
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
