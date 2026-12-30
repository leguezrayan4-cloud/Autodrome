# AUTODROME — Build et cinématique d’introduction

## Compilation

Le workflow `.github/workflows/build.yml` génère `AUTODROME.xcodeproj` avec
XcodeGen, puis construit une IPA iOS non signée sur `macos-26`. La cible
supporte iOS 16 et inclut les modèles USDZ déclarés dans `Resources/Vehicles`.
`codemagic.yaml` conserve la même configuration de ressources.

Pour générer le projet localement sur macOS, installer XcodeGen, créer un
`project.yml` reprenant la configuration du workflow, puis exécuter
`xcodegen generate`.

## Cinématique d’introduction

- La scène SceneKit garde son sol réfléchissant, son éclairage et son reveal
  du logo.
- Les trois voitures sont des modèles USDZ importés; elles sont centrées,
  orientées individuellement et mises à l’échelle sans remplacer leur
  géométrie ni leurs matériaux d’origine.
- La caméra interpole les points de passage avec une spline Hermite quintique
  temporelle, avec vitesse et accélération continues aux jonctions. Les
  voitures effectuent également une légère rotation de présentation.
- Les fichiers audio originaux de la cinématique sont dans `Resources/Audio`.
  Trois pistes moteur synthétisées et des couches mécaniques, d'ambiance et de
  mouvement sont jouées en spatialisation SceneKit; leurs sources et leur
  génération sont documentées dans `Resources/Audio/ATTRIBUTIONS.md`.
- Les projecteurs blancs des phares sont des lumières SceneKit indépendantes,
  positionnées selon chaque modèle; leur séquence n'active ni les clignotants
  ni les feux arrière.
- L'exposition automatique est désactivée et le bloom est limité afin de
  stabiliser les hautes lumières sans modifier la trajectoire caméra.
- Les crédits et licences des trois modèles inclus sont dans
  `Resources/Vehicles/ATTRIBUTIONS.md`. Les autres fichiers de
  `Resources/Models_USDZ_TODO` ne sont pas inclus dans l’application.

La compilation ne vérifie pas à elle seule le rendu visuel ni la fréquence
d’images sur un iPhone physique; ces points doivent être contrôlés sur appareil.
