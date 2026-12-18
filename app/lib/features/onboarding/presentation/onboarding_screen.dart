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
      title: 'Report Road Damage in < 1 Minute',
      body: 'Snap a pothole or crack photo, auto-capture GPS location, and submit to your municipal department in 4 taps.',
    ),
    (
      icon: Icons.auto_awesome_rounded,
      title: 'AI Detection, Mask & Relative Depth',
      body: 'Our CV pipeline detects damage types (D00–D40), segments affected area %, and estimates relative depth severity.',
    ),
    (
      icon: Icons.verified_user_rounded,
      title: 'Permissions Explained Transparently',
      body: 'We request Camera (damage photo), Location (pinpointing the road), and Notifications (repair status alerts).',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_page];
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/images/login_bg.jpg', fit: BoxFit.cover),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.45),
                  Colors.black.withValues(alpha: 0.82),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      onPressed: _finish,
                      child: const Text('Skip'),
                    ),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      children: [
                        Icon(slide.icon, size: 68, color: Colors.white),
                        const SizedBox(height: 24),
                        Text(
                          slide.title,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          slide.body,
                          textAlign: TextAlign.center,
                          style: TextStyle(height: 1.5, color: Colors.white.withValues(alpha: 0.88)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _slides.length,
                      (i) => Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == _page ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _page ? Colors.white : Colors.white38,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  SoftButton(
                    label: _page == _slides.length - 1 ? 'Get Started' : 'Next',
                    onPressed: () {
                      if (_page < _slides.length - 1) {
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
        ],
      ),
    );
  }

  void _finish() {
    ref.read(onboardingDoneProvider.notifier).state = true;
    context.go('/login');
  }
}
