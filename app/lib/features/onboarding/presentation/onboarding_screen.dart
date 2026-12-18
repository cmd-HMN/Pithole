import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/widgets/soft_widgets.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _page = 0;

  static const _slides = [
    (
      icon: Icons.camera_alt_rounded,
      image: 'assets/images/login_bg.jpg',
      title: 'Report Road Damage in < 1 Minute',
      body: 'Snap a pothole or crack photo, auto-capture GPS location, and submit to your municipal department in 4 taps.',
    ),
    (
      icon: Icons.layers_outlined,
      image: 'assets/images/profile_banner.jpg',
      title: 'AI Detection, Mask & Relative Depth',
      body: 'Our CV pipeline detects damage types (D00–D40), segments affected area %, and estimates relative depth severity.',
    ),
    (
      icon: Icons.verified_user_rounded,
      image: 'assets/images/login_bg.jpg',
      title: 'Permissions Explained Transparently',
      body: 'We request Camera (damage photo), Location (pinpointing the road), and Notifications (repair status alerts).',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final slide = _slides[_page];
    final isLast = _page == _slides.length - 1;

    final screenH = MediaQuery.sizeOf(context).height;
    final waveHeight = (screenH * 0.48).clamp(240.0, 440.0);

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Curved wave top image section matching LoginScreen
            SizedBox(
              height: waveHeight,
              child: Stack(
                children: [
                  Positioned.fill(
                    bottom: 14,
                    child: ClipPath(
                      clipper: _OnboardingWaveClipper(),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: Image.asset(
                              slide.image,
                              key: ValueKey(slide.image),
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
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
                  SafeArea(
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12, right: 16),
                        child: Material(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: _finish,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              child: Text(
                                'Skip',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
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
            ),
            // Clean solid bottom content section
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 12, 28, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(slide.icon, size: 24, color: cs.primary),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        slide.title,
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          color: cs.primary,
                          height: 1.2,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        slide.body,
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.5,
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: List.generate(
                          _slides.length,
                          (i) => AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.only(right: 6),
                            width: i == _page ? 26 : 8,
                            height: 7,
                            decoration: BoxDecoration(
                              color: i == _page ? cs.primary : cs.primary.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      SoftButton(
                        label: isLast ? 'Get Started' : 'Next',
                        onPressed: () {
                          if (!isLast) {
                            setState(() => _page++);
                          } else {
                            _finish();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _finish() {
    ref.read(onboardingDoneProvider.notifier).state = true;
    context.go('/login');
  }
}

class _OnboardingWaveClipper extends CustomClipper<Path> {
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
