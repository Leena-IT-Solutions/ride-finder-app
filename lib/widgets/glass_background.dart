import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class GlassBackground extends StatelessWidget {
  final Widget child;

  const GlassBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgStart = isDark ? AppColors.darkBgGradientStart : AppColors.lightBgGradientStart;
    final bgEnd = isDark ? AppColors.darkBgGradientEnd : AppColors.lightBgGradientEnd;
    final primaryBlobColor = AppColors.accentPrimary.withOpacity(isDark ? 0.12 : 0.08);
    final secondaryBlobColor = AppColors.accentSecondary.withOpacity(isDark ? 0.08 : 0.05);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // Base Dynamic Gradient
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.0, 0.0),
                radius: 1.3,
                colors: [bgStart, bgEnd],
                stops: const [0.0, 1.0],
              ),
            ),
          ),
          
          // Indigo Glow Blob (Top Left)
          Positioned(
            top: -size.height * 0.15,
            left: -size.width * 0.2,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 90.0, sigmaY: 90.0),
              child: Container(
                width: size.width * 0.8,
                height: size.width * 0.8,
                decoration: BoxDecoration(
                  color: primaryBlobColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          
          // Purple Glow Blob (Bottom Right)
          Positioned(
            bottom: -size.height * 0.15,
            right: -size.width * 0.2,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 110.0, sigmaY: 110.0),
              child: Container(
                width: size.width * 0.9,
                height: size.width * 0.9,
                decoration: BoxDecoration(
                  color: secondaryBlobColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          
          // Foreground Content
          Positioned.fill(
            child: child,
          ),
        ],
      ),
    );
  }
}
