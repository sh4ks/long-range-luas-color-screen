<p align="center">
  <img src="img/header_banner.png" alt="Long Range LUAs for TX15 — Fork de Platy's Long Range LUAs pour RadioMaster TX15 Max (480x320 RGB Tactile, EdgeTX 3.0)">
</p>

<p align="center">
  <a href="README.md"><strong>🇬🇧 Read in English</strong></a> &nbsp;|&nbsp; <strong>🇫🇷 Français</strong>
</p>

<p align="center">
  <em>Fork couleur et tactile de <a href="https://github.com/platy4/platys-long-range-luas">Platy's Long Range LUAs</a>, adapté et enrichi pour la <strong>RadioMaster TX15 Max</strong> (480×320 RGB IPS, EdgeTX 3.0+, Lua 5.3) et ExpressLRS 2.4 GHz (testé en 150 Hz avec récepteurs true-diversity RP4TD &amp; XR4).</em>
</p>

## Démo animée — Tous les menus & possibilités

<p align="center">
  <img src="img/demo_tour.gif" alt="Démo animée complète de LRLite : Prévol, Horizon, bascule Vitesse 3D, 7 couleurs AG02, Pop-up RTH, mémoire GPS 30s, QR code perte lien et version 100% Français">
</p>

---

## Inclus dans cette version : `LRLite` (`FR/` & `EN/`)

Fidèle à l’esprit des scripts d’origine de Platy, **`LRLite`** reste ultra-léger (seulement 2 fichiers : `main.lua` + `lib_qr.lua`), lisible en un clin d’œil et largement sous la limite CPU d’EdgeTX. Deux versions natives complètes sont disponibles :

- **`FR/LRLite/`** — **100 % Français** (`1 PREVOL`, `2 HORIZON`, `3 QR / 30s`)
- **`EN/LRLite/`** — **100 % Anglais** (`1 PREFLT`, `2 HORIZON`, `3 QR / 30s`)

> **🚧 À venir — Version plus poussée (Tracé GPS 2D en vol) :**
> Une version plus avancée avec **affichage du tracé en direct pendant le vol via les positions GPS** (ainsi que l’export GPX et la boussole optionnelle) est déjà en cours de développement, mais n’est pas encore totalement optimisée pour être publiée. Elle sera mise en ligne dans une prochaine mise à jour dès qu’elle atteindra le même niveau de légèreté que `LRLite`.

---

## Ce qui a été adapté des scripts de Platy pour la TX15 Max

Les scripts originaux de Platy (`preflt`, `QFlght`/`WFlght`, `recovr`) ont été conçus pour des écrans noir & blanc 128×64. Leur adaptation sur **RadioMaster TX15 Max (480×320 RGB, EdgeTX 3.0 / Lua 5.3)** apporte :

- **Un seul widget tactile unifié** : les 3 écrans réunis en plein écran avec **swipe gauche/droite**, barre d’onglets en bas, molette et touches `PAGE>`/`PAGE<`.
- **Horizon artificiel HD 480×320 RGB** : horizon pleine hauteur (sans boussole superflue), découpage sol à 3 triangles (Sutherland-Hodgman), arc de roulis à tables sin/cos précalculées et rubans défilants vitesse/altitude.
- **Optimisations EdgeTX 3.0 / Lua 5.3 anti-`CPU limit`** :
  - Respect strict des constantes `FONT_MASK` d’EdgeTX 3.0 (jamais de `+ BOLD` combiné aux tailles de police).
  - Remplacement de `bit32` par l’**opérateur XOR natif `~` de Lua 5.3** + **encodage QR découpé en 6 mini-phases non bloquantes** + cache des rectangles pré-scalés (**charge CPU QR divisée par 11**, zéro erreur `CPU limit`).
  - Zéro allocation de tables/closures par frame, cache de largeur de texte à 2 niveaux et écriture SD regroupée en un seul appel.
- **Correction du sens de roulis CRSF Betaflight** : quand le drone penche **à gauche**, l’horizon **remonte à gauche / penche à droite (`\`)** comme dans le retour vidéo FPV (option `RollInv` conservée dans les réglages du widget si besoin sur un autre contrôleur de vol).

---

## Mes ajouts personnels

En plus du cœur télémétrique et du moteur QR de Platy, ce fork ajoute plusieurs choix personnels pensés pour mes vols Long Range :

1. **Calcul de la vitesse 3D (`3D km/h`)** : calculée en temps réel via `√(GSpd² + (VSpd × 3,6)²)`, empilée proprement sous la vitesse sol (`SOL km/h`). **Appuie sur le bloc vitesse pour inverser** la valeur principale.
2. **Conso batterie & puissances RF/VTX** : ajout de la **capacité consommée (`mAh`)**, de la **puissance TX (`mW`)** et de la **puissance VTX (`mW`/`W`)** (capteur auto `VtxP`/`VTXP`/`VTX`, ou sélection tactile `25mW → 2.5W`).
3. **Pop-up `RETOUR A LA BASE` (RTH)** : dès l’enclenchement du switch RTH / GPS Rescue (détecté via `FM`), un pop-up d’alerte s’affiche 4 secondes avec distance base, altitude, batterie et bouton `OK (MASQUER)`, accompagné d’un badge `RTH ACTIF` clignotant.
4. **Sauvegarde des 30 dernières secondes GPS en mode Éco-CPU (écriture SD uniquement à la perte du lien)** :
   - En vol, les **30 dernières secondes GPS** (`1 point/seconde`, la plus récente écrase celle d’il y a 30 s) restent **100 % en RAM** : **0 écriture SD et 0 calcul de QR code pendant le vol**.
   - **Au moment exact de la perte du lien radio** (crash, failsafe ou débranchement LiPo), les 30 positions sont sauvegardées en 1 seule écriture sur la carte SD (`/LOGS/LR_30S/last30s.csv`, repli `/LOGS/lr_last30s.csv`) et le QR code Google Maps se génère automatiquement.
   - Survit au redémarrage de la radio et permet de remonter seconde par seconde (`-5s`, `-1s`, `+1s`, `ACTU`, ou clic sur la barre chronologique) si le dernier paquet a été perdu derrière un obstacle.
5. **7 thèmes couleurs des gimbals RadioMaster AG02** : assortis à l’anodisation de tes gimbals en un clic (`OR`, `ROUGE`, `NOIR` N&B, `BLEU`, `VERT`, `VIOLET`, `ORANGE`), mémorisés sur la carte SD.
6. **Sans magnétomètre** : volontairement supprimé pour garder un horizon pleine hauteur, plus lisible et ultra-léger.

---

## Aperçu des écrans (capturés depuis le simulateur TX15 Max)

### Les 7 couleurs des gimbals AG02 RadioMaster

<p align="center">
  <img src="img/ag02_themes.png" alt="7 thèmes couleurs AG02 RadioMaster : Or, Rouge, Noir, Bleu, Vert, Violet, Orange">
</p>

### Page 1 — Prévol (`1 PREVOL` / `1 PREFLT`)

Vérifie en un coup d’œil ton lien ELRS (`mW TX`, antennes true-diversity `ANT 1` / `ANT 2`, `PUISS VTX`, `LQ`, `SNR`), tes batteries (`BATT DRONE`, `A`, `mAh`, `BAT TX15`) et ton signal GPS (`SATELLITES`, `LAT/LON`, `BASE VERROUILLEE`, mémoire `30s`).

<p align="center">
  <img src="img/screen_preflt.png" alt="Page 1 Prévol en anglais et en français">
</p>

### Page 2 — Horizon Artificiel (`2 HORIZON`) & Pop-up RTH

Horizon HD avec gros badges d’axes `P` / `R`, arc de roulis, ligne de croisière quad `-30°` (bascule `AILE 0°`), vitesses `SOL` + `3D km/h`, `ALT m`, `TX`/`VTX mW`, `A`/`mAh`, chevrons `V.VERT`, distance/cap vers la base et pop-up RTH automatique.

<p align="center">
  <img src="img/screen_horizon.png" alt="Page 2 Horizon artificiel haute résolution et pop-up Retour à la base">
</p>

### Page 3 — Mémoire 30 s & QR Code de récupération (`3 QR / 30s`)

- **En vol (Éco-CPU)** : enregistre silencieusement les 30 dernières secondes en RAM sans solliciter la SD ni le processeur (bouton `GENERER QR` dispo à la demande).
- **À la perte du lien radio / après reboot** : sauvegarde instantanée sur la SD et affichage automatique du QR code Google Maps. Navigation tactile sur les 30 dernières secondes (`-5s`, `-1s`, `+1s`, `ACTU`, barre chronologique).

<p align="center">
  <img src="img/screen_qr_30s.png" alt="Page 3 Mémoire 30s en vol et QR Code Google Maps en cas de perte de lien">
</p>

---

## Installation sur RadioMaster TX15 Max (EdgeTX 3.0+)

### Prérequis
- **RadioMaster TX15 Max** (écran tactile IPS 480×320, EdgeTX 3.0+ / Lua 5.3) — compatible aussi avec les autres radios couleur 480×320 / 480×272 sous EdgeTX 3.0.
- Lien **ExpressLRS / CRSF** avec télémétrie activée dans Betaflight ou INAV (testé en **150 Hz 2.4 GHz** avec **RP4TD** et **XR4**).

### Étapes
1. **Choisis ta langue** : dossier **`FR/`** (100 % Français) ou **`EN/`** (100 % Anglais).
2. **Copie le dossier `LRLite`** dans `/WIDGETS/` sur la carte SD de ta TX15 Max :
   - `/WIDGETS/LRLite/main.lua`
   - `/WIDGETS/LRLite/lib_qr.lua`
3. **Découvre les capteurs de télémétrie** : branche ton drone avec GPS actif → sur la TX15 Max, va dans **Modèle (`MDL`) → Télémétrie → Découvrir nouveaux capteurs**. Les capteurs manquants affichent simplement `--` sans bloquer le reste.
4. **Ajoute le widget sur un écran principal** :
   - Appuie sur **TELE** (ou appui long sur l’écran → **Configurer les écrans**).
   - Choisis une disposition **1 seule grande zone**, appuie dedans → **Sélectionner widget** → choisis **`LRLite`**.
5. **Active le Plein Écran Tactile** *(indispensable sous EdgeTX pour les clics/swipes)* :
   - Sur la vue normale (icône bleue `EdgeTX` visible en haut), EdgeTX garde le contrôle du tactile.
   - Fais un **double-clic sur le widget** (ou **ENTREE → Plein écran**) pour activer le tactile complet (swipe, onglets, couleurs AG02, boutons et timeline 30 s).

---

## Comment switcher et tout piloter

| Action | Tactile (Mode Plein Écran) | Touches physiques |
| :--- | :--- | :--- |
| **Changer de page** | **Swipe gauche / droite** partout, ou clic sur les onglets du bas | `PAGE>` / `PAGE<` ou Molette |
| **Changer la couleur AG02** | Clic sur le **badge couleur** en haut (toutes les pages) ou **`AG02: ...`** en page 1 | — |
| **Inverser `SOL km/h` ↔ `3D km/h`** | Clic sur le bloc Vitesse en page 2 (`HORIZON`) | — |
| **Basculer `QUAD (-30°)` ↔ `AILE (0°)`** | Clic sur `QUAD` / `AILE` en page 1 ou page 2 | `ENTREE` en page 2 |
| **Changer la puissance VTX manuelle** | Clic sur `PUISS VTX` (page 1) ou carte `TX/VTX` (page 2) *(si pas de capteur VTX)* | — |
| **Parcourir les 30 dernières sec GPS** | Clic sur `-5s`, `-1s`, `+1s`, `ACTU` ou directement sur la barre 30 segments | Molette en page 3 (`ENTREE` → `ACTU`) |
| **Générer le QR code en live** | Clic sur **`GENERER QR`** en page 3 *(auto dès perte du lien)* | — |
| **Masquer le Pop-up RTH** | Clic sur **`OK (MASQUER)`** *(disparaît seul après 4 s ; clic sur `RTH ACTIF` pour le rouvrir)* | — |
| **Changer de langue (`FR` ↔ `EN`)** | Remplace `/WIDGETS/LRLite` par `FR/LRLite` ou `EN/LRLite` *(ou change `LANG_CODE` ligne 19 de `main.lua`)* | — |

---

## Performances & charge CPU

EdgeTX limite chaque appel `refresh()` à **20 000 instructions Lua VM** (`MAX_INSTRUCTIONS`). Tous les écrans de `LRLite` ont été mesurés dans un environnement strict EdgeTX 3.0 Lua 5.3 (`bit32 = nil`, `load = nil`) :

<p align="center">
  <img src="img/cpu_benchmark.png" alt="Benchmark charge CPU EdgeTX 3.0 Lua 5.3 pour LRLite">
</p>

- **0 écriture carte SD pendant le vol** — l’écriture ne se déclenche qu’à la perte du lien radio.
- **0 calcul QR en vol** — l’encodeur 6 phases ne tourne qu’en cas de perte lien, consultation de l’historique ou clic manuel.
- **Sécurité** : sous EdgeTX, les widgets Lua tournent dans une tâche de priorité inférieure au mixeur RC, sans jamais retarder les sticks ni la liaison radio.

---

## Crédits

- **Projet d’origine & algorithmes** : [Platy's Long Range LUAs](https://github.com/platy4/platys-long-range-luas) (`preflt`, `QFlght`/`WFlght`, `recovr` — conventions télémétrie CRSF, concept d’horizon Quad `-30°` et tables QR V3 ECC-M).
- **Inspirations amont** : [INAV LuaTelemetry](https://github.com/iNavFlight/LuaTelemetry) & [alufers' EdgeTX GPS QR code](https://github.com/alufers/edgetx-gps-qrcode).
