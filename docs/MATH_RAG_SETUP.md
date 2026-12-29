# ExaLab — base documentaire RAG de mathématiques

## Objectif

La base RAG permet à l'agent de retrouver des extraits issus de documents pédagogiques béninois : cours, TD, devoirs, examens, concours, corrigés et polycopiés du collège à l'université.

Le RAG ne remplace pas le raisonnement mathématique. Il fournit à l'agent des références contextualisées et lui demande de distinguer les informations extraites des documents de ses connaissances générales.

## Architecture

1. Les documents sont convertis en texte exploitable.
2. La fonction protégée `ingest-math-documents` découpe le texte en passages avec chevauchement.
3. Chaque passage est vectorisé avec `gemini-embedding-001` (768 dimensions).
4. Les passages et leurs métadonnées sont enregistrés dans `math_knowledge_chunks` (pgvector).
5. À chaque question, `math-agent` vectorise la requête et appelle `match_math_knowledge`.
6. Les meilleurs extraits sont injectés dans le contexte de Gemini 2.0 Flash avec leurs métadonnées de provenance.

## Déploiement Supabase

Depuis la racine du dépôt, avec le projet Supabase déjà lié :

```bash
supabase db push
supabase secrets set GEMINI_API_KEY="VOTRE_CLE_GEMINI"
supabase secrets set RAG_INGESTION_SECRET="UN_SECRET_LONG_ET_ALEATOIRE"
supabase functions deploy math-agent
supabase functions deploy ingest-math-documents
```

Le runtime Supabase fournit normalement `SUPABASE_URL` et `SUPABASE_SERVICE_ROLE_KEY` aux Edge Functions. Vérifier leur présence dans les secrets/configurations du projet si les fonctions renvoient une erreur de configuration.

**Ne jamais mettre** `GEMINI_API_KEY`, `SUPABASE_SERVICE_ROLE_KEY` ou `RAG_INGESTION_SECRET` dans Flutter, Render, le dépôt Git ou le navigateur. La clé Gemini est désormais appelée côté Edge Function.

## Ingestion de texte

L'endpoint accepte de 1 à 20 documents par requête. Le texte doit déjà avoir été extrait du PDF, du scan ou du document bureautique.

Exemple :

```bash
curl -X POST "https://VOTRE_PROJET.supabase.co/functions/v1/ingest-math-documents" \
  -H "Content-Type: application/json" \
  -H "apikey: VOTRE_CLE_ANON_SUPABASE" \
  -H "Authorization: Bearer VOTRE_CLE_ANON_SUPABASE" \
  -H "x-rag-ingestion-secret: VOTRE_SECRET_INGESTION" \
  -d '{
    "documents": [{
      "title": "TD Analyse — Suites numériques",
      "source_type": "td",
      "level": "universite",
      "institution": "Université d’Abomey-Calavi",
      "department": "Mathématiques",
      "academic_year": "2025-2026",
      "page_number": 1,
      "content": "Coller ici le texte extrait du document...",
      "metadata": {
        "subject": "Analyse",
        "topic": "Suites numériques"
      }
    }]
  }'
```

Types de sources recommandés : `cours`, `td`, `devoir`, `examen`, `corrige`, `concours`, `polycopie`.

Niveaux recommandés : `college`, `lycee`, `universite`, `concours`. Les valeurs restent libres, mais il faut garder une nomenclature cohérente dans les documents.

## État et limites à ce stade

- Le schéma vectoriel, la recherche de similarité, l'Edge Function de réponse et l'endpoint d'ingestion sont en place.
- **La base est vide tant que les vrais cours, TD, sujets et polycopiés ne sont pas ingérés.** Aucun document béninois n'est fourni ou inventé dans le dépôt.
- L'ingestion actuelle accepte du texte déjà extrait. L'extraction PDF/DOCX, l'OCR des scans et le traitement des images de documents sont une étape dédiée à ajouter.
- La limitation de débit en mémoire de l'Edge Function est une protection initiale, pas un rate limiter distribué. Avant une ouverture à grande échelle, ajouter une limitation persistante (RPC/Redis) et des quotas par utilisateur/IP.
- Les documents doivent être détenus, autorisés à l'usage ou diffusables. Conserver titre, origine, année, établissement et page pour assurer la traçabilité.

## Vérifications après déploiement

1. Exécuter `supabase db push` et vérifier que `math_knowledge_chunks` existe.
2. Déployer les deux Edge Functions.
3. Ingérer un petit TD de test.
4. Envoyer une question proche du contenu et vérifier que la réponse reste cohérente avec l'énoncé.
5. Envoyer une question sans rapport et vérifier que l'agent ne cite pas le TD comme source.
6. Contrôler les logs de la fonction `math-agent` en cas d'erreur d'embedding ou de génération.
