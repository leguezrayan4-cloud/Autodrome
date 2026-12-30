# AUTODROME — Build et cinématique d’introduction

## Compilation

Le workflow `.github/workflows/build.yml` génère `AUTODROME.xcodeproj` avec
XcodeGen, puis construit une IPA iOS non signée sur `macos-26`. La cible
supporte iOS 16 et inclut les modèles USDZ, sons et icônes déclarés dans
`Resources`. `codemagic.yaml` conserve la même configuration de ressources.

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

## Icônes de l’application

- Les JPEG originaux et leur correspondance numérotée sont conservés dans
  `Resources/AppIcons`. Le catalogue `AppIcons.xcassets` contient les versions
  PNG 1024 × 1024, les aperçus de la galerie et les icônes alternatives.
- L’image 9 (`AppIcon`) reste l’icône principale de repli. L’image 2 est sa
  variante claire native; l’image 9 est sa variante sombre sur les systèmes
  qui prennent en charge ces apparences d’icône.
- Sur iOS 16 et 17, `UIApplication.setAlternateIconName` applique le choix
  manuel. iOS présente sa propre confirmation système; l’application ne peut
  ni la supprimer ni garantir que le joueur l’acceptera.
- La galerie se trouve sous Paramètres → Apparence → Icône de l’application.
  Elle relit `UIApplication.alternateIconName`; l’image 9 remet l’icône
  principale. La préférence n’est pas dupliquée dans `UserDefaults`.
- L’apparence de l’icône de l’écran d’accueil peut être réglée séparément de
  l’apparence de l’application dans iOS 18 et versions ultérieures. Le système
  choisit la variante native; l’application ne peut pas lire ce réglage de
  l’écran d’accueil.

## Socle de conduite libre

- L’entrée « Monde ouvert » permet de choisir explicitement un des trois
  modèles USDZ déjà attribués, puis de conduire avec les contrôles tactiles
  SceneKit. Aucun véhicule n’est choisi automatiquement.
- Le socle contient une vaste surface physique, une boucle asphaltée simple,
  une caméra de poursuite et une simulation `SCNPhysicsVehicle`. Le modèle
  sélectionné reprend sa dernière position sauvegardée séparément de celles
  des autres véhicules.
- Ce socle n’est pas encore le monde ouvert final ni le garage physique. Le
  dépôt ne contient pas encore d’environnement résidentiel, de modèle de
  bâtiment, de collection/possession, de personnalisation, d’améliorations,
  d’économie, de missions ou de progression. Aucune de ces mécaniques n’est
  simulée par cette étape.
