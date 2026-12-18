<p align="center">
  <img src="img/header_banner.png" alt="Long Range LUAs for Color Screens — Fork de Platy's Long Range LUAs pour radios EdgeTX couleur tactiles (480x272, 480x320, 800x480)">
</p>

<p align="center">
  <a href="README.md"><strong>🇬🇧 Read in English</strong></a> &nbsp;|&nbsp; <strong>🇫🇷 Français</strong>
</p>

<p align="center">
  <em>Fork couleur et tactile universel de <a href="https://github.com/platy4/platys-long-range-luas">Platy's Long Range LUAs</a>, adapté et enrichi pour les <strong>radios EdgeTX 2.11+ / 3.0 à écran couleur tactile</strong> (<strong>480×272</strong>, <strong>480×320</strong> et <strong>800×480</strong>) et ExpressLRS 2.4 GHz (développé et testé en vol sur RadioMaster TX15 Max en 150 Hz avec récepteurs true-diversity RP4TD &amp; XR4).</em>
</p>

## Démo animée — Tous les menus & possibilités

<p align="center">
  <img src="img/demo_tour.gif" alt="Démo animée complète de LRLite : Prévol, Horizon, bascule Vitesse 3D, 7 couleurs AG02, Pop-up RTH, mémoire GPS 30s, QR code perte lien et version 100% Français">
</p>

---

## Compatibilité Universelle Écrans Couleur (`480×272` • `480×320` • `800×480`)

Un seul et même widget **`LRLite`** détecte automatiquement la résolution de ta radio (`LCD_W × LCD_H`) au démarrage et adapte la mise en page, la taille des polices, l'horizon et le QR Code **sans aucun surcoût CPU (≤ 39 % de la limite sur les 3 résolutions)** :

<p align="center">
  <img src="img/screen_resolutions.png" alt="Adaptation automatique de LRLite sur 480x272 (TX16S MKII / HelloRadioSky V15-V16), 480x320 (TX15 / GX15 / Jumper T15) et 800x480 (TX16S MK3)">
</p>

| Résolution | Pack EdgeTX | Radios compatibles *(EdgeTX 2.11+ / 3.0, Lua 5.3)* | Affichage natif |
| :--- | :--- | :--- | :--- |
| **`480×320`** | `c480x320` | **RadioMaster** TX15, TX15 Max, GX15, GX15 Max • **Jumper** T15, T15 Pro, T15 H7, T22 • **Flysky** PL18, PL18EV, PL18U, ST16 | Layout IPS 3,5" + QR `225×225` |
| **`480×272`** | `c480x272` | **RadioMaster** TX16S, TX16S MKII • **HelloRadioSky** V15, V16 • **Jumper** T16, T18, T18 H7 • **FrSky** Horus X10, X10 Express, X12S • **iFlight** Commando 14 • **Fatfish** F16 • **Senduwing** H17 | Espacements verticaux recalibrés + QR `190×190` |
| **`800×480`** | `c800x480` | **RadioMaster** TX16S MK3 | Vrai cockpit HD : grosses polices (`XXLSIZE`/`DBLSIZE`/`MIDSIZE`) + QR géant `345×345` |
| **`128×64`** *(N&B)* | `bw128x64` | Boxer, Pocket, Zorro, TX12, GX12, Jumper T12/T14/T20/T-Pro | Utiliser le [script original de Platy](https://github.com/platy4/platys-long-range-luas) |

---

## Inclus dans cette version : `LRLite` (`FR/` & `EN/`)

Fidèle à l’esprit des scripts d’origine de Platy, **`LRLite`** reste ultra-léger (seulement 2 fichiers : `main.lua` + `lib_qr.lua`), lisible en un clin d’œil et largement sous la limite CPU d’EdgeTX aussi bien sur **STM32F4** que sur **STM32H7**. Deux versions natives complètes sont disponibles :

- **`FR/LRLite/`** — **100 % Français** (`1 PREVOL`, `2 HORIZON`, `3 QR / 30s`)
- **`EN/LRLite/`** — **100 % Anglais** (`1 PREFLT`, `2 HORIZON`, `3 QR / 30s`)

> **🚧 À venir — Version plus poussée (Tracé GPS 2D en vol) :**
> Une version plus avancée avec **affichage du tracé en direct pendant le vol via les positions GPS** (ainsi que l’export GPX et la boussole optionnelle) est déjà en cours de développement, mais n’est pas encore totalement optimisée pour être publiée. Elle sera mise en ligne dans une prochaine mise à jour dès qu’elle atteindra le même niveau de légèreté que `LRLite`.

---

## Ce qui a été adapté des scripts de Platy pour les écrans couleur tactiles

Les scripts originaux de Platy (`preflt`, `QFlght`/`WFlght`, `recovr`) ont été conçus pour des écrans noir & blanc 128×64. Leur adaptation sur **radios EdgeTX couleur tactiles (`480×272`, `480×320`, `800×480`, EdgeTX 2.11+ / 3.0 / Lua 5.3)** apporte :

- **Un seul widget tactile unifié** : les 3 écrans réunis en plein écran avec **swipe gauche/droite**, barre d’onglets en bas, molette et touches `PAGE>`/`PAGE<`.
- **Horizon artificiel HD RGB auto-adaptatif** : horizon pleine hauteur (sans boussole superflue), découpage sol à 3 triangles (Sutherland-Hodgman), arc de roulis à tables sin/cos précalculées et rubans défilants vitesse/altitude — calibré automatiquement pour `480×272`, `480×320` et `800×480`.
- **Optimisations EdgeTX Lua 5.3 anti-`CPU limit`** :
  - Respect strict des constantes `FONT_MASK` d’EdgeTX (jamais de `+ BOLD` combiné aux tailles de police).
  - Remplacement de `bit32` par l’**opérateur XOR natif `~` de Lua 5.3** + **encodage QR découpé en 6 mini-phases non bloquantes** + cache des rectangles pré-scalés (**charge CPU QR divisée par 11**, zéro erreur `CPU limit` même sur STM32F429).
  - Zéro allocation de tables/closures par frame, cache de largeur de texte à 2 niveaux et écriture SD regroupée en un seul appel.
- **Calibration réelle Pitch & Roll CRSF Betaflight** : les axes Pitch et Roll sont calibrés sur vrai matériel Betaflight + ELRS + EdgeTX (options `PitchInv` et `RollInv` conservées dans les réglages du widget si un autre contrôleur de vol comme INAV nécessite une inversion).

---

## Mes ajouts personnels

En plus du cœur télémétrique et du moteur QR de Platy, ce fork ajoute plusieurs choix personnels pensés pour les vols Long Range :

1. **Calcul de la vitesse 3D (`3D km/h`)** : calculée en temps réel via `√(GSpd² + (VSpd × 3,6)²)`, empilée proprement sous la vitesse sol (`SOL km/h`). **Appuie sur le bloc vitesse pour inverser** la valeur principale.
2. **Conso batterie & puissances RF/VTX** : ajout de la **capacité consommée (`mAh`)**, de la **puissance TX (`mW`)** et de la **puissance VTX (`mW`/`W`)** (capteur auto `VtxP`/`VTXP`/`VTX`, ou sélection tactile `25mW → 2.5W`).
3. **Pop-up `RETOUR A LA BASE` (RTH)** : dès l’enclenchement du switch RTH / GPS Rescue (détecté via `FM`), un pop-up d’alerte s’affiche 4 secondes avec distance base, altitude, batterie et bouton `OK (MASQUER)`, accompagné d’un badge `RTH ACTIF` clignotant.
4. **Sauvegarde des 30 dernières secondes GPS en mode Éco-CPU (écriture SD uniquement à la perte du lien)** :
   - En vol, les **30 dernières secondes GPS** (`1 point/seconde`, la plus récente écrase celle d’il y a 30 s) restent **100 % en RAM** : **0 écriture SD et 0 calcul de QR code pendant le vol**.
   - **Au moment exact de la perte du lien radio** (crash, failsafe ou débranchement LiPo), les 30 positions sont sauvegardées en 1 seule écriture sur la carte SD (`/LOGS/LR_30S/last30s.csv`, repli `/LOGS/lr_last30s.csv`) et le QR code Google Maps se génère automatiquement.
   - Survit au redémarrage de la radio et permet de remonter seconde par seconde (`-5s`, `-1s`, `+1s`, `ACTU`, ou clic sur la barre chronologique) si le dernier paquet a été perdu derrière un obstacle.
5. **7 thèmes couleurs des gimbals RadioMaster AG02** : assortis à tes gimbals en un clic (`OR`, `ROUGE`, `NOIR` N&B, `BLEU`, `VERT`, `VIOLET`, `ORANGE`), mémorisés sur la carte SD.
6. **Boussole / Magnétomètre activable en 1 clic (`BOUSSOLE ON` / `OFF`)** : **désactivée par défaut** pour garder un horizon pleine hauteur ultra-léger — active ou coupe-la en **un clic sur le bouton `BOUSSOLE` en Page 1 (`PREVOL`)** (mémorisé après reboot, ou via `HasMag` dans les paramètres) pour afficher un ruban de cap défilant (`N / E / S / O`) avec flèche de direction de la base (`▲`) au-dessus de l’horizon.

---

## Aperçu des écrans

### Les 7 couleurs des gimbals AG02 RadioMaster

<p align="center">
  <img src="img/ag02_themes.png" alt="7 thèmes couleurs AG02 RadioMaster : Or, Rouge, Noir, Bleu, Vert, Violet, Orange">
</p>

### Page 1 — Prévol (`1 PREVOL` / `1 PREFLT`)

Vérifie en un coup d’œil ton lien ELRS (`mW TX`, antennes true-diversity `ANT 1` / `ANT 2`, `PUISS VTX`, `LQ`, `SNR`), tes batteries (`BATT DRONE`, `A`, `mAh`, `BAT RADIO`) et ton signal GPS (`SATELLITES`, `LAT/LON`, `BASE VERROUILLEE`, mémoire `30s`).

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
- **À la perte du lien radio / après reboot** : sauvegarde instantanée sur la SD et affichage automatique du QR code Google Maps (`190 px` en 480×272, `225 px` en 480×320, `345 px` en 800×480). Navigation tactile sur les 30 dernières secondes (`-5s`, `-1s`, `+1s`, `ACTU`, barre chronologique).

<p align="center">
  <img src="img/screen_qr_30s.png" alt="Page 3 Mémoire 30s en vol et QR Code Google Maps en cas de perte de lien">
</p>

---

## Installation (Radios EdgeTX 2.11+ / 3.0 Couleur)

### Prérequis
- Toute radio EdgeTX à écran couleur tactile paysage (**`480×272`**, **`480×320`** ou **`800×480`**) sous **EdgeTX 2.11+ / 3.0** (Lua 5.3).
- Lien **ExpressLRS / CRSF** avec télémétrie activée dans Betaflight ou INAV (testé en **150 Hz 2.4 GHz** avec **RP4TD** et **XR4**).

### Étapes
1. **Choisis ta langue** : dossier **`FR/`** (100 % Français) ou **`EN/`** (100 % Anglais).
2. **Copie le dossier `LRLite`** dans `/WIDGETS/` sur la carte SD de ta radio :
   - `/WIDGETS/LRLite/main.lua`
   - `/WIDGETS/LRLite/lib_qr.lua`
3. **Découvre les capteurs de télémétrie** : branche ton drone avec GPS actif → sur ta radio, va dans **Modèle (`MDL`) → Télémétrie → Découvrir nouveaux capteurs**. Les capteurs manquants affichent simplement `--` sans bloquer le reste.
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
| **Activer / couper la Boussole (Mag)** | Clic sur **`BOUSSOLE OFF` / `BOUSSOLE ON`** en page 1 *(mémorisé au reboot)* | — |
| **Changer la puissance VTX manuelle** | Clic sur `PUISS VTX` (page 1) ou carte `TX/VTX` (page 2) *(si pas de capteur VTX)* | — |
| **Parcourir les 30 dernières sec GPS** | Clic sur `-5s`, `-1s`, `+1s`, `ACTU` ou directement sur la barre 30 segments | Molette en page 3 (`ENTREE` → `ACTU`) |
| **Générer le QR code en live** | Clic sur **`GENERER QR`** en page 3 *(auto dès perte du lien)* | — |
| **Masquer le Pop-up RTH** | Clic sur **`OK (MASQUER)`** *(disparaît seul après 4 s ; clic sur `RTH ACTIF` pour le rouvrir)* | — |
| **Changer de langue (`FR` ↔ `EN`)** | Remplace `/WIDGETS/LRLite` par `FR/LRLite` ou `EN/LRLite` *(ou change `LANG_CODE` ligne 23 de `main.lua`)* | — |

---

## Performances & charge CPU

EdgeTX limite chaque appel `refresh()` à **20 000 instructions Lua VM** (`MAX_INSTRUCTIONS`). Tous les écrans de `LRLite` ont été mesurés sur **`480×272`**, **`480×320`** et **`800×480`** dans un environnement strict EdgeTX Lua 5.3 (`bit32 = nil`, `load = nil`) — pic à **≤ 39,0 %** sur les 3 résolutions :

<p align="center">
  <img src="img/cpu_benchmark.png" alt="Benchmark charge CPU EdgeTX Lua 5.3 pour LRLite">
</p>

- **0 écriture carte SD pendant le vol** — l’écriture ne se déclenche qu’à la perte du lien radio.
- **0 calcul QR en vol** — l’encodeur 6 phases ne tourne qu’en cas de perte lien, consultation de l’historique ou clic manuel.
- **Sécurité** : sous EdgeTX, les widgets Lua tournent dans une tâche de priorité inférieure au mixeur RC, sans jamais retarder les sticks ni la liaison radio.

---

## Crédits

- **Projet d’origine & algorithmes** : [Platy's Long Range LUAs](https://github.com/platy4/platys-long-range-luas) (`preflt`, `QFlght`/`WFlght`, `recovr` — conventions télémétrie CRSF, concept d’horizon Quad `-30°` et tables QR V3 ECC-M).
- **Inspirations amont** : [INAV LuaTelemetry](https://github.com/iNavFlight/LuaTelemetry) & [alufers' EdgeTX GPS QR code](https://github.com/alufers/edgetx-gps-qrcode).
