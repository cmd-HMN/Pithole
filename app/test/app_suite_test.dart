import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:road_damage_app/core/models/app_models.dart';
import 'package:road_damage_app/core/state/app_providers.dart';
import 'package:road_damage_app/core/theme/app_theme.dart';
import 'package:road_damage_app/core/theme/glass_theme.dart';
import 'package:road_damage_app/core/utils/geohash.dart';
import 'package:road_damage_app/core/widgets/glass_widgets.dart';
import 'package:road_damage_app/core/widgets/soft_widgets.dart';
import 'package:road_damage_app/main.dart';

double _channelLuminance(double c) => c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _relativeLuminance(Color color) {
  return 0.2126 * _channelLuminance(color.r) +
      0.7152 * _channelLuminance(color.g) +
      0.0722 * _channelLuminance(color.b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('WCAG AA contrast ratios hold for Light and Dark Flat+Neumorphism tokens', () {
    expect(_contrastRatio(AppColors.lightInkPrimary, AppColors.lightCard), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppColors.lightInkSecondary, AppColors.lightCard), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppColors.lightOnPrimary, AppColors.lightPrimary), greaterThanOrEqualTo(4.5));

    expect(_contrastRatio(AppColors.darkInkPrimary, AppColors.darkCard), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppColors.darkInkSecondary, AppColors.darkCard), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppColors.darkOnPrimary, AppColors.darkPrimary), greaterThanOrEqualTo(4.5));
  });

  test('Pure-Dart geohash matches Python backend geohash bit-for-bit', () {
    final gh = encodeGeohash(33.6844, 73.0479, precision: 7);
    expect(gh.length, 7);
    expect(gh, 'ttgzwhp');
  });

  testWidgets('Soft-UI widgets and StateView render all states cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Column(
            children: [
              OfflineBanner(message: 'Offline mode'),
              SeverityBadge(label: 'High'),
              StatusTimeline(currentStatus: 'Assigned'),
              StatusTimeline(currentStatus: 'Rejected'),
              Expanded(
                child: StateView(
                  kind: ViewStateKind.offline,
                  title: 'No internet connection',
                  subtitle: 'Reconnect to submit report',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Offline mode'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('Assigned'), findsOneWidget);
    expect(find.text('Rejected (failed verification)'), findsOneWidget);
    expect(find.text('No internet connection'), findsOneWidget);
  });

  testWidgets('App launches onboarding and navigates to Login', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: RoadDamageApp()));
    await tester.pumpAndSettle();
    expect(find.text('Report Road Damage in < 1 Minute'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Pithole Road Intelligence'), findsOneWidget);
  });

  test('Local account auth, CNIC pending approval, and 3-strike auto-ban work', () async {
    const testAdmin = UserProfile(
      uid: 'test-admin',
      name: 'Test Officer',
      email: 'officer@example.test',
      role: 'admin',
      password: 'test-only-password',
      verificationStatus: 'approved',
    );
    final notifier = AccountsNotifier(null, const [testAdmin]);
    final (admin, adminErr) = notifier.authenticate('officer@example.test', 'test-only-password');
    expect(adminErr, isNull);
    expect(admin?.isAdmin, isTrue);

    final (citizen, regErr) = notifier.registerCitizen(
      name: 'Ali',
      email: 'ali@example.com',
      password: 'password123',
      dateOfBirth: DateTime(2000, 5, 10),
      cnicImageBytes: Uint8List.fromList([1, 2, 3]),
    );
    expect(regErr, isNull);
    expect(citizen!.isApproved, isFalse);

    await notifier.setVerification(citizen.uid, 'approved');
    expect(notifier.state.firstWhere((u) => u.uid == citizen.uid).isApproved, isTrue);

    await notifier.issueStrike(citizen.uid, 'ISB-1', 'Fake photo 1');
    await notifier.issueStrike(citizen.uid, 'ISB-2', 'Fake photo 2');
    expect(notifier.state.firstWhere((u) => u.uid == citizen.uid).isBanned, isFalse);

    final afterThird = await notifier.issueStrike(citizen.uid, 'ISB-3', 'Fake photo 3');
    expect(afterThird?.strikeCount, 3);
    expect(afterThird?.isBanned, isTrue);

    final (blocked, blockErr) = notifier.authenticate('ali@example.com', 'password123');
    expect(blocked, isNull);
    expect(blockErr, contains('suspended'));
  });

  test('Liquid Glass tokens meet WCAG AA contrast in light and dark modes', () {
    for (final g in [GlassTokens.light, GlassTokens.dark]) {
      final frosted = Color.alphaBlend(g.surfaceTint, g.ambientMid);
      final strong = Color.alphaBlend(g.surfaceStrongTint, g.ambientMid);
      expect(_contrastRatio(g.inkPrimary, g.opaqueFallback), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(g.inkSecondary, g.opaqueFallback), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(g.inkPrimary, frosted), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(g.inkSecondary, frosted), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(g.inkPrimary, strong), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(g.onAccent, g.accent), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('GlassSurface respects reduced transparency and GlassPillButton >= 44px', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                const GlassSurface(child: Text('Frosted Card')),
                GlassPillButton(label: 'Tap Me', onPressed: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    final btnSize = tester.getSize(find.byType(GlassPillButton));
    expect(btnSize.height, greaterThanOrEqualTo(44.0));

    await container.read(reduceTransparencyProvider.notifier).set(true);
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Frosted Card'), findsOneWidget);
  });
}
