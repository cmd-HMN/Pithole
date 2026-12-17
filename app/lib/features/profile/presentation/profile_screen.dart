import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/models/app_models.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/widgets/soft_widgets.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _picker = ImagePicker();

  Future<void> _pickAvatar(UserProfile? user) async {
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 85);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      ref.read(currentUserProvider.notifier).state = UserProfile(
        uid: user?.uid ?? 'citizen-1',
        name: user?.name ?? 'User',
        email: user?.email ?? '',
        role: user?.role ?? 'citizen',
        fcmToken: user?.fcmToken,
        avatarBytes: bytes,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Profile photo updated')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Could not update profile photo.')));
      }
    }
  }

  Future<void> _openEditProfile(UserProfile? user) async {
    final nameCtrl = TextEditingController(text: user?.name ?? '');
    final emailCtrl = TextEditingController(text: user?.email ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Profile'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SoftTextField(controller: nameCtrl, label: 'Display Name', prefixIcon: Icons.person_outline),
            const SizedBox(height: 12),
            SoftTextField(controller: emailCtrl, label: 'Email', prefixIcon: Icons.email_outlined),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (saved == true && mounted) {
      ref.read(currentUserProvider.notifier).state = UserProfile(
        uid: user?.uid ?? 'citizen-1',
        name: nameCtrl.text.trim().isEmpty ? (user?.name ?? 'User') : nameCtrl.text.trim(),
        email: emailCtrl.text.trim().isEmpty ? (user?.email ?? '') : emailCtrl.text.trim(),
        role: user?.role ?? 'citizen',
        fcmToken: user?.fcmToken,
        avatarBytes: user?.avatarBytes,
      );
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Profile updated')));
    }
    nameCtrl.dispose();
    emailCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final mode = ref.watch(themeModeProvider);
    final alerts = ref.watch(notificationsProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Settings')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => _pickAvatar(user),
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: cs.primary,
                      backgroundImage: user?.avatarBytes != null ? MemoryImage(user!.avatarBytes!) : null,
                      child: user?.avatarBytes == null
                          ? Icon(user?.isAdmin == true ? Icons.admin_panel_settings : Icons.person, color: Colors.white, size: 32)
                          : null,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: cs.primary, width: 1.5),
                        ),
                        child: Icon(Icons.camera_alt_rounded, size: 14, color: cs.primary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user?.name ?? 'User', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(user?.email ?? ''),
                    const SizedBox(height: 2),
                    Text(user?.isAdmin == true ? 'Municipal Officer' : 'Citizen Reporter', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit Profile',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _openEditProfile(user),
              ),
            ],
          ),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dark Appearance', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Switch between light and dark theme'),
            value: mode == ThemeMode.dark,
            onChanged: (v) => ref.read(themeModeProvider.notifier).state = v ? ThemeMode.dark : ThemeMode.light,
          ),
          const Divider(height: 32),
          const Text('Recent Notifications', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          if (alerts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No notifications yet'),
            )
          else
            ...alerts.map(
              (msg) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Icon(Icons.notifications_active_outlined, color: cs.primary, size: 20),
                        const SizedBox(width: 12),
                        Expanded(child: Text(msg)),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                ],
              ),
            ),
          const SizedBox(height: 24),
          SoftButton(
            label: 'Sign Out',
            secondary: true,
            icon: Icons.logout_rounded,
            onPressed: () {
              ref.read(currentUserProvider.notifier).state = null;
              context.go('/login');
            },
          ),
        ],
      ),
    );
  }
}
