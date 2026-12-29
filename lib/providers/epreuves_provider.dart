// ============================================================
// providers/epreuves_provider.dart
// ============================================================
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/models.dart';
import 'auth_provider.dart';

class EpreuvesFilter {
  final String? departement;
  final String? commune;
  final String? ecole;
  final String? anneeScolaire;
  final int? semestre;
  final int? numDevoir;
  final String? matiere;
  final String? classe;
  final String searchQuery;

  const EpreuvesFilter({
    this.departement,
    this.commune,
    this.ecole,
    this.anneeScolaire,
    this.semestre,
    this.numDevoir,
    this.matiere,
    this.classe,
    this.searchQuery = '',
  });

  EpreuvesFilter copyWith({
    String? departement,
    String? commune,
    String? ecole,
    String? anneeScolaire,
    int? semestre,
    int? numDevoir,
    String? matiere,
    String? classe,
    String? searchQuery,
    bool clearDept = false,
    bool clearCommune = false,
    bool clearEcole = false,
    bool clearAnnee = false,
    bool clearSemestre = false,
    bool clearDevoir = false,
    bool clearMatiere = false,
    bool clearClasse = false,
  }) {
    return EpreuvesFilter(
      departement: clearDept ? null : (departement ?? this.departement),
      commune: clearCommune ? null : (commune ?? this.commune),
      ecole: clearEcole ? null : (ecole ?? this.ecole),
      anneeScolaire: clearAnnee ? null : (anneeScolaire ?? this.anneeScolaire),
      semestre: clearSemestre ? null : (semestre ?? this.semestre),
      numDevoir: clearDevoir ? null : (numDevoir ?? this.numDevoir),
      matiere: clearMatiere ? null : (matiere ?? this.matiere),
      classe: clearClasse ? null : (classe ?? this.classe),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  EpreuvesFilter reset() => const EpreuvesFilter();

  int get activeCount => [
        departement,
        commune,
        ecole,
        anneeScolaire,
        semestre,
        numDevoir,
        matiere,
        classe,
      ].where((f) => f != null).length;
}

final epreuvesFilterProvider =
    StateProvider<EpreuvesFilter>((ref) => const EpreuvesFilter());

final epreuvesProvider =
    FutureProvider.autoDispose<List<EpreuveModel>>((ref) async {
  final filter = ref.watch(epreuvesFilterProvider);
  final service = ref.read(supabaseServiceProvider);
  return service.getEpreuves(
    departement: filter.departement,
    commune: filter.commune,
    ecole: filter.ecole,
    anneeScolaire: filter.anneeScolaire,
    semestre: filter.semestre,
    numDevoir: filter.numDevoir,
    matiere: filter.matiere,
    classe: filter.classe,
  );
});
