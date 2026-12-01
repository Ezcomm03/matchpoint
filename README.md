# MatchPoint

Application d'organisation de tournois de badminton, éditée par EZ COMM :
équipes, poules, phase finale, planning des terrains, saisie des scores,
classements et écran public pour la salle. Chaque club client a son code
d'accès, son logo et ses couleurs.


## Utiliser l'appli

Ouvrir **https://ezcomm03.github.io/tournoi-bbc/**

- **Android (Chrome)** : menu ⋮ → « Installer l'application »
- **iPhone / iPad (Safari)** : Partager → « Sur l'écran d'accueil »
- **Ordinateur (Chrome / Edge)** : icône d'installation dans la barre d'adresse

L'appli fonctionne aussi sans réseau une fois installée, et se met à jour
toute seule à la prochaine ouverture avec du réseau.

## Clubs et codes d'accès

À la première ouverture, l'appli demande le code d'accès du club. Le serveur (Supabase)
renvoie le nom, le logo et les couleurs du club et enregistre l'appareil.

EZ COMM gère les clubs dans l'espace admin (`admin.html`, connexion par e-mail) :
clubs, codes, échéances d'abonnement, suspension, appareils.
La base est décrite dans `supabase/schema.sql` (tables préfixées badz_).

## À savoir

- Les tournois sont enregistrés sur chaque appareil (navigateur), pas en ligne.
  Pour passer d'un appareil à l'autre : « Mes tournois » → « Sauvegarder tout
  l'historique », puis « Importer » sur l'autre appareil.
- Chaque appareil peut se protéger par son propre code PIN
  (« Mes tournois » → « Définir un code »). L'écran public reste visible sans code.

## Fichiers

| Fichier | Rôle |
|---|---|
| `index.html` | page d'accueil, ouvre l'appli |
| `tournoi.html` | l'appli |
| `manifest.json` | nom et icônes pour l'installation |
| `sw.js` | installation et fonctionnement hors ligne |
| `assets/` | logos, fond d'écran, icônes |
| `admin.html` | espace admin EZ COMM (clubs, codes, appareils) |
| `supabase/schema.sql` | base de données des clubs |
