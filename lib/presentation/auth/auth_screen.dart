import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'google_sign_in_button_stub.dart'
    if (dart.library.html) 'google_sign_in_button_web.dart' as google_button;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/services/supabase_service.dart';

enum _Mode { login, signup, forgot, recovery }

class AuthScreen extends StatefulWidget {
  final String initialMode;
  const AuthScreen({super.key, this.initialMode = 'login'});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _service = SupabaseService();
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  StreamSubscription<AuthState>? _subscription;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _googleSubscription;
  late _Mode _mode;
  bool _busy = false, _obscure = true, _confirmationPending = false;
  bool _googleInitialized = false;
  bool _googleReady = false;
  bool _googleInitFailed = false;
  static Future<void>? _googleInitialization;
  static bool _oneTapRequested = false;
  String? _notice;
  bool _error = false;
  static const _googleClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode == 'signup' ? _Mode.signup : _Mode.login;
    unawaited(_initializeGoogle());
    _subscription = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (!mounted) return;
      if (state.event == AuthChangeEvent.passwordRecovery) {
        setState(() { _mode = _Mode.recovery; _notice = 'Choisis ton nouveau mot de passe.'; });
      } else if (state.event == AuthChangeEvent.signedIn && _mode != _Mode.recovery) {
        context.go('/chat');
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _googleSubscription?.cancel();
    _email.dispose(); _password.dispose(); _confirm.dispose();
    super.dispose();
  }

  void _setMode(_Mode mode) => setState(() {
    _mode = mode; _notice = null; _error = false; _confirmationPending = false;
    _password.clear(); _confirm.clear();
  });

  void _show(String message, {bool error = false}) {
    if (mounted) setState(() { _notice = message; _error = error; });
  }

  Future<void> _submit() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      switch (_mode) {
        case _Mode.login:
          final response = await _service.signIn(email: _email.text, password: _password.text);
          if (response.session != null && mounted) context.go('/chat');
          break;
        case _Mode.signup:
          final response = await _service.signUp(email: _email.text, password: _password.text);
          if (!mounted) return;
          if (response.session != null) {
            context.go('/chat');
          } else {
            setState(() => _confirmationPending = true);
            _show('Compte créé. Ouvre l’e-mail de confirmation et clique sur le lien avant de te connecter.');
          }
          break;
        case _Mode.forgot:
          await _service.sendPasswordReset(_email.text);
          _show('Si un compte correspond à cette adresse, un lien de réinitialisation vient de lui être envoyé. Vérifie aussi les spams.');
          break;
        case _Mode.recovery:
          await _service.updatePassword(_password.text);
          _setMode(_Mode.login);
          _show('Mot de passe modifié avec succès. Tu peux maintenant te connecter.');
          break;
      }
    } on AuthException catch (e) {
      _show(_authError(e), error: true);
    } catch (e) {
      _show(_genericError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.resendSignupConfirmation(_email.text);
      _show('Un nouveau lien de confirmation a été envoyé. Vérifie ta boîte de réception et tes spams.');
    } on AuthException catch (e) {
      _show(_authError(e), error: true);
    } catch (e) { _show(_genericError(e), error: true); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _initializeGoogle() async {
    try {
      _googleInitialization ??= GoogleSignIn.instance.initialize(clientId: _googleClientId.isEmpty ? null : _googleClientId);
      await _googleInitialization;
      _googleInitialized = true;
      if (mounted) setState(() => _googleReady = true);
      _googleSubscription = GoogleSignIn.instance.authenticationEvents.listen(
        (event) {
          if (event is GoogleSignInAuthenticationEventSignIn) {
            unawaited(_completeGoogleSignIn(event.user.authentication.idToken));
          }
        },
        onError: (Object error) => _show(_genericError(error), error: true),
      );
      // Google One Tap is best-effort and can be suppressed by browser privacy settings.
      if (!_oneTapRequested) {
        _oneTapRequested = true;
        final restore = GoogleSignIn.instance.attemptLightweightAuthentication();
        if (restore != null) await restore;
      }
    } catch (e) {
      if (mounted) setState(() => _googleInitFailed = true);
      _show(_genericError(e), error: true);
    }
  }

  Future<void> _completeGoogleSignIn(String? token) async {
    if (token == null || token.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await _service.signInWithGoogleIdToken(token);
      if (mounted) context.go('/chat');
    } on AuthException catch (e) {
      _show(_authError(e), error: true);
    } catch (e) {
      _show(_genericError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    if (kIsWeb || _busy) return;
    setState(() => _busy = true);
    try {
      if (!_googleInitialized) {
        _googleInitialization ??= GoogleSignIn.instance.initialize(clientId: _googleClientId.isEmpty ? null : _googleClientId);
        await _googleInitialization;
        _googleInitialized = true;
      }
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw AuthException('Cette plateforme ne prend pas en charge le sélecteur Google personnalisé.');
      }
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) throw AuthException('Google n’a pas retourné de jeton.');
      await _service.signInWithGoogleIdToken(token);
      if (mounted) context.go('/chat');
    } on AuthException catch (e) {
      _show(_authError(e), error: true);
    } catch (e) {
      _show(_genericError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  String _authError(AuthException e) {
    final s = '${e.code ?? ''} ${e.message}'.toLowerCase();
    if (s.contains('invalid_login_credentials') || s.contains('invalid_credentials')) return 'Adresse e-mail ou mot de passe incorrect.';
    if (s.contains('email_not_confirmed')) return 'Adresse non confirmée. Ouvre l’e-mail de validation ou demande un nouvel envoi.';
    if (s.contains('user_already_exists')) return 'Un compte existe déjà avec cette adresse. Connecte-toi.';
    if (s.contains('weak_password')) return 'Mot de passe trop faible : utilise au moins 8 caractères.';
    if (s.contains('rate_limit') || s.contains('too many requests')) return 'Trop de tentatives. Patiente quelques minutes.';
    if (s.contains('signup_disabled')) return 'Les inscriptions sont temporairement désactivées.';
    if (s.contains('network') || s.contains('socket') || s.contains('connection')) return 'Connexion impossible. Vérifie ton réseau.';
    return e.message.isNotEmpty ? e.message : 'Erreur d’authentification. Réessaie.';
  }

  String _genericError(Object e) {
    final s = e.toString().toLowerCase();
    if (s.contains('popup') || s.contains('cancel')) return 'Fenêtre Google fermée ou bloquée. Autorise les pop-ups puis réessaie.';
    if (s.contains('network') || s.contains('socket') || s.contains('connection')) return 'Connexion impossible. Vérifie ton réseau.';
    if (s.contains('client_id') || s.contains('client id')) return 'Google Sign-In doit être configuré avec GOOGLE_WEB_CLIENT_ID.';
    return 'Une erreur inattendue est survenue. Réessaie dans un instant.';
  }

  String get _title => switch (_mode) {
    _Mode.login => 'Content de te revoir',
    _Mode.signup => 'Créer ton compte',
    _Mode.forgot => 'Mot de passe oublié ?',
    _Mode.recovery => 'Nouveau mot de passe',
  };
  String get _subtitle => switch (_mode) {
    _Mode.login => 'Connecte-toi pour retrouver tes conversations.',
    _Mode.signup => 'Crée ton espace ExaLab en quelques instants.',
    _Mode.forgot => 'Nous t’enverrons un lien sécurisé par e-mail.',
    _Mode.recovery => 'Choisis un mot de passe robuste.',
  };

  @override
  Widget build(BuildContext context) {
    final needsPassword = _mode != _Mode.forgot;
    final showGoogle = _mode == _Mode.login || _mode == _Mode.signup;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF8),
      body: Stack(fit: StackFit.expand, children: [
        const Positioned(left: -100, bottom: -140, child: _Glow(size: 360, color: Color(0x6635A85A))),
        const Positioned(right: -100, bottom: -100, child: _Glow(size: 340, color: Color(0x66F59A23))),
        const Positioned(left: 170, bottom: -230, child: _Glow(size: 420, color: Color(0x4435A85A))),
        SafeArea(child: Center(child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              padding: const EdgeInsets.fromLTRB(30, 32, 30, 28),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .93),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white),
                boxShadow: const [BoxShadow(color: Color(0x120F2416), blurRadius: 36, offset: Offset(0, 16))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Icon(Icons.functions_rounded, size: 36, color: Color(0xFF25834A)),
                const SizedBox(height: 14),
                Text(_title, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700, color: Color(0xFF17251B))),
                const SizedBox(height: 8),
                Text(_subtitle, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, height: 1.45, color: Color(0xFF69756C))),
                const SizedBox(height: 22),
                if (_notice != null) ...[
                  Container(padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: _error ? const Color(0xFFFFF1F0) : const Color(0xFFEAF7EE), borderRadius: BorderRadius.circular(12)),
                    child: Text(_notice!, style: TextStyle(fontSize: 13, height: 1.4, color: _error ? const Color(0xFFB42318) : const Color(0xFF216B3B)))),
                  const SizedBox(height: 14),
                ],
                if (_confirmationPending) ...[
                  OutlinedButton.icon(onPressed: _busy ? null : _resend, icon: const Icon(Icons.mark_email_unread_outlined), label: const Text('Renvoyer l’e-mail de confirmation')),
                  TextButton(onPressed: () => _setMode(_Mode.login), child: const Text('Retour à la connexion')),
                ] else ...[
                  Form(key: _formKey, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (_mode != _Mode.recovery)
                      TextFormField(controller: _email, keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: _decoration('Adresse e-mail', Icons.mail_outline_rounded),
                        validator: (v) => _mode == _Mode.recovery ? null : (v == null || !v.contains('@') || !v.contains('.') ? 'Adresse e-mail invalide.' : null)),
                    if (needsPassword) ...[
                      if (_mode != _Mode.recovery) const SizedBox(height: 14),
                      TextFormField(controller: _password, obscureText: !_obscure,
                        autofillHints: _mode == _Mode.login ? const [AutofillHints.password] : const [AutofillHints.newPassword],
                        decoration: _decoration('Mot de passe', Icons.lock_outline_rounded).copyWith(
                          suffixIcon: IconButton(onPressed: () => setState(() => _obscure = !_obscure),
                            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
                        validator: (v) => v == null || v.length < 8 ? '8 caractères minimum.' : null),
                    ],
                    if (_mode == _Mode.signup || _mode == _Mode.recovery) ...[
                      const SizedBox(height: 14),
                      TextFormField(controller: _confirm, obscureText: !_obscure,
                        decoration: _decoration('Confirmer le mot de passe', Icons.lock_reset_rounded),
                        validator: (v) => v != _password.text ? 'Les mots de passe ne correspondent pas.' : null),
                    ],
                    if (_mode == _Mode.login) Align(alignment: Alignment.centerRight,
                      child: TextButton(onPressed: () => _setMode(_Mode.forgot), child: const Text('Mot de passe oublié ?'))),
                    const SizedBox(height: 10),
                    SizedBox(height: 50, child: FilledButton(
                      onPressed: _busy ? null : _submit,
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25834A), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
                      child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(switch (_mode) { _Mode.login => 'Se connecter', _Mode.signup => 'Créer mon compte', _Mode.forgot => 'Envoyer le lien', _Mode.recovery => 'Mettre à jour' }),
                    )),
                  ])),
                  if (showGoogle) ...[
                    const SizedBox(height: 18),
                    const Row(children: [Expanded(child: Divider()), Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('ou', style: TextStyle(color: Color(0xFF8A948C)))), Expanded(child: Divider())]),
                    const SizedBox(height: 18),
                    if (kIsWeb)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: SizedBox(
                          height: 48,
                          child: _googleReady
                              ? google_button.renderGoogleSignInButton()
                              : _googleInitFailed
                                  ? const Center(child: Text('Connexion Google indisponible', style: TextStyle(color: Color(0xFF69756C))))
                                  : const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                        ),
                      )
                    else
                      OutlinedButton(
                      onPressed: _busy ? null : _google,
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), side: const BorderSide(color: Color(0xFFDDE3DE)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
                      child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('G', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Color(0xFF4285F4))),
                        SizedBox(width: 10), Text('Continuer avec Google', style: TextStyle(color: Color(0xFF26332A), fontWeight: FontWeight.w600)),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(_mode == _Mode.login ? 'Pas encore de compte ? ' : 'Tu as déjà un compte ?',
                        style: const TextStyle(color: Color(0xFF68746B), fontSize: 13)),
                      GestureDetector(onTap: () => _setMode(_mode == _Mode.login ? _Mode.signup : _Mode.login),
                        child: Text(_mode == _Mode.login ? 'Créer un compte' : 'Se connecter',
                          style: const TextStyle(color: Color(0xFF25834A), fontWeight: FontWeight.w700, fontSize: 13))),
                    ]),
                  ] else if (_mode == _Mode.forgot)
                    TextButton(onPressed: () => _setMode(_Mode.login), child: const Text('Retour à la connexion')),
                ],
              ]),
            ),
          ),
        ))),
      ]),
    );
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label, prefixIcon: Icon(icon, size: 19), filled: true, fillColor: const Color(0xFFF7F9F7),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE4EAE5))),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE4EAE5))),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFF25834A), width: 1.4)),
  );
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;
  const _Glow({required this.size, required this.color});
  @override
  Widget build(BuildContext context) => ImageFiltered(
    imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
    child: Transform.rotate(angle: -.35, child: Container(width: size, height: size,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * .25)))),
  );
}
