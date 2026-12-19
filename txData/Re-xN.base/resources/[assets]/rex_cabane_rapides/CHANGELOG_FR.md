# CHANGELOG — rex_cabane_rapides r7 (version fxmanifest 1.0.7) — 9 novembre 2026

**Rien n'a été testé en jeu.** 2 corrections seulement, demandées après l'essai en jeu de la r6.

## Installation
1. Arrêter le serveur, puis remplacer tout le dossier `resources/rex_cabane_rapides` par le nouveau. Aucun fichier n'est ajouté, supprimé ou renommé.
2. Vider le cache FiveM (client + serveur).

## Corrections (r7)
1. **Portes des chambres : plus de jour, ouverture libre.**
   - Le jour de 8 cm côté gonds de la r6 est supprimé. Chaque baie fait de nouveau la largeur du vantail : 1,305 m pour un vantail de 1,301 m. Il n'y a aucun jeu côté gonds et 4 mm côté serrure. La hauteur est de 2,304 m pour un vantail de 2,300 m.
   - Le pivot est remis sur le tableau, comme en r5. Le blocage est corrigé dans la collision seulement : la cloison est évidée sur 8 cm (encoche invisible) côté gonds, là où passe le chant du vantail. Le mur visible ne change pas, et l'encoche est trop étroite pour qu'on passe au travers.
   - Fines lèvres de chambranle de 6 mm, des deux côtés, sur les joints côté serrure et en tête. Elles sont 2 mm devant le vantail et ne le touchent pas.
   - Rayons tirés à travers les joints, porte fermée, dans les deux sens : 0 traversant sur 738 rayons par porte.
   - Ouverture simulée avec le volume de collision de la porte : libre de 0 à 100° côté chambre et de 0 à 95° côté dégagement, pour les deux portes. Les portes restent battantes et physiques, sans script.
2. **Fauteuils de la terrasse** reculés de 0,45 m vers l'intérieur de la terrasse, avec le même écart et la table toujours au centre. Ils ne gênent ni la circulation, ni la baie, ni l'accès à l'échelle, et rien ne se chevauche.

## Fichiers modifiés
`rex_cr_int.ybn` (encoches des 2 portes), `rex_cr_ext_col.ybn` et `rex_cr_struct.ydr` (fauteuils), `rex_cr_chambre_principale_*.ydr`, `rex_cr_chambre_2_*.ydr`, `rex_cr_degagement_*.ydr` (baies, chambranles), `rex_cabane_rapides.ytyp` (portails), `fxmanifest.lua` (1.0.7). `rex_cr_cuisine_deco.ydr` et `rex_cr_salon_deco.ydr` sont régénérés mais ne diffèrent que par l'arrondi de quelques tangentes.

## À tester en jeu
1. Les 2 portes des chambres, fermées des deux côtés : aucun jour visible.
2. Ouverture des 2 portes dans les deux sens.
3. Place des fauteuils.

---

# (historique) CHANGELOG — rex_cabane_rapides r6 (version fxmanifest 1.0.6) — 9 novembre 2026

**Rien n'a été testé en jeu.** 3 corrections uniquement, demandées après l'essai en jeu de la r5. Le reste n'a pas été touché.

## Installation
1. Arrêter le serveur, puis remplacer tout le dossier `resources/rex_cabane_rapides` par le nouveau. Aucun fichier n'est ajouté, supprimé ou renommé.
2. Vider le cache FiveM (client + serveur).

## Corrections (r6)
1. **Collisions des poutres et poteaux en bois.**
   - Intérieur (`rex_cr_int.ybn`, RoomID de chaque pièce) : poutres des chambres, du dégagement et du salon (avec les 2 linteaux), et en cuisine la faîtière, les chevrons, les 2 entraits et leurs jambes de force.
   - Extérieur (`rex_cr_ext_col.ybn`) : poteaux et lisse du porche, 2 poutres de la vigie, contrefiches côté est de la vigie, abouts de chevrons sous les débords de toit.
   - Déjà en place et inchangés : garde-corps (poteaux + main courante), poutre de rive et poteaux de la terrasse, poteaux de la vigie, poutres maîtresses.
   - Volontairement sans collision :
     - les contrefiches côté ouest de la vigie, qui encadrent l'arrivée de l'échelle ;
     - les solives sous les planchers, hors de portée.
   - Tout est vérifié par rayons, et les passages restent libres : portes, baie, approche de l'échelle, abords des lits.
2. **Fauteuils de la terrasse.**
   - Les 2 fauteuils sont écartés : 0,82 à 0,94 m entre accoudoirs, la table au centre avec 0,18 m au plus près de chaque accoudoir.
   - Ils sont légèrement tournés l'un vers l'autre (5°) et regardent toujours la rivière. Ils restent dans la terrasse, hors des passages.
   - Le plaid qui traversait le dossier est remplacé par un coussin d'assise posé sur les lattes et un coussin de dossier posé contre les lattes centrales, au-dessus de la traverse. Aucune intersection.
3. **Portes des chambres.**
   - Cause : le pivot de la porte vanilla (`v_ilev_mm_door`, volume de collision 1,30 × 0,125 m, pivot sur le chant) était collé au tableau de la cloison. Dès qu'on poussait la porte, son coin côté gonds entrait dans le mur et la porte bloquait. Les deux chambres avaient le défaut.
   - Correction : chaque baie est élargie de 8 cm côté gonds. Le pivot reste au même endroit, mais il est maintenant à 8 cm du tableau.
   - Balayage du volume de collision de la porte : libre de 0 à 100° côté chambre (butée contre le mur à 105°) et de 0 à 95° côté dégagement, pour les deux chambres.
   - Les portes restent des portes battantes physiques, sans script.

## Fichiers modifiés
`rex_cr_int.ybn`, `rex_cr_ext_col.ybn`, `rex_cr_struct.ydr` (fauteuils), `rex_cr_chambre_principale_*.ydr`, `rex_cr_chambre_2_*.ydr`, `rex_cr_degagement_*.ydr` (baies et chambranles), `rex_cabane_rapides.ytyp` (portails des 2 portes élargis, position des portes), `fxmanifest.lua` (1.0.6).

## À tester en jeu
1. Ouvrir et fermer les 2 portes des chambres dans les deux sens.
2. Toucher ou sauter contre les poutres et les poteaux.
3. Disposition des fauteuils et des coussins.

---

# (historique) CHANGELOG — rex_cabane_rapides r5 (version fxmanifest 1.0.5) — 9 novembre 2026

**Rien n'a été testé en jeu.** Correctif unique, demandé après l'essai en jeu de la r4.

## Installation
1. Arrêter le serveur, puis remplacer tout le dossier `resources/rex_cabane_rapides` par le nouveau. Aucun fichier ajouté, supprimé ou renommé.
2. Vider le cache FiveM (client + serveur).

## Correction (r5)
- **Lumière de la hotte mal placée.**
  - Cause : une réglette LED émissive (sous-meubles hauts de la r3) partait du mur ouest jusqu'à x 5,55 m, à 1,53 m de haut. En r4 les meubles hauts au-dessus ont été refaits plus étroits, et la réglette s'est retrouvée seule, flottante sous la hotte. Elle dépassait vers le mur et la colonne de placard.
  - Correction : la réglette est supprimée. La sous-face de la hotte est maintenant une plaque affleurante qui contient 2 bandes LED encastrées (60 × 3 cm, avant et arrière). Elles sont dans le plan de la sous-face, entièrement dans l'emprise de la hotte et alignées sur elle, sans aucun dépassement.
  - Aucune source Light n'était liée à la hotte ou à la réglette : les lumières de la cuisine ne changent pas.

## Fichiers modifiés
`rex_cr_cuisine_deco.ydr` et `fxmanifest.lua` (1.0.5). Textures, collisions, ytyp et autres pièces : contenu inchangé (`rex_cr_struct.ydr` et `rex_cr_salon_deco.ydr` sont régénérés et ne diffèrent que par l'arrondi de quelques tangentes).

## À tester en jeu
1. Sous la hotte : les 2 bandes LED sont lumineuses et il n'y a plus de barre flottante.

---

# (historique) CHANGELOG — rex_cabane_rapides r4 (version fxmanifest 1.0.4) — 9 novembre 2026

**Rien n'a été testé en jeu.** Tous les contrôles ont été faits sur les binaires reconvertis (CodeWalker.Core), par lancers de rayons sur les collisions et dans des rendus Blender (`preview/r4_*.png`).
Les photos A–I du retour n'étaient pas disponibles sur la machine de build : les corrections suivent le texte du retour.

## Installation
1. Arrêter le serveur, puis remplacer **tout** le dossier `resources/rex_cabane_rapides` par le nouveau.
2. Aucun fichier à supprimer, aucun fichier renommé. **2 fichiers ajoutés** : `stream/rex_cr_txd_int3.ytd` et `stream/rex_cr_txd_int4.ytd`.
   Le contenu de `rex_cr_txd_int2.ytd` change (il contient maintenant la cuisine et le salon) : ne pas mélanger avec des fichiers r3.
3. `ensure rex_cabane_rapides` une seule fois dans server.cfg.
4. Vider le cache FiveM (client + serveur).

## Corrections demandées (retour r3)
1. **Chambres moins sommaires.**
   - Nouvelles textures HD 2048 px avec normal map + spec : lambris pin à lames verticales chanfreinées (V), parquet chêne en lames de 20 cm, plafond pin blanchi. Échelle réelle (1 tuile = 1,6 m / 2,4 m).
   - Linge en 1024 px : percale, couette matelassée. Tapis berbères à franges (un par chambre).
   - Plafonnier tambour en tissu dans chaque chambre (la lumière existante est simplement alignée dessous, budget lumières inchangé).
   - Chevets en noyer modélisés (2 tiroirs, poignées, plateau) avec lampes ; banc capitonné au pied du lit (ch. principale) avec piles de livres ; pile de livres et pot sur le bureau (ch. 2).
   - Cadres refaits : moulure en 4 barres, toile en retrait.
2. **Armoires (les deux).**
   - Vraies portes à cadre et panneau en retrait (7 mm), traverse médiane, joints de 3 mm, poignées barres noires sur entretoises, caisson, socle et corniche.
   - Placage noyer fil droit (1 tuile = 1 m), chants dédiés `walnut_edge`, bois de bout sur les tranches. 4 portes (ch. principale), 3 portes (ch. 2).
3. **Toit : plus de transparence, collision.**
   - La sous-face (lambris) est visible depuis l'intérieur dans toutes les pièces ; les combles sont fermés : plancher de combles + faces intérieures des murs et pignons jusqu'à la sous-face du toit (volumes A et B).
   - Collisions ajoutées : plafond de chaque pièce (RoomID de la pièce), plafond en pente de la cuisine, plancher des combles. La collision du toit dans `rex_cr_ext_col.ybn` est conservée et vérifiée par rayons tirés depuis 7 m au-dessus.
4. **WC réagencés.** Cuvette contre le mur du fond, face à la porte ; lave-mains sur le côté, hors du débattement de la porte ; dérouleur déplacé. Dégagement libre devant la cuvette et dans l'axe de la porte (vérifié par rayons).
5. **Feu du poêle.**
   - Vrai foyer : habillage en briques réfractaires, fond de foyer émissif (flammes peintes), lit de braises émissives texturées, 3 bûches calcinées émissives avec bouts.
   - Flammes animées : effet vanilla `amb_int_fireplace_sml` (échelle 0,45) attaché à l'archétype `rex_cr_salon_deco` via une extension particules dans l'ytyp (comme les cheminées vanilla), **sans script**.
   - Vitre de porte légèrement fumée (`glass_stove`).
6. **Verre du sol quasi invisible.** Face supérieure seule, teinte quasi neutre (246/250/250), alpha 9, reflets réduits (spéculaire ×0,12, fresnel 0,55). Le chant a un léger cadre. Shader `glass_pv_env` vérifié dans le ydr.
7. **Façades de cuisine.** Toutes les façades sont refaites : caissons, portes et tiroirs shaker en noyer fil droit avec normal map, chants, joints de 3 mm, poignées ; colonnes (garde-manger, frigo 2 portes, four + tiroirs), éléments hauts, façades de l'îlot. Plinthe en retrait.
8. **Fond droit de la cuisine.** Les props empilés (bocaux, vase, machine à café « boîte ») sont supprimés. À la place : machine à café vanilla `apa_mp_h_acc_coffeemachine_01`, planche à découper `v_res_fa_chopbrd`, pot à ustensiles modélisé. Rien ne se chevauche.
9. **Évier.** La vasque ne remonte plus jusqu'au plan de travail (plus de faces superposées) : plus de z-fighting.
10. **Piles en pierre.** Dessus de maçonnerie doublé sous la couvertine supprimé : plus de z-fighting.

**Audit global (en plus).** Recherche automatique de toutes les faces coplanaires qui se chevauchent sur tous les modèles du MLO : 746 paires détectées au départ, corrigées en 4 passes (faces cachées supprimées, sinon décalage de 4–5 mm). Résultat : **0 paire restante**.

## Fichiers modifiés
- Géométrie : `rex_cr_ext.ydr`, `rex_cr_struct.ydr`, les 14 `*_deco.ydr` / `*_shell.ydr` (régénérés). `rex_cr_echelle.ydr` et `rex_cr_sdb_mirr.ydr` inchangés.
- Collisions : `rex_cr_int.ybn` (plafonds, WC, cuisine) et `rex_cr_ext_col.ybn` (combles).
- Textures (chaîne gtxd linéaire, chaque dictionnaire < 16 MiB, aucune texture en double) :
  - `rex_cr_txd_ext.ytd` (7,19 MiB, inchangé) ← `rex_cr_txd_int.ytd` (dégagement, salles d'eau, partagé, 4,64 MiB) ← `rex_cr_txd_int2.ytd` (cuisine + salon, 3,15 MiB) ← **nouveau** `rex_cr_txd_int3.ytd` (coques des chambres, 4,14 MiB) ← **nouveau** `rex_cr_txd_int4.ytd` (mobilier des chambres, 4,17 MiB).
- Données : `rex_cabane_rapides.ytyp` (extension particules du poêle), `rex_cr_ext.ymap`, `_manifest_rex_cabane_rapides.ymf` (+ `apa_int_mp_h_props`), `gtxd.meta`, `fxmanifest.lua` (1.0.4).

## Ce qui n'a pas changé
Emprise 18 × 8 m, centre (-1080.192, 2817.453, 3.40), cap 294,7°, pin, portails en flags 0, 0 occluder, 0 instance HD, Colour0 sur tous les LOD, vrais LOD, aucune modification vanilla, aucun script, aucun fondu.

## À tester en jeu
1. Les flammes du poêle (`amb_int_fireplace_sml`) : visibles, à la bonne taille, bien dans le foyer.
2. Lisibilité de l'eau sous les dalles de verre (verre quasi invisible), de jour comme de nuit.
3. Caméra 3e personne dans le WC et contre les plafonds des chambres (collision plafond ajoutée).
4. Machine à café, planche à découper et pot `apa_mp_h_acc_jar_04` : posés correctement (ils ne figurent pas dans les rendus, faute de modèle dans la bibliothèque d'aperçu).
5. Toit : plus rien de transparent ni de traversable, de l'intérieur comme de l'extérieur.
6. Aucun avertissement `Asset … uses X MiB` ni `Texture … not found`.
