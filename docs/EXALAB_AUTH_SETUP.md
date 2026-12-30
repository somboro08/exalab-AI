# ExaLab — configuration de l’authentification

## Fonctionnalités livrées côté application

- Connexion et inscription par e-mail/mot de passe.
- Confirmation d’inscription explicite avec message de succès et action de renvoi.
- Demande de réinitialisation, retour par lien e-mail et définition du nouveau mot de passe.
- Connexion Google par fenêtre de sélection de compte (popup) puis échange du jeton Google contre une session Supabase.
- Redirection des liens d’authentification vers l’origine réelle de l’application, et non une URL localhost codée en dur.
- Messages d’erreur distincts pour identifiants invalides, e-mail non confirmé, limitation de débit, réseau et erreurs serveur.

## 1. URL de production et redirections Supabase

Dans Supabase → Authentication → URL Configuration :

1. Définir Site URL sur le domaine public de production de l’application.
2. Ajouter l’URL exacte https://VOTRE-DOMAINE/auth dans Redirect URLs.
3. Ajouter aussi les domaines de prévisualisation nécessaires, mais jamais une URL localhost comme URL de production.
4. Vérifier que les modèles de confirmation et de récupération utilisent les liens Supabase standards, par exemple {{ .ConfirmationURL }}, afin que le jeton soit validé par Supabase puis redirigé vers l’application.

L’application construit le retour avec l’origine courante du navigateur et le chemin /auth. Sur le domaine public, le lien généré pointe donc vers ce domaine, pas vers localhost.

## 2. E-mails envoyés depuis le domaine ExaLab

Le code Flutter ne peut pas configurer le serveur SMTP à lui seul. Dans Supabase → Project Settings → Authentication → SMTP Settings, activer un fournisseur SMTP (Resend, Brevo, Postmark ou le SMTP du domaine), puis renseigner les identifiants privés dans le tableau de bord Supabase.

À prévoir chez le fournisseur DNS du domaine :
- SPF autorisant le fournisseur d’envoi ;
- DKIM publié et validé ;
- DMARC, au minimum en politique de surveillance au départ ;
- une adresse expéditeur vérifiée, par exemple noreply@VOTRE-DOMAINE.

Configurer ensuite le nom d’expéditeur ExaLab et l’adresse vérifiée. Ne jamais mettre de mot de passe SMTP dans Flutter, GitHub, Render ou un fichier versionné : les identifiants restent dans la configuration SMTP sécurisée de Supabase.

## 3. Google Sign-In

Le client Web Google doit être créé dans Google Cloud Console (OAuth 2.0 → Client ID de type Web).

- Ajouter le domaine public ExaLab aux Authorized JavaScript origins.
- Dans Supabase → Authentication → Providers → Google, activer Google et renseigner le Client ID et le Client Secret fournis par Google.
- Déclarer GOOGLE_WEB_CLIENT_ID dans les variables d’environnement Render ; le Dockerfile le transmet à Flutter lors du build. En local, fournir --dart-define=GOOGLE_WEB_CLIENT_ID=...
- Ne jamais publier le Client Secret Google dans l’application.

Sur le Web, le SDK officiel Google rend lui-même le bouton et publie le jeton via son flux d’événements ; l’application le transmet ensuite à Supabase. Au chargement de la page d’authentification, le SDK tente aussi le prompt One Tap (FedCM lorsque disponible). Google et le navigateur peuvent toutefois supprimer ce prompt selon la session, les réglages de confidentialité, le contexte et les autorisations ; le bouton officiel reste donc toujours disponible comme solution explicite. Sur Android/iOS, le sélecteur natif Google est utilisé.

## 4. Vérifications après configuration

- Créer un compte avec une adresse de test et vérifier la réception depuis le domaine ExaLab.
- Cliquer sur le lien de confirmation depuis un autre appareil/navigateur.
- Demander un lien de récupération, ouvrir le lien et définir un nouveau mot de passe.
- Tester Google sur le domaine de production, avec et sans pop-ups autorisées.
- Vérifier que les URL de retour ne contiennent ni localhost ni une URL de prévisualisation inattendue.
