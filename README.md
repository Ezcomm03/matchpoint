# BADZ

Application d'organisation de tournois de badminton, éditée par EZ COMM :
équipes, poules, phase finale, planning des terrains, saisie des scores,
classements et écran public pour la salle. Chaque club client a son code
d'accès, son logo et ses couleurs.


## Utiliser l'appli

Ouvrir **https://ezcomm03.github.io/badz/**

- **Android (Chrome)** : menu ⋮ → « Installer l'application »
- **iPhone / iPad (Safari)** : Partager → « Sur l'écran d'accueil »
- **Ordinateur (Chrome / Edge)** : icône d'installation dans la barre d'adresse

L'appli fonctionne aussi sans réseau une fois installée, et se met à jour
toute seule à la prochaine ouverture avec du réseau.

## Code d'accès des clubs

À la première ouverture, l'appli demande le code d'accès du club. Le code charge le nom,
le logo et les couleurs du club, et l'appareil reste enregistré. Les clubs se gèrent dans l'espace admin : **https://ezcomm03.github.io/badz/admin.html**
(ajout, logo, couleurs, code « SIGLE-123 », suppression). Il faut une clé GitHub limitée au dépôt.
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
| `admin.html` | espace admin des clubs |
| `clubs/` | un fichier par club (nom, logo, couleurs) |
