Futurs modèles 3D

Quand de vrais modèles de voitures (.usdz) seront disponibles, placez-les
ici, ajoutez-les au bundle de l'application dans Xcode, puis modifiez
uniquement CarFactory.makeCar(style:) pour charger
SCNScene(named:) / .usdz au lieu de construire la géométrie
primitive. Aucun autre fichier (caméra, lumières, timing) n'a besoin
d'être touché : chaque voiture reste un unique SCNNode nommé
"provisionalCar".
