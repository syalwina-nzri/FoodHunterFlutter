import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/uitm_email.dart';
import '../core/app_theme.dart';
import '../services/firestore_service.dart';
import '../widgets/common.dart';
import 'main_shell.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _studentId = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _agree = false;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_name, _studentId, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v, String msg) =>
      (v == null || v.trim().isEmpty) ? msg : null;

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agree) {
      showSnack(context, 'Please agree to the Terms of Service and Privacy Policy');
      return;
    }
    if (!isUitmEmail(_email.text)) {
      showSnack(context, uitmEmailMessage);
      return;
    }
    setState(() => _loading = true);
    final name = _name.text.trim();
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text.trim(),
      );
      final user = cred.user!;
      await user.updateDisplayName(name);
      try {
        await FirestoreService.instance
            .createUserDoc(user, name, _studentId.text.trim());
        if (mounted) showSnack(context, 'Registration successful! Welcome $name');
      } catch (_) {
        if (mounted) {
          showSnack(context,
              'Account created but profile data not saved. Please try again later.');
        }
      }
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MainShell()), (_) => false);
    } on FirebaseAuthException catch (e) {
      if (mounted) showSnack(context, 'Registration failed: ${e.message}', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Join the Food Hunter community',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const FieldLabel('FULL NAME'),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Ahmad Faris'),
                validator: (v) => _required(v, 'Full name is required'),
              ),
              const FieldLabel('STUDENT ID'),
              TextFormField(
                controller: _studentId,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: '2024123456'),
                validator: (v) => _required(v, 'Student ID is required'),
              ),
              const FieldLabel('EMAIL'),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration:
                    const InputDecoration(hintText: 'student@student.uitm.edu.my'),
                validator: (v) => _required(v, 'Email is required'),
              ),
              const FieldLabel('PASSWORD'),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                decoration: InputDecoration(
                  hintText: 'At least 8 characters',
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Password is required';
                  if (v.trim().length < 8) return 'Password must be at least 8 characters';
                  return null;
                },
              ),
              const FieldLabel('CONFIRM PASSWORD'),
              TextFormField(
                controller: _confirm,
                obscureText: _obscure,
                decoration: const InputDecoration(hintText: 'Repeat password'),
                validator: (v) =>
                    v?.trim() != _password.text.trim() ? 'Passwords do not match' : null,
              ),
              const SizedBox(height: 12),
              Row(children: [
                Checkbox(
                    value: _agree,
                    activeColor: AppColors.primary,
                    onChanged: (v) => setState(() => _agree = v ?? false)),
                const Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: 'I agree to the '),
                    TextSpan(
                        text: 'Terms of Service',
                        style: TextStyle(
                            color: AppColors.primary, fontWeight: FontWeight.w600)),
                    TextSpan(text: ' and '),
                    TextSpan(
                        text: 'Privacy Policy',
                        style: TextStyle(
                            color: AppColors.primary, fontWeight: FontWeight.w600)),
                  ])),
                ),
              ]),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loading ? null : _register,
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : const Text('Create Account'),
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Already have an account? Login'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
