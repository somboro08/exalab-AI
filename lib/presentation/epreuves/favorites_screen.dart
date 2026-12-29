// ============================================================
// presentation/epreuves/favorites_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/services/supabase_service.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final _service = SupabaseService();
  List<EpreuveModel> _favorites = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final userId = _service.currentUser?.id;
      if (userId == null) return;

      final favs = await SupabaseService.client
          .from('favorites')
          .select('epreuve_id, epreuves(*)')
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      final epreuves = favs
          .map((f) =>
              EpreuveModel.fromMap(f['epreuves'] as Map<String, dynamic>))
          .toList();

      setState(() {
        _favorites = epreuves;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _removeFavorite(String epreuveId) async {
    final userId = _service.currentUser?.id;
    if (userId == null) return;
    await SupabaseService.client
        .from('favorites')
        .delete()
        .eq('user_id', userId)
        .eq('epreuve_id', epreuveId);
    setState(() => _favorites.removeWhere((e) => e.id == epreuveId));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text('Mes favoris',
            style: Theme.of(context).textTheme.headlineMedium),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : _favorites.isEmpty
              ? Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.bookmark_border_rounded,
                            size: 56, color: AppColors.grey300),
                        const SizedBox(height: 12),
                        Text('Aucun favori',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: AppColors.textSecondary,
                                )),
                        const SizedBox(height: 6),
                        const Text(
                            'Enregistre des épreuves pour y accéder rapidement',
                            style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary),
                            textAlign: TextAlign.center),
                      ]),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _favorites.length,
                  itemBuilder: (ctx, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Dismissible(
                      key: Key(_favorites[i].id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(Icons.bookmark_remove,
                            color: Colors.white),
                      ),
                      onDismissed: (_) => _removeFavorite(_favorites[i].id),
                      child: _EpreuveCard(epreuve: _favorites[i]),
                    ),
                  ),
                ),
    );
  }
}

class _EpreuveCard extends StatelessWidget {
  final EpreuveModel epreuve;
  const _EpreuveCard({required this.epreuve});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.primarySurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.description_outlined,
              color: AppColors.primary),
        ),
        const SizedBox(width: 16),
        Expanded(
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(epreuve.titre,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${epreuve.classe} · ${epreuve.matiere}',
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
          ],
        )),
        const Icon(Icons.chevron_right, color: AppColors.grey300),
      ]),
    );
  }
}
