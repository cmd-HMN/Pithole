import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/models/app_models.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/soft_widgets.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _picker = ImagePicker();

  Future<void> _pickAvatar(UserProfile? user) async {
    if (user == null) return;
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 85);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      ref.read(accountsProvider.notifier).updateProfile(user.uid, avatarBytes: bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Profile photo updated')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Could not update profile photo.')),
        );
      }
    }
  }

  Future<void> _openEditProfile(UserProfile? user) async {
    if (user == null) return;
    final nameCtrl = TextEditingController(text: user.name);
    final emailCtrl = TextEditingController(text: user.email);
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
      ref.read(accountsProvider.notifier).updateProfile(
            user.uid,
            name: nameCtrl.text.trim().isEmpty ? user.name : nameCtrl.text.trim(),
            email: emailCtrl.text.trim().isEmpty ? user.email : emailCtrl.text.trim(),
          );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Profile updated')),
      );
    }
    nameCtrl.dispose();
    emailCtrl.dispose();
  }

  void _openAccountOptions(UserProfile user) {
    final dob = user.dateOfBirth == null
        ? 'Not set'
        : '${user.dateOfBirth!.year}-${user.dateOfBirth!.month.toString().padLeft(2, '0')}-${user.dateOfBirth!.day.toString().padLeft(2, '0')}';

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: const Text('Verification Status'),
              subtitle: Text(
                switch (user.verificationStatus) {
                  'approved' => 'Verified',
                  'rejected' => 'Rejected',
                  _ => 'Pending Admin Approval',
                },
              ),
            ),
            ListTile(
              leading: const Icon(Icons.cake_outlined),
              title: const Text('Date of Birth'),
              subtitle: Text(dob),
            ),
            if (user.cnicImageBytes != null)
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: const Text('Uploaded CNIC'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  showFullscreenImage(context, title: 'My CNIC', imageBytes: user.cnicImageBytes);
                },
              ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.gavel_outlined),
              title: const Text('Strikes'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.pop(sheetCtx);
                _openStrikesDialog(user);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _openStrikesDialog(UserProfile user) {
    final cs = Theme.of(context).colorScheme;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Account Strikes'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${user.strikeCount} / 3 strikes recorded',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: user.strikeCount >= 2 ? cs.error : null,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Submitting fake or unrelated road images results in a strike. Reaching 3 strikes suspends the account.',
                style: TextStyle(fontSize: 13),
              ),
              const Divider(height: 24),
              if (user.strikes.isEmpty)
                const Text('No strikes on your account.')
              else
                ...user.strikes.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Report ${s.reportId}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        Text(s.reason, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final mode = ref.watch(themeModeProvider);
    final allAlerts = ref.watch(appNotificationsProvider);
    final alerts = user == null ? const <AppNotification>[] : allAlerts.where((n) => n.userId == user.uid).toList();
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
                    Text(
                      user?.isAdmin == true ? 'Municipal Officer' : 'Citizen Reporter',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary),
                    ),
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
          if (user != null && !user.isAdmin) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.manage_accounts_outlined),
              title: const Text('Account', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Verification, CNIC & account standing'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openAccountOptions(user),
            ),
            const Divider(height: 24),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dark Appearance', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Switch between light and dark theme'),
            value: mode == ThemeMode.dark,
            onChanged: (v) => ref.read(themeModeProvider.notifier).state = v ? ThemeMode.dark : ThemeMode.light,
          ),
          const Divider(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Recent Notifications', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              if (user != null && alerts.isNotEmpty)
                TextButton(
                  onPressed: () => ref.read(appNotificationsProvider.notifier).clearAll(user.uid),
                  child: const Text('Clear all'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (alerts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No notifications yet'),
            )
          else
            ...alerts.map(
              (n) {
                final color = notificationColor(n.type, cs);
                return Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: color.withValues(alpha: 0.14),
                        child: Icon(notificationIcon(n.type), color: color, size: 20),
                      ),
                      title: Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800)),
                      subtitle: Text(n.body),
                      trailing: IconButton(
                        tooltip: 'Clear notification',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => ref.read(appNotificationsProvider.notifier).remove(n.id),
                      ),
                      onTap: () {
                        ref.read(appNotificationsProvider.notifier).markRead(n.id);
                        if (n.actionRoute != null) context.push(n.actionRoute!);
                      },
                    ),
                    const Divider(height: 1),
                  ],
                );
              },
            ),
          const SizedBox(height: 24),
          SoftButton(
            label: 'Sign Out',
            secondary: true,
            icon: Icons.logout_rounded,
            onPressed: () {
              ref.read(currentUserIdProvider.notifier).state = null;
              context.go('/login');
            },
          ),
        ],
      ),
    );
  }
}
