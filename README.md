# ExaLab 🎓
**Mentor IA pour les écoliers et enseignants du Bénin**

Application mobile Flutter/Supabase/Gemini pour aider les collégiens et lycéens à mieux réussir leurs examens.

---

## Stack Technique

| Couche | Technologie |
|--------|------------|
| Frontend | Flutter (Dart) |
| Backend | Supabase (Auth + PostgreSQL + Storage + Edge Functions) |
| IA | Google Gemini API (gemini-1.5-flash) |
| LaTeX | flutter_math_fork (preview) + API TeX compilé |
| Paiement | Aucun (gratuit) |

---

## Fonctionnalités

### 👨‍🎓 Étudiants
- **Onboarding personnalisé** : infos personnelles, localisation, école, classe, statut
- **Chat avec Mentor IA** : questions, exercices, explications pas à pas
- **Envoi de fichiers** : images (photo d'exercice), PDF, fichiers texte
- **Recherche d'épreuves** avec filtres avancés (dept., commune, école, semestre, devoir, matière)
- **Swipe card** : glisser une carte pour voir le corrigé
- **Visualisation LaTeX** en ligne

### 👨‍🏫 Enseignants
- **Onboarding enseignant** : profil, établissement, matière
- **Éditeur LaTeX** avec coloration syntaxique et toolbar de snippets
- **Génération IA** d'épreuves et corrigés complets en LaTeX
- **Auto-save** des brouillons toutes les 3 secondes
- **Publication** d'épreuves avec métadonnées (classe, semestre, devoir, etc.)
- **Gestion des fichiers** : brouillons et publiés

### 🤖 IA Mentor (Gemini)
- Résolution étape par étape avec théorèmes et propriétés
- Génération d'épreuves conformes au programme MEMP/Bénin
- Historique des conversations persisté
- Streaming en temps réel des réponses

---

## Installation

### 1. Prérequis
```bash
flutter --version  # >= 3.2.0
dart --version     # >= 3.2.0
```

### 2. Cloner et installer
```bash
git clone https://github.com/your-repo/exalab.git
cd exalab
flutter pub get
```

### 3. Variables d'environnement
Créer un fichier `.env` ou utiliser `--dart-define` :
```bash
flutter run \
  --dart-define=GEMINI_API_KEY=your_gemini_key \
  --dart-define=SUPABASE_URL=https://xxx.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your_anon_key
```

### 4. Supabase Setup
```bash
# Installer Supabase CLI
npm install -g supabase

# Lancer les migrations
supabase db push
```

Appliquer le fichier `supabase/migrations/001_initial_schema.sql` dans ton projet Supabase.

### 5. Lancer l'application
```bash
flutter run
```

---

## Structure du projet

```
lib/
├── core/
│   ├── constants/   # Couleurs, styles, strings
│   ├── theme/       # ThemeData Flutter
│   └── router/      # GoRouter navigation
├── data/
│   ├── models/      # UserModel, EpreuveModel, ChatMessage...
│   └── services/    # SupabaseService, GeminiService
└── presentation/
    ├── auth/        # Écran de connexion/inscription
    ├── onboarding/  # Multi-step forms étudiant & enseignant
    ├── chat/        # Interface de chat IA
    ├── epreuves/    # Liste + filtres + card swipeable
    └── latex_editor/ # Éditeur LaTeX + Mes fichiers
```

---

## Palette de couleurs

```dart
primary:       #2D6A4F  // Vert foncé
primaryMid:    #40916C  // Vert moyen
primaryLight:  #52B788  // Vert clair
primarySurface:#D8F3DC  // Fond vert très clair
grey900:       #1B1B1B  // Texte principal
grey50:        #FAFAFA  // Fond clair
cream:         #F7F9F7  // Fond app
```

---

## Prochaines étapes (Roadmap)

- [ ] Intégration TeXLive API pour compilation PDF réelle
- [ ] Notifications push (nouvelles épreuves)
- [ ] Mode hors ligne (cache des épreuves)
- [ ] Système de notes et favoris
- [ ] Statistiques de progression étudiant
- [ ] Version web (Flutter Web)

---

## Contribution

Ce projet est développé pour les étudiants et enseignants du Bénin. 
Toute contribution est la bienvenue !

---

*ExaLab — Pour l'éducation béninoise 🇧🇯*
"# exalab-AI" 
