# rex_cabane_rapides — La Cabane des Rapides (r7, version 1.0.7)

Maison-pont au-dessus des rapides de cs3_05 : deux volumes en cèdre reliés par un salon-pont vitré avec 3 dalles de verre praticables, terrasse autour d'un pin, vigie avec échelle.

## Installation
1. Supprimer l'ancien dossier `rex_cabane_rapides`, copier le nouveau dans `resources/`.
2. `ensure rex_cabane_rapides` une seule fois dans server.cfg.
3. Vider le cache FiveM (client + serveur) après chaque mise à jour.

## Position
- Centre `vector3(-1080.192, 2817.453, 3.40)`, cap 294,7° (intégré dans l'archétype MLO, instance en rotation identité).
- Emprise 18 × 8 m, plus la terrasse/vigie au nord et le porche au sud-est.

## Contenu
- MLO `rex_cr_int` : 7 pièces (cuisine, salon, dégagement, chambre principale, chambre 2, SDB, WC), toutes en timecycle `mpaparthigh`, avec 5 portes physiques battantes.
- Extérieur : `rex_cr_ext` (enveloppe + toits), `rex_cr_struct` (charpente, culées, terrasse, vigie, lanternes), `rex_cr_echelle` (échelle grimpable).
- Textures : `rex_cr_txd_ext` ← `rex_cr_txd_int` ← `rex_cr_txd_int2` ← `rex_cr_txd_int3` ← `rex_cr_txd_int4` (gtxd.meta), chacun < 16 MiB.
- Salon : deux baies nord ouvertes sur la terrasse (coulissante + `salon_n_e`), passage réel sans script.

## Config
`config.lua` → `Config.EntryDoorAutoOpen` : `false` par défaut (porte battante normale). Mettre `true` pour l'ouverture automatique à l'approche (non testé en jeu).

## Limites
- Non testé en jeu.
- L'eau visible est l'eau vanilla (pas de water.xml, aucune modification vanilla).
