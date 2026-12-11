import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:buddy_system/config/app_config.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.nextScreen});

  final Widget nextScreen;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const Duration _splashDuration = Duration(milliseconds: 4200);

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: _splashDuration,
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _openLoginScreen();
      }
    });

    _controller.forward();
  }

  void _openLoginScreen() {
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (context, animation, secondaryAnimation) {
          return widget.nextScreen;
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 450),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColors = [
      AppColors.primary,
      AppColors.primaryDark,
      AppColors.secondary,
    ];

    final waveColors = [
      AppColors.secondary,
      AppColors.accent,
      AppColors.primaryDark,
    ];

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: SizedBox.expand(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Stack(
              fit: StackFit.expand,
              children: [
                // Background gradient
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: backgroundColors,
                    ),
                  ),
                ),

                CustomPaint(
                  painter: _FlowingWavePainter(
                    progress: _controller.value,
                    colors: waveColors,
                  ),
                ),

                Positioned(
                  top: MediaQuery.of(context).size.height * 0.27,
                  left: 0,
                  right: 0,
                  child: Opacity(
                    opacity: Curves.easeIn.transform(
                      (_controller.value * 3).clamp(0.0, 1.0),
                    ),
                    child: Transform.scale(
                      scale: 0.9 +
                          (0.1 *
                              Curves.easeOut.transform(
                                (_controller.value * 3).clamp(0.0, 1.0),
                              )),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Buddy System',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'cursive',
                              fontSize: 46,
                              fontWeight: FontWeight.w700,
                              fontStyle: FontStyle.italic,
                              letterSpacing: 1.5,
                              color: Colors.white,
                              shadows: [
                                Shadow(
                                  color: AppColors.accent.withValues(
                                    alpha: 0.7,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: 55,
                            height: 3,
                            decoration: BoxDecoration(
                              color: AppColors.accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FlowingWavePainter extends CustomPainter {
  const _FlowingWavePainter({
    required this.progress,
    required this.colors,
  });

  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    _drawWave(
      canvas,
      size,
      baseHeight: size.height * 0.70,
      amplitude: size.height * 0.075,
      phase: progress * math.pi * 2,
      color: colors[0].withValues(alpha: 0.34),
    );

    _drawWave(
      canvas,
      size,
      baseHeight: size.height * 0.80,
      amplitude: size.height * 0.065,
      phase: progress * math.pi * 2 + 1.7,
      color: colors[1].withValues(alpha: 0.42),
    );

    _drawWave(
      canvas,
      size,
      baseHeight: size.height * 0.91,
      amplitude: size.height * 0.055,
      phase: progress * math.pi * 2 + 3.2,
      color: colors[2].withValues(alpha: 0.30),
    );
  }

  void _drawWave(
    Canvas canvas,
    Size size, {
    required double baseHeight,
    required double amplitude,
    required double phase,
    required Color color,
  }) {
    final path = Path()..moveTo(0, baseHeight);

    for (double x = 0; x <= size.width; x += 4) {
      final normalizedX = x / size.width;

      final y = baseHeight +
          math.sin(normalizedX * math.pi * 2 + phase) * amplitude +
          math.sin(normalizedX * math.pi * 4 - phase * 0.55) *
              amplitude *
              0.22;

      path.lineTo(x, y);
    }

    path
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _FlowingWavePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.colors != colors;
  }
}