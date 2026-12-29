# ExaLab — Agent IA de mathématiques

ExaLab est un agent IA dédié à la compréhension et à la résolution d'exercices de mathématiques. Il est accessible sans inscription ni profil scolaire : collège, lycée, université, TD, examens, concours et travail personnel.

## Expérience

- Conversation directe avec l'agent, sans onboarding ni questionnaire.
- Questions de cours, exercices, démonstrations et calculs.
- Résolutions structurées : compréhension de l'énoncé, théorèmes et propriétés, méthode choisie, étapes détaillées, conclusion et vérification.
- Rendu Markdown et LaTeX dans le chat.
- Base documentaire RAG conçue pour retrouver des cours, TD, devoirs, examens, corrigés et polycopiés utilisés au Bénin.

## Stack

| Couche | Technologie |
| --- | --- |
| Application | Flutter Web / Flutter |
| État | Riverpod |
| Navigation | go_router |
| Backend | Supabase |
| Agent IA | Gemini 2.0 Flash via Supabase Edge Functions |
| Recherche documentaire | PostgreSQL + pgvector |
| Déploiement web | Docker + Nginx + Render |

## Développement local

Créer un fichier `.env` à la racine :

```env
SUPABASE_URL=https://YOUR_PROJECT.supabase.co
SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

Puis :

```bash
flutter pub get
flutter run -d chrome
```

La clé Gemini ne doit jamais être fournie au client Flutter. Elle est configurée comme secret Supabase Edge Function.

## Déployer le backend RAG

Consulter [docs/MATH_RAG_SETUP.md](docs/MATH_RAG_SETUP.md) pour :
- appliquer la migration pgvector ;
- déployer les fonctions `math-agent` et `ingest-math-documents` ;
- configurer les secrets côté Supabase ;
- ingérer les premiers documents pédagogiques.

La base de connaissances est vide jusqu'à l'ingestion des documents. L'endpoint d'ingestion reçoit actuellement du texte déjà extrait ; l'OCR et l'extraction automatique des PDF/DOCX sont à ajouter.

## Déploiement web

Le frontend se construit avec le `Dockerfile` du dépôt. Render doit recevoir uniquement `SUPABASE_URL` et `SUPABASE_ANON_KEY` comme variables de build. La clé Gemini reste exclusivement côté Supabase.
