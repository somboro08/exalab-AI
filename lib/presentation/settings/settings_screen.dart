import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/auth_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appSettingsProvider);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Future<void> choose(String title, List<String> options, String selected, ValueChanged<String> save) async {
      final desktop = MediaQuery.sizeOf(context).width >= 1024;
      if (desktop) {
        await showDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: 340,
              child: Column(mainAxisSize: MainAxisSize.min, children: options.map((v) => ListTile(
                title: Text(v),
                trailing: v == selected ? const Icon(Icons.check_rounded, color: Colors.deepPurple) : null,
                onTap: () { save(v); Navigator.pop(dialog); },
              )).toList()),
            ),
          ),
        );
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
          ...options.map((v) => ListTile(
            title: Text(v),
            trailing: v == selected ? const Icon(Icons.check_rounded, color: Colors.deepPurple) : null,
            onTap: () { save(v); Navigator.pop(sheet); },
          )),
          const SizedBox(height: 12),
        ])),
      );
    }

    Widget row(IconData icon, String title, String value, VoidCallback tap) => ListTile(leading: Icon(icon, color: muted), title: Text(title), subtitle: value.isEmpty ? null : Text(value, style: TextStyle(color: muted, fontSize: 12)), trailing: Icon(Icons.chevron_right_rounded, color: muted), onTap: tap);
    Widget section(String title, List<Widget> children) => Padding(padding: const EdgeInsets.only(bottom: 22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(5, 0, 5, 8), child: Text(title.toUpperCase(), style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1))),
      Container(decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(18)), child: Column(children: children)),
    ]));
    final appearance = s.themeMode == ThemeMode.dark ? 'Sombre' : s.themeMode == ThemeMode.light ? 'Lumière' : 'Système';
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111214) : const Color(0xFFF5F5F7),
      appBar: AppBar(title: const Text('Paramètres'), centerTitle: true, leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop())),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 32), children: [
        section('Profil', [
          row(Icons.person_outline_rounded, 'Paramètres du compte', 'Nom, e-mail et avatar', () => context.push('/settings/account')),
          row(Icons.storage, 'Contrôles des données', 'Exporter ou supprimer l’historique', () => context.push('/settings/data')),
        ]),
        section('App', [
          row(Icons.language_rounded, 'Langue', s.language, () => choose('Langue de l’application', ['Français','English','Español','Português'], s.language, (v) => ref.read(appSettingsProvider.notifier).setLanguage(v))),
          row(Icons.dark_mode_outlined, 'Apparence', appearance, () => choose('Apparence', ['Lumière','Sombre','Système'], appearance, (v) => ref.read(appSettingsProvider.notifier).setTheme(v == 'Sombre' ? ThemeMode.dark : v == 'Lumière' ? ThemeMode.light : ThemeMode.system))),
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Taille de la police'),
            Slider(value: s.fontScale, min: .85, max: 1.25, divisions: 4, label: s.fontScale <= .9 ? 'Petite' : s.fontScale >= 1.2 ? 'Grande' : 'Moyenne', onChanged: (v) => ref.read(appSettingsProvider.notifier).setFontScale(v)),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: const [Text('Petite', style: TextStyle(fontSize: 11)), Text('Moyenne', style: TextStyle(fontSize: 11)), Text('Grande', style: TextStyle(fontSize: 11))]),
          ])),
          row(Icons.auto_awesome_outlined, 'Personnalisation', 'Couleur d’accent et identité', () => context.push('/settings/customize')),
        ]),
        section('Audio', [
          row(Icons.mic_none_rounded, 'Langue principale', s.audioLanguage, () => choose('Langue de saisie vocale', ['Langue de l’application','Français','English','Español','Português'], s.audioLanguage, (v) => ref.read(appSettingsProvider.notifier).setAudioLanguage(v))),
          row(Icons.volume_up_outlined, 'Voix', s.voice, () => choose('Voix de synthèse', ['Française — Féminine','Française — Masculine','English — Female','English — Male'], s.voice, (v) => ref.read(appSettingsProvider.notifier).setVoice(v))),
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('Sélectionnez la langue principale que vous utilisez pour la saisie vocale afin d’obtenir de meilleurs résultats de reconnaissance.', style: TextStyle(color: muted, fontSize: 12, height: 1.45))),
        ]),
        section('À propos', [
          row(Icons.info_outline_rounded, 'Vérifier les mises à jour', 'Version 2.10.4 (310)', () => showDialog(context: context, builder: (d) => AlertDialog(title: const Text('ExaLab est à jour'), content: const Text('Vous utilisez la version 2.10.4 (310).'), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('OK'))]))),
          row(Icons.description_outlined, 'Contrat de service', '', () => context.push('/settings/legal')),
        ]),
        section('Assistance', [row(Icons.help_outline_rounded, 'Aide et commentaires', 'FAQ et assistance', () => context.push('/settings/help'))]),
      ]),
    );
  }
}

class SettingsDetailScreen extends StatelessWidget {
  final String title; final String description;
  const SettingsDetailScreen({super.key, required this.title, required this.description});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title), centerTitle: true, leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop())), body: Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(description, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge))));
}

class AccountSettingsScreen extends ConsumerStatefulWidget {
  const AccountSettingsScreen({super.key});
  @override
  ConsumerState<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}
class _AccountSettingsScreenState extends ConsumerState<AccountSettingsScreen> {
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _avatar;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    final user = Supabase.instance.client.auth.currentUser;
    _name = TextEditingController(text: user?.userMetadata?['full_name']?.toString() ?? user?.userMetadata?['name']?.toString() ?? '');
    _email = TextEditingController(text: user?.email ?? '');
    _avatar = TextEditingController(text: user?.userMetadata?['avatar_url']?.toString() ?? '');
  }
  @override
  void dispose() { _name.dispose(); _email.dispose(); _avatar.dispose(); super.dispose(); }
  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await Supabase.instance.client.auth.updateUser(UserAttributes(
        email: _email.text.trim() == Supabase.instance.client.auth.currentUser?.email ? null : _email.text.trim(),
        data: {'full_name': _name.text.trim(), 'avatar_url': _avatar.text.trim()},
      ));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profil mis à jour. Une confirmation peut être requise pour le nouvel e-mail.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Impossible de mettre à jour le profil : $e')));
    } finally { if (mounted) setState(() => _saving = false); }
  }
  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    return Scaffold(appBar: AppBar(title: const Text('Paramètres du compte'), centerTitle: true, leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Center(child: CircleAvatar(radius: 38, backgroundImage: _avatar.text.startsWith('http') ? NetworkImage(_avatar.text) : null, child: !_avatar.text.startsWith('http') ? Text(_name.text.isNotEmpty ? _name.text[0].toUpperCase() : (user?.email?.isNotEmpty == true ? user!.email![0].toUpperCase() : 'E'), style: const TextStyle(fontSize: 24)) : null)),
        const SizedBox(height: 20),
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom complet')),
        const SizedBox(height: 12),
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Adresse e-mail')),
        const SizedBox(height: 12),
        TextField(controller: _avatar, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'URL de l’avatar', hintText: 'https://…')),
        const SizedBox(height: 20),
        FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Enregistrer les modifications')),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: () async { await Supabase.instance.client.auth.signOut(); if (mounted) context.go('/auth'); }, icon: const Icon(Icons.logout), label: const Text('Se déconnecter')),
      ]));
  }
}

class DataControlsScreen extends StatefulWidget {
  const DataControlsScreen({super.key});
  @override
  State<DataControlsScreen> createState() => _DataControlsScreenState();
}
class _DataControlsScreenState extends State<DataControlsScreen> {
  bool _busy = false;
  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) throw Exception('Connectez-vous pour exporter vos données.');
      final sessions = await client.from('chat_sessions').select().eq('user_id', user.id).order('created_at');
      final ids = sessions.map((e) => e['id'].toString()).toList();
      final messages = ids.isEmpty ? <Map<String,dynamic>>[] : await client.from('chat_messages').select().inFilter('session_id', ids).order('created_at');
      await Share.share(jsonEncode({'exported_at': DateTime.now().toIso8601String(), 'chat_sessions': sessions, 'chat_messages': messages}), subject: 'Export des données ExaLab');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export impossible : $e')));
    } finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _delete() async {
    final confirm = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Supprimer tout l’historique ?'),
      content: const Text('Cette action supprimera définitivement vos discussions et leurs messages. Elle ne peut pas être annulée.'),
      actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Supprimer'))],
    ));
    if (confirm != true) return;
    setState(() => _busy = true);
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) throw Exception('Connectez-vous pour gérer vos données.');
      final sessions = await client.from('chat_sessions').select('id').eq('user_id', user.id);
      final ids = sessions.map((e) => e['id'].toString()).toList();
      if (ids.isNotEmpty) {
        await client.from('chat_messages').delete().inFilter('session_id', ids);
        await client.from('chat_sessions').delete().eq('user_id', user.id);
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Historique supprimé.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Suppression impossible : $e')));
    } finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Contrôles des données'), centerTitle: true, leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      const Text('Vos conversations restent associées à votre compte ExaLab. Vous pouvez en exporter une copie ou supprimer l’intégralité de votre historique.'),
      const SizedBox(height: 20),
      ListTile(leading: const Icon(Icons.download_outlined), title: const Text('Exporter mes données'), subtitle: const Text('Partager un fichier JSON de vos discussions'), onTap: _busy ? null : _export),
      const Divider(),
      ListTile(leading: const Icon(Icons.delete_outline, color: Colors.red), title: const Text('Supprimer mon historique', style: TextStyle(color: Colors.red)), subtitle: const Text('Supprimer toutes les discussions enregistrées'), onTap: _busy ? null : _delete),
      if (_busy) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
    ]),
  );
}


class HelpSettingsScreen extends StatelessWidget {
  const HelpSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Aide et commentaires'), centerTitle: true, leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Text('Questions fréquentes', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      const Card(child: Column(children: [
        ExpansionTile(title: Text('Comment démarrer une discussion ?'), children: [Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('Écris ton exercice ou ta question dans le champ en bas de l’écran, puis appuie sur Envoyer.'))]),
        ExpansionTile(title: Text('Comment retrouver mes anciennes discussions ?'), children: [Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('Ouvre le menu latéral pour consulter et reprendre tes conversations enregistrées.'))]),
        ExpansionTile(title: Text('Comment exporter ou supprimer mon historique ?'), children: [Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('Va dans Paramètres, puis Contrôles des données. Tu peux exporter tes discussions ou supprimer tout ton historique.'))]),
        ExpansionTile(title: Text('Pourquoi une formule ne s’affiche-t-elle pas ?'), children: [Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('Vérifie que les délimiteurs LaTeX sont complets. Les formules prises en charge sont rendues automatiquement dans le chat.'))]),
      ])),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: () => Share.share('Bonjour, je souhaite faire un retour sur ExaLab :\\n\\n', subject: 'Aide et commentaires ExaLab'),
        icon: const Icon(Icons.feedback_outlined), label: const Text('Partager un commentaire'),
      ),
    ]),
  );
}

class CustomizeSettingsScreen extends ConsumerWidget {
  const CustomizeSettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    const colors = [0xFF6658D3, 0xFF2563EB, 0xFF0F9D78, 0xFFE07835, 0xFFCC4778, 0xFF475569];
    return Scaffold(appBar: AppBar(title: const Text('Personnalisation'), centerTitle: true, leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('Couleur d’accent', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        Wrap(spacing: 14, runSpacing: 14, children: colors.map((c) => InkWell(
          onTap: () => ref.read(appSettingsProvider.notifier).setAccentColor(c),
          child: CircleAvatar(radius: 23, backgroundColor: Color(c), child: settings.accentColor == c ? const Icon(Icons.check, color: Colors.white) : null),
        )).toList()),
        const SizedBox(height: 28),
        const ListTile(leading: Icon(Icons.auto_awesome), title: Text('Avatar de l’IA'), subtitle: Text('ExaLab utilise actuellement son identité visuelle par défaut.')),
      ]));
  }
}
