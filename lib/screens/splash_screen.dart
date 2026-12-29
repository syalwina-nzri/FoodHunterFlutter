import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/location_service.dart';
import 'login_screen.dart';
import 'main_shell.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    // Ask for location permission up-front (falls back to UiTM if denied)
    // and keep the splash visible for at least 2 seconds.
    await Future.wait([
      LocationService.instance.getCurrent(),
      Future.delayed(const Duration(seconds: 2)),
    ]);
    if (!mounted) return;
    final loggedIn = FirebaseAuth.instance.currentUser != null;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => loggedIn ? const MainShell() : const LoginScreen(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/images/logo.png', width: 120, height: 120),
          const SizedBox(height: 24),
          const Text('Food Hunter UiTM',
              style: TextStyle(
                  fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 8),
          const Text('Discover. Share. Eat Smart.',
              style: TextStyle(fontSize: 16, color: Color(0xB3FFFFFF))),
          const SizedBox(height: 48),
          const SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(color: Colors.white),
          ),
        ]),
      ),
    );
  }
}
