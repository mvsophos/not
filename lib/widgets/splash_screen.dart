import 'package:flutter/material.dart';

/// Стартовый экран приложения.
///
/// Показывается, пока инициализируются сервисы. Вместо цветной
/// заглушки — изображение птицы на весь экран (то же, что и в
/// нативной заставке Android).
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  static const String imagePath = 'assets/icons/splash_icon.png';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SizedBox.expand(
        child: Image.asset(
          imagePath,
          fit: BoxFit.cover,
          alignment: Alignment.center,
        ),
      ),
    );
  }
}
