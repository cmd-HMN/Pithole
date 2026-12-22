import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/models/app_models.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/widgets/fullscreen_image_viewer.dart';
import '../../../core/widgets/glass_widgets.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/soft_widgets.dart';
import '../../auth/presentation/help_center_sheet.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _picker = ImagePicker();
  Uint8List? _customCoverBytes;

  static const int _maxProfileBytes = 5 * 1024 * 1024;

  Future<void> _pickCover() async {
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
      if (file == null || !mounted) return;
      final len = await file.length();
      if (len > _maxProfileBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Cover image must be 5 MB or smaller.')),
          );
        }
        return;
      }
      final bytes = await file.readAsBytes();
      setState(() => _customCoverBytes = bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Cover photo updated')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Could not update cover photo.')),
        );
      }
    }
  }

  Future<void> _pickAvatar(UserProfile? user) async {
    if (user == null) return;
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 85);
      if (file == null || !mounted) return;
      final len = await file.length();
      if (len > _maxProfileBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(behavior: SnackBarBehavior.floating, content: Text('Profile photo must be 5 MB or smaller.')),
          );
        }
        return;
      }
      final bytes = await file.readAsBytes();
      await ref.read(accountsProvider.notifier).updateProfile(user.uid, avatarBytes: bytes);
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
      useRootNavigator: true,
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

  void _openLeaderboardSheet() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Consumer(
          builder: (context, ref, _) {
            final lbAsync = ref.watch(leaderboardProvider);
            final currentUid = ref.watch(currentUserIdProvider);
            final cs = Theme.of(context).colorScheme;
            return Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Row(
                    children: [
                      Icon(Icons.emoji_events_rounded, color: Colors.amber),
                      SizedBox(width: 8),
                      Text('Community Leaderboard', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: lbAsync.when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (_, __) => const Center(child: Text('Could not load leaderboard.')),
                    data: (entries) {
                      if (entries.isEmpty) {
                        return const Center(child: Text('No citizen points recorded yet.'));
                      }
                      return ListView.separated(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.all(16),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final e = entries[i];
                          final isMe = e.uid == currentUid;
                          return GlassListTileSurface(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: i == 0
                                      ? Colors.amber
                                      : i == 1
                                          ? Colors.blueGrey.shade300
                                          : i == 2
                                              ? Colors.brown.shade300
                                              : cs.primaryContainer,
                                  child: Text(
                                    '#${i + 1}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: i < 3 ? Colors.black87 : cs.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isMe ? '${e.name} (You)' : e.name,
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                      Text(
                                        '${e.rank}  •  ${e.reportsCount} reports (${e.resolvedCount} resolved)',
                                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${e.points} pts',
                                  style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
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
    final reduceTransparency = ref.watch(reduceTransparencyProvider);
    final allAlerts = ref.watch(appNotificationsProvider);
    final alerts = user == null ? const <AppNotification>[] : allAlerts.where((n) => n.userId == user.uid).toList();
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Profile & Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              GestureDetector(
                onTap: _pickCover,
                child: SizedBox(
                  height: 165,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _customCoverBytes != null
                          ? Image.memory(_customCoverBytes!, fit: BoxFit.cover, cacheWidth: 1200)
                          : Image.asset(
                              'assets/images/profile_banner.jpg',
                              fit: BoxFit.cover,
                              cacheWidth: 1200,
                              errorBuilder: (_, __, ___) => Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [cs.primary, cs.primaryContainer],
                                  ),
                                ),
                              ),
                            ),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.12),
                              Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.92),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 10,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.photo_camera_outlined, color: Colors.white, size: 14),
                              SizedBox(width: 5),
                              Text('Change Cover', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 12,
                bottom: -20,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GestureDetector(
                      onTap: () => _pickAvatar(user),
                      child: Stack(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Theme.of(context).scaffoldBackgroundColor,
                              shape: BoxShape.circle,
                            ),
                            child: CircleAvatar(
                              radius: 38,
                              backgroundColor: cs.primary,
                              backgroundImage: user?.avatarBytes != null ? MemoryImage(user!.avatarBytes!) : null,
                              child: user?.avatarBytes == null
                                  ? Icon(user?.isAdmin == true ? Icons.admin_panel_settings : Icons.person, color: Colors.white, size: 34)
                                  : null,
                            ),
                          ),
                          Positioned(
                            right: 2,
                            bottom: 2,
                            child: Container(
                              padding: const EdgeInsets.all(5),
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
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(user?.name ?? 'User', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                            Text(user?.email ?? '', style: const TextStyle(fontSize: 13)),
                            const SizedBox(height: 2),
                            Text(
                              user?.isAdmin == true ? 'Municipal Officer' : 'Citizen Reporter',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit Profile',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _openEditProfile(user),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 36),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 1),
                if (user != null && !user.isAdmin) ...[
                  GlassListTileSurface(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.workspace_premium_rounded, color: cs.primary),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(user.civicRank, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                    Text(
                                      user.points >= 350
                                          ? 'Top Civic Tier Reached'
                                          : '${user.nextRankThreshold - user.points} pts to ${user.nextRankName}',
                                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${user.points} pts',
                                style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: user.rankProgress.clamp(0.0, 1.0),
                            minHeight: 7,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            Chip(label: Text('+10 Report', style: TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                            Chip(label: Text('+25 Verified', style: TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                            Chip(label: Text('+40 Resolved', style: TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                            Chip(label: Text('+5 Confirm', style: TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _openLeaderboardSheet,
                            icon: const Icon(Icons.emoji_events_outlined, size: 18),
                            label: const Text('View Leaderboard'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.manage_accounts_outlined),
                    title: const Text('Account', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Verification, CNIC & account standing'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openAccountOptions(user),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.support_agent_rounded),
                    title: const Text('Help Center & Live Chat', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Chat live with municipal support or submit an appeal'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showHelpCenterSheet(context, ref, initialEmail: user.email),
                  ),
                  const Divider(height: 1),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Dark Appearance', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Switch between light and dark theme'),
                  value: mode == ThemeMode.dark,
                  onChanged: (v) => ref.read(themeModeProvider.notifier).setDark(v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Reduce Transparency', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Use opaque high-contrast surfaces instead of blur'),
                  value: reduceTransparency,
                  onChanged: (v) => ref.read(reduceTransparencyProvider.notifier).set(v),
                ),
                const Divider(height: 24),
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
                      return GlassListTileSurface(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        onTap: () {
                          ref.read(appNotificationsProvider.notifier).markRead(n.id);
                          if (n.actionRoute != null) context.push(n.actionRoute!);
                        },
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.14),
                              child: Icon(notificationIcon(n.type), color: color, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800)),
                                  Text(n.body, style: const TextStyle(fontSize: 13)),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Clear notification',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => ref.read(appNotificationsProvider.notifier).remove(n.id),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 24),
                SoftButton(
                  label: 'Sign Out',
                  secondary: true,
                  icon: Icons.logout_rounded,
                  onPressed: () async {
                    await ref.read(apiClientProvider).logoutLive();
                    await clearPersistedSession();
                    if (!context.mounted) return;
                    ref.read(currentUserIdProvider.notifier).state = null;
                    context.go('/login');
                  },
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
