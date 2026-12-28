// ============================================================
// presentation/auth/auth_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../data/services/supabase_service.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool _isLogin = true;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  Future<void> _submit(BuildContext context) async {
    final email = _emailCtrl.text.trim();
    final password = _passCtrl.text.trim();

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez remplir tous les champs')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final service = SupabaseService();
      debugPrint('Attempting auth: email=$email, isLogin=$_isLogin');
      
      if (_isLogin) {
        await service.signIn(email: email, password: password);
        debugPrint('Sign in successful');
      } else {
        await service.signUp(email: email, password: password);
        debugPrint('Sign up successful');
      }

      if (mounted) {
        final user = service.currentUser;
        debugPrint('Current user after auth: ${user?.id}');
        
        if (user != null) {
          debugPrint('Fetching profile for user: ${user.id}');
          final profile = await service.getProfile(user.id);
          debugPrint('Profile data: $profile');
          
          if (mounted) {
            if (profile == null || !(profile['onboarding_complete'] ?? false)) {
              debugPrint('Onboarding incomplete or profile missing, navigating to role-select');
              context.go('/role-select');
            } else {
              final role = profile['role'];
              debugPrint('Onboarding complete, navigating to home for role: $role');
              context.go(role == 'teacher' ? '/teacher' : '/student');
            }
          }
        }
      }
    } catch (e) {
      debugPrint('AUTH ERROR: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: size.height - 100),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 32),

                // Logo
                Row(children: [
                  Container(
                    width: 52, height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Center(
                      child: Image(
                        image: AssetImage('assets/icons/logo.png'),
                        width: 32,
                        height: 32,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ExaLab', style: theme.textTheme.displayMedium?.copyWith(
                      color: AppColors.primary,
                    )),
                    Text('Mentor IA pour le Bénin', style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    )),
                  ]),
                ]).animate().fadeIn(delay: 100.ms),

                const SizedBox(height: 48),

                Text(
                  _isLogin ? 'Connexion' : 'Créer un compte',
                  style: theme.textTheme.displayMedium,
                ).animate().fadeIn(delay: 200.ms),
                const SizedBox(height: 8),
                Text(
                  _isLogin
                      ? 'Accède à ton mentor IA personnalisé'
                      : 'Rejoins la communauté ExaLab',
                  style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
                ).animate().fadeIn(delay: 300.ms),

                const SizedBox(height: 32),

                // Email field
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Adresse e-mail',
                    prefixIcon: Icon(Icons.email_outlined, color: AppColors.primaryMid, size: 20),
                  ),
                ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.1),
                const SizedBox(height: 16),

                // Password field
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: 'Mot de passe',
                    prefixIcon: const Icon(Icons.lock_outline, color: AppColors.primaryMid, size: 20),
                    suffixIcon: IconButton(
                      icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          color: AppColors.grey400, size: 20),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ).animate().fadeIn(delay: 450.ms).slideY(begin: 0.1),

                if (_isLogin) ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {},
                      child: const Text('Mot de passe oublié ?'),
                    ),
                  ),
                ] else
                  const SizedBox(height: 24),

                // Submit button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _loading ? null : () => _submit(context),
                    child: _loading
                        ? const SizedBox(
                            width: 20, height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation(Colors.white)),
                          )
                        : Text(_isLogin ? 'Se connecter' : 'S\'inscrire'),
                  ),
                ).animate().fadeIn(delay: 500.ms),

                const SizedBox(height: 24),

                // Toggle login/register
                Center(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(
                      _isLogin ? 'Pas encore de compte ?' : 'Déjà un compte ?',
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _isLogin = !_isLogin),
                      child: Text(_isLogin ? 'S\'inscrire' : 'Se connecter'),
                    ),
                  ]),
                ).animate().fadeIn(delay: 600.ms),

                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
