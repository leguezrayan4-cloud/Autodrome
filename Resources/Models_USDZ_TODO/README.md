# Futurs modèles 3D réels (USDZ)

## État actuel
Les trois voitures signature (`vantis-gt`, `aurora-spyder`, `brutus-450`,
définies dans `CarDefinition.swift`) sont des géométries SceneKit
originales et détaillées (carrosserie, phares, calandre, rétroviseurs,
jantes, aileron pour la GT). Ce ne sont PAS des reproductions de
voitures de marque réelles.

## Pourquoi pas de vrais modèles de marque pour l'instant
- Le design d'une voiture réelle (Ferrari, Lamborghini, Porsche, etc.)
  est une propriété intellectuelle protégée (design + marque). L'utiliser
  dans une app commerciale nécessite une licence du constructeur — je ne
  peux ni l'obtenir ni la vérifier pour vous.
- L'environnement dans lequel j'écris le code n'a pas d'accès réseau :
  je ne peux physiquement télécharger aucun fichier .usdz, gratuit ou
  payant, pour vous.

## Comment intégrer de vrais modèles plus tard
1. Obtenez vous-même des modèles 3D (scan ou modélisation) avec une
   licence claire d'usage commercial — par exemple via une place de
   marché (TurboSquid, CGTrader, Sketchfab) avec licence commerciale,
   ou une licence directe du constructeur si vous utilisez une vraie
   marque.
2. Convertissez-les en `.usdz` (Reality Converter ou Xcode).
3. Ajoutez les fichiers ici, puis au bundle de l'app dans Xcode.
4. Modifiez uniquement `CarFactory.makeCar(style:)` pour charger le
   modèle (`SCNScene(named:)` ou chargement USDZ) au lieu de construire
   la géométrie primitive, et ajustez les dimensions dans
   `CarDefinition` si besoin.

Rien d'autre n'a besoin de changer : `CameraShotPlanner` mesure la
bounding box réelle du nœud à l'exécution (via `SCNNode.boundingBox`),
donc le système de caméra s'adapte automatiquement, que la voiture soit
procédurale ou un modèle chargé.
