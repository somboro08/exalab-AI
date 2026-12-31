import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/auth_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Future<void> choose(String title, List<String> options, String selected, ValueChanged<String> save) async {
      await showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (sheet) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(16), child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
        ...options.map((v) => ListTile(title: Text(v), trailing: v == selected ? const Icon(Icons.check_rounded, color: Colors.deepPurple) : null, onTap: () { save(v); Navigator.pop(sheet); })),
        const SizedBox(height: 12),
      ])));
    }
    Widget row(IconData icon, String title, String value, VoidCallback tap) => ListTile(leading: Icon(icon, color: muted), title: Text(title), subtitle: value.isEmpty ? null : Text(value, style: TextStyle(color: muted, fontSize: 12)), trailing: Icon(Icons.chevron_right_rounded, color: muted), onTap: tap);
    Widget section(String title, List<Widget> children) => Padding(padding: const EdgeInsets.only(bottom: 22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(5, 0, 5, 8), child: Text(title.toUpperCase(), style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1))),
      Container(decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(18)), child: Column(children: children)),
    ]));
    final appearance = settings.themeMode == ThemeMode.dark ? 'Sombre' : settings.themeMode == ThemeMode.light ? 'Lumière' : 'Système';
    return Scaffold(backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111214) : const Color(0xFFF5F5F7),
      appBar: AppBar(title: const Text('Paramètres'), centerTitle: true, leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop())),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 32), children: [
        section('Profil', [row(Icons.person_outline_rounded, 'Paramètres du compte', 'Profil et session', () => context.push('/settings/account')), row(Icons.database_outlined, 'Contrôles des données', 'Historique et confidentialité', () => context.push('/settings/data'))]),
        section('App', [
          row(Icons.language_rounded, 'Langue', settings.language, () => choose('Langue de l’application', ['Français','English','Español','Português'], settings.language, (v) => ref.read(appSettingsProvider.notifier).setLanguage(v))),
          row(Icons.dark_mode_outlined, 'Apparence', appearance, () => choose('Apparence', ['Lumière','Sombre','Système'], appearance, (v) => ref.read(appSettingsProvider.notifier).setTheme(v == 'Sombre' ? ThemeMode.dark : v == 'Lumière' ? ThemeMode.light : ThemeMode.system))),
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Taille de la police'), Slider(value: settings.fontScale, min: .85, max: 1.25, divisions: 4, onChanged: (v) => ref.read(appSettingsProvider.notifier).setFontScale(v))])),
          row(Icons.auto_awesome_outlined, 'Personnalisation', 'Préférences visuelles', () => context.push('/settings/customize')),
        ]),
        section('Audio', [
          row(Icons.mic_none_rounded, 'Langue principale', 'Utiliser la langue de l’application', () => choose('Langue de saisie vocale', ['Langue de l’application','Français','English'], 'Langue de l’application', (_) {})),
          row(Icons.volume_up_outlined, 'Voix', 'Voix de synthèse', () => choose('Voix', ['Française — Féminine','Française — Masculine','Anglaise'], 'Française — Féminine', (_) {})),
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('Sélectionnez la langue principale que vous utilisez pour la saisie vocale afin d’obtenir de meilleurs résultats de reconnaissance.', style: TextStyle(color: muted, fontSize: 12, height: 1.45))),
        ]),
        section('À propos', [
          row(Icons.info_outline_rounded, 'Vérifier les mises à jour', 'Version 2.10.4 (310)', () => showDialog(context: context, builder: (d) => AlertDialog(title: const Text('ExaLab est à jour'), content: const Text('Vous utilisez la version 2.10.4 (310).'), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('OK'))]))),
          row(Icons.description_outlined, 'Contrat de service', '', () => context.push('/settings/legal')),
        ]),
        section('Assistance', [row(Icons.help_outline_rounded, 'Aide et commentaires', 'FAQ et assistance', () => context.push('/settings/help'))]),
      ]));
  }
}

class SettingsDetailScreen extends StatelessWidget {
  final String title; final String description;
  const SettingsDetailScreen({super.key, required this.title, required this.description});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title), centerTitle: true, leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop())), body: Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(description, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge))));
}

class AccountSettingsScreen extends ConsumerWidget {
  const AccountSettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return Scaffold(appBar: AppBar(title: const Text('Paramètres du compte'), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())), body: ListView(padding: const EdgeInsets.all(20), children: [
      CircleAvatar(radius: 34, child: Text(user?.email?.isNotEmpty == true ? user!.email![0].toUpperCase() : 'E')),
      const SizedBox(height: 20),
      TextFormField(initialValue: user?.userMetadata?['full_name']?.toString() ?? '', decoration: const InputDecoration(labelText: 'Nom'), enabled: false),
      const SizedBox(height: 12),
      ListTile(title: const Text('Adresse e-mail'), subtitle: Text(user?.email ?? 'Non connecté')),
      const SizedBox(height: 20),
      FilledButton.tonal(onPressed: () async { await Supabase.instance.client.auth.signOut(); if (context.mounted) context.go('/auth'); }, child: const Text('Se déconnecter')),
    ]));
  }
}
