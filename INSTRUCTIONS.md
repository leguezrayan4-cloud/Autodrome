# AUTODROME — Étape 1 : écran de lancement

## ⚠️ Important sur la compilation

Je n'ai pas Xcode ni de toolchain iOS dans cet environnement (sandbox
Linux, sans réseau) : je ne peux donc pas compiler ce projet moi-même
pour vérifier qu'il "build" réellement. J'ai relu chaque fichier avec
attention (types, imports, signatures SceneKit/SwiftUI), mais la seule
vérification fiable est de l'ouvrir dans Xcode sur un Mac, comme
demandé ci-dessous. Si une erreur apparaît, dites-le-moi (copiez le
message d'erreur) et je corrige.

## Mise en place dans Xcode

1. Créez un nouveau projet Xcode :
   - Template **App**
   - Interface : **SwiftUI**
   - Langage : **Swift**
   - Décochez "Include Tests" si vous le souhaitez (sans importance)
2. Nommez-le `AUTODROME`.
3. Supprimez les fichiers générés par défaut `AUTODROMEApp.swift` et
   `ContentView.swift`.
4. Glissez-déposez tout le dossier `AUTODROME/` (celui qui contient
   `App/`, `Core/`, `LaunchSequence/`, `Supporting/`, `Resources/`)
   dans le projet Xcode, en cochant "Copy items if needed" et en les
   ajoutant à la target de l'application.
5. Dans les réglages de la target (onglet **General**) :
   - **Minimum Deployments** : iOS 16.0
   - **Device Orientation** : décochez *Portrait* et *Portrait Upside
     Down*, ne gardez que *Landscape Left* et *Landscape Right*.
6. Compilez (Cmd+R) sur un simulateur iPhone ou iPad.

## Ce que vous devez voir

1. Trois voitures provisoires (coupé rouge, roadster blanc, GT bleu
   nuit) sur un sol sombre réfléchissant, avec un éclairage dramatique.
2. La caméra enchaîne 5 plans fluides (~1,5 s chacun) : trois-quarts
   avant, profil latéral, plan rapproché carrosserie, plan arrière,
   plan large final — durée totale de la cinématique ≈ 7,5 s.
3. Le logo **AUTODROME** apparaît ensuite au centre avec un effet de
   lueur rouge/orange et une barre lumineuse.
4. Après ~2,2 s, fondu au noir, puis un écran de test temporaire
   confirmant que la transition fonctionne (ce n'est PAS le lobby).

## Fichiers créés (chemins complets)

```
AUTODROME/App/AutodromeApp.swift
AUTODROME/Supporting/AppDelegate.swift
AUTODROME/Core/AppFlowStage.swift
AUTODROME/Core/RootFlowView.swift
AUTODROME/Core/PostLaunchPlaceholderView.swift
AUTODROME/LaunchSequence/LaunchScreenView.swift
AUTODROME/LaunchSequence/LogoRevealView.swift
AUTODROME/LaunchSequence/CinematicCarSceneView.swift
AUTODROME/LaunchSequence/CinematicSceneBuilder.swift
AUTODROME/LaunchSequence/CarFactory.swift
AUTODROME/LaunchSequence/CameraCinematicsController.swift
AUTODROME/Resources/Models_USDZ_TODO/README.md
```

## Fonctionnalités réalisées

- Point d'entrée SwiftUI (`AutodromeApp`) + verrouillage paysage
  (`AppDelegate`).
- Scène SceneKit : sol réfléchissant, éclairage 3 points (spot chaud,
  directionnelle froide en contre-jour, ambiante faible), bloom/HDR
  activés sur la caméra.
- 3 voitures provisoires en géométries primitives propres (carrosserie
  chanfreinée, habitacle vitré, 4 roues), facilement remplaçables par
  des `.usdz` plus tard (voir `Resources/Models_USDZ_TODO/README.md`).
- Séquence caméra à 5 plans pilotée par `SCNAction` (pas de boucle de
  jeu nécessaire à ce stade).
- Apparition du logo AUTODROME avec effet de lueur et barre lumineuse.
- Fondu au noir puis callback `onFinished()` proprement découplé,
  géré par `RootFlowView` via l'enum `AppFlowStage` — prêt à recevoir
  une vraie vue de lobby sans rien reconstruire.
- Écran de test temporaire (`PostLaunchPlaceholderView`) qui n'est pas
  une interface de lobby, juste une preuve que la transition marche.

## Problèmes connus / points d'attention

- Pas de musique ni de son pour l'instant (demandé : pas de musique
  protégée). Un son d'ambiance pourra être ajouté à l'étape suivante
  via `AVAudioPlayer`, avec un fichier audio libre de droits que vous
  fournirez.
- Les durées (7,5 s cinématique + 2,2 s logo) sont ajustables en haut
  de `LaunchScreenView.swift`.
- Compilation non vérifiée par moi (voir avertissement en haut de ce
  fichier).
