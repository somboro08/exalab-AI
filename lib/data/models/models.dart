// ============================================================
// models/user_model.dart
// ============================================================
import 'package:flutter_dotenv/flutter_dotenv.dart';

enum UserRole { student, teacher }

class UserModel {
  final String id;
  final String email;
  final UserRole role;
  final bool onboardingComplete;
  final DateTime createdAt;

  const UserModel({
    required this.id,
    required this.email,
    required this.role,
    required this.onboardingComplete,
    required this.createdAt,
  });

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'],
      email: map['email'] ?? '',
      role: map['role'] == 'teacher' ? UserRole.teacher : UserRole.student,
      onboardingComplete: map['onboarding_complete'] ?? false,
      createdAt: DateTime.parse(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'email': email,
    'role': role.name,
    'onboarding_complete': onboardingComplete,
    'created_at': createdAt.toIso8601String(),
  };
}

// ============================================================
// models/student_profile.dart
// ============================================================
enum NiveauScolaire { primaire, college }
enum StatutEleve { nouveau, redoublant }

class StudentProfile {
  final String id;
  final String userId;
  final String prenom;
  final String nom;
  final String departement;
  final String commune;
  final String arrondissement;
  final String ecole;
  final NiveauScolaire niveau;
  final String classe;
  final StatutEleve statut;

  const StudentProfile({
    required this.id,
    required this.userId,
    required this.prenom,
    required this.nom,
    required this.departement,
    required this.commune,
    required this.arrondissement,
    required this.ecole,
    required this.niveau,
    required this.classe,
    required this.statut,
  });

  factory StudentProfile.fromMap(Map<String, dynamic> m) => StudentProfile(
    id: m['id'],
    userId: m['user_id'],
    prenom: m['prenom'],
    nom: m['nom'],
    departement: m['departement'],
    commune: m['commune'],
    arrondissement: m['arrondissement'],
    ecole: m['ecole'],
    niveau: m['niveau'] == 'primaire' ? NiveauScolaire.primaire : NiveauScolaire.college,
    classe: m['classe'],
    statut: m['statut'] == 'redoublant' ? StatutEleve.redoublant : StatutEleve.nouveau,
  );

  Map<String, dynamic> toMap() => {
    'user_id': userId,
    'prenom': prenom,
    'nom': nom,
    'departement': departement,
    'commune': commune,
    'arrondissement': arrondissement,
    'ecole': ecole,
    'niveau': niveau.name,
    'classe': classe,
    'statut': statut.name,
  };

  String get displayName => '$prenom $nom';
}

// ============================================================
// models/teacher_profile.dart
// ============================================================
class TeacherProfile {
  final String id;
  final String userId;
  final String prenom;
  final String nom;
  final String departement;
  final String commune;
  final String ecole;
  final String matierePrincipale;
  final String? grade;

  const TeacherProfile({
    required this.id,
    required this.userId,
    required this.prenom,
    required this.nom,
    required this.departement,
    required this.commune,
    required this.ecole,
    required this.matierePrincipale,
    this.grade,
  });

  factory TeacherProfile.fromMap(Map<String, dynamic> m) => TeacherProfile(
    id: m['id'],
    userId: m['user_id'],
    prenom: m['prenom'],
    nom: m['nom'],
    departement: m['departement'],
    commune: m['commune'],
    ecole: m['ecole'],
    matierePrincipale: m['matiere_principale'],
    grade: m['grade'],
  );

  Map<String, dynamic> toMap() => {
    'user_id': userId,
    'prenom': prenom,
    'nom': nom,
    'departement': departement,
    'commune': commune,
    'ecole': ecole,
    'matiere_principale': matierePrincipale,
    'grade': grade,
  };

  String get displayName => '$prenom $nom';
}

// ============================================================
// models/epreuve_model.dart
// ============================================================
class EpreuveModel {
  final String id;
  final String titre;
  final String matiere;
  final String niveau;
  final String classe;
  final String departement;
  final String commune;
  final String ecole;
  final String anneeScolaire;
  final int semestre; // 1 ou 2
  final int numDevoir; // 1 ou 2
  final String? fileUrl;
  final String? corrigeUrl;
  final String? latexEpreuve;
  final String? latexCorrige;
  final int nbPages;
  final double fileSizeKb;
  final String? thumbnailUrl;
  final String publishedBy;
  final DateTime createdAt;

  const EpreuveModel({
    required this.id,
    required this.titre,
    required this.matiere,
    required this.niveau,
    required this.classe,
    required this.departement,
    required this.commune,
    required this.ecole,
    required this.anneeScolaire,
    required this.semestre,
    required this.numDevoir,
    this.fileUrl,
    this.corrigeUrl,
    this.latexEpreuve,
    this.latexCorrige,
    required this.nbPages,
    required this.fileSizeKb,
    this.thumbnailUrl,
    required this.publishedBy,
    required this.createdAt,
  });

  factory EpreuveModel.fromMap(Map<String, dynamic> m) => EpreuveModel(
    id: m['id'],
    titre: m['titre'],
    matiere: m['matiere'],
    niveau: m['niveau'],
    classe: m['classe'],
    departement: m['departement'],
    commune: m['commune'],
    ecole: m['ecole'],
    anneeScolaire: m['annee_scolaire'],
    semestre: m['semestre'],
    numDevoir: m['num_devoir'],
    fileUrl: m['file_url'],
    corrigeUrl: m['corrige_url'],
    latexEpreuve: m['latex_epreuve'],
    latexCorrige: m['latex_corrige'],
    nbPages: m['nb_pages'] ?? 0,
    fileSizeKb: (m['file_size_kb'] ?? 0).toDouble(),
    thumbnailUrl: m['thumbnail_url'],
    publishedBy: m['published_by'],
    createdAt: DateTime.parse(m['created_at']),
  );

  String get fileSizeDisplay {
    if (fileSizeKb > 1024) return '${(fileSizeKb / 1024).toStringAsFixed(1)} Mo';
    return '${fileSizeKb.toStringAsFixed(0)} Ko';
  }

  bool get hasCorrige => corrigeUrl != null;
  bool get hasLatexEpreuve => latexEpreuve != null && latexEpreuve!.isNotEmpty;
  bool get hasLatexCorrige => latexCorrige != null && latexCorrige!.isNotEmpty;
}

// ============================================================
// models/chat_message_model.dart
// ============================================================
enum MessageRole { user, assistant }

class ChatMessage {
  final String id;
  final String sessionId;
  final MessageRole role;
  final String content;
  final List<String> attachments;
  final DateTime createdAt;
  final bool isLoading;

  const ChatMessage({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    this.attachments = const [],
    required this.createdAt,
    this.isLoading = false,
  });

  factory ChatMessage.fromMap(Map<String, dynamic> m) => ChatMessage(
    id: m['id'],
    sessionId: m['session_id'],
    role: m['role'] == 'assistant' ? MessageRole.assistant : MessageRole.user,
    content: m['content'],
    attachments: List<String>.from(m['attachments'] ?? []),
    createdAt: DateTime.parse(m['created_at']),
  );

  bool get isUser => role == MessageRole.user;
  bool get isAssistant => role == MessageRole.assistant;
}

// ============================================================
// models/latex_draft.dart
// ============================================================
class LatexDraft {
  final String id;
  final String userId;
  final String title;
  final String content;
  final DateTime lastSaved;
  final String? publishedAsEpreuveId;

  const LatexDraft({
    required this.id,
    required this.userId,
    required this.title,
    required this.content,
    required this.lastSaved,
    this.publishedAsEpreuveId,
  });

  factory LatexDraft.fromMap(Map<String, dynamic> m) => LatexDraft(
    id: m['id'],
    userId: m['user_id'],
    title: m['title'],
    content: m['content'],
    lastSaved: DateTime.parse(m['last_saved']),
    publishedAsEpreuveId: m['published_as_epreuve_id'],
  );

  bool get isPublished => publishedAsEpreuveId != null;
}

// ============================================================
// constants/app_constants.dart
// ============================================================


class AppConstants {
  AppConstants._();

  static const List<String> departementsBenin = [
    'Alibori', 'Atacora', 'Atlantique', 'Borgou', 'Collines',
    'Couffo', 'Donga', 'Littoral', 'Mono', 'Ouémé', 'Plateau', 'Zou',
  ];

  static const List<String> matieres = [
    'Mathématiques',
    'Sciences Physiques et Chimiques',
    'Sciences de la Vie et de la Terre',
    'Français',
    'Histoire-Géographie',
    'Philosophie',
    'Anglais',
    'Allemand',
    'Espagnol',
    'Économie',
    'Informatique',
  ];

  static const List<String> classesCollege = [
    '6ème', '5ème', '4ème', '3ème',
    '2nde', '1ère A', '1ère B', '1ère C', '1ère D',
    'Tle A', 'Tle B', 'Tle C', 'Tle D',
  ];

  static const List<String> classesPrimaire = [
    'CP1', 'CP2', 'CE1', 'CE2', 'CM1', 'CM2',
  ];

  static const List<String> annesScolaires = [
    '2024-2025', '2023-2024', '2022-2023', '2021-2022', '2020-2021',
  ];

  static String get geminiApiKey => dotenv.isInitialized 
      ? dotenv.get('GEMINI_API_KEY', fallback: const String.fromEnvironment('GEMINI_API_KEY'))
      : const String.fromEnvironment('GEMINI_API_KEY');
  static String get supabaseUrl => dotenv.isInitialized 
      ? dotenv.get('SUPABASE_URL', fallback: const String.fromEnvironment('SUPABASE_URL'))
      : const String.fromEnvironment('SUPABASE_URL');
  static String get supabaseAnonKey => dotenv.isInitialized 
      ? dotenv.get('SUPABASE_ANON_KEY', fallback: const String.fromEnvironment('SUPABASE_ANON_KEY'))
      : const String.fromEnvironment('SUPABASE_ANON_KEY');
}
