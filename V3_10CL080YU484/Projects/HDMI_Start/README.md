# HDMI_Start : sortie HDMI 640x480 sur QMTECH Cyclone 10 Starter Kit V3

Projet Quartus Prime Lite 25.1 pour la carte QMTECH Cyclone 10 Starter Kit V3
(FPGA 10CL080YU484C8G), basé sur le cœur open source
[hdl-util/hdmi](https://github.com/hdl-util/hdmi) (SystemVerilog, vrai HDMI avec son).

## Ce que fait le design

- Sortie **640x480 @ 60 Hz** (CEA-861 VIC 1), pixel 25,2 MHz, vrai signal HDMI (InfoFrames + audio).
- **4 mires**, le bouton **KEY1** (P3) passe à la suivante :
  0. barres de couleur 75 % + rampe de gris, **avec une tonalité 1 kHz** à faible volume
  1. dégradés rouge / vert / bleu / gris
  2. damier 32x32 + croix rouge centrale
  3. cadre (gauche rouge, haut vert, droite et bas bleus)
- Bouton **RESET** (P4) : remet la PLL à zéro et revient à la mire 0.
- **LED** (Y4) : clignote quand la PLL est verrouillée.

## Organisation

| Fichier | Rôle |
|---|---|
| `HDMI_Start.qpf` / `.qsf` | projet Quartus, brochage, standards d'E/S |
| `HDMI_Start.sdc` | contraintes de timing |
| `rtl/hdmi_start_top.sv` | top : PLL, reset, bouton, audio, instance `hdmi` |
| `rtl/pll_hdmi.v` | ALTPLL 50 MHz → 25,2 MHz (pixel) et 126 MHz (pixel x5) |
| `rtl/test_pattern.sv` | générateur de mires |
| `hdl-util_hdmi/` | cœur hdl-util/hdmi **non modifié**, avec ses licences |

## Horloges et sortie TMDS

- 50 MHz (G1) → PLL : 25,2 MHz et 126 MHz (VCO 630 MHz).
- Le Cyclone 10 LP n'a pas de sérialiseur dédié. Sous Quartus, le cœur instancie
  `altlvds_tx` avec PLL externe : sérialisation 10:1 en **DDR** (registres DDIO de sortie)
  sur l'horloge 126 MHz, soit 252 Mbit/s par paire. C'est le chemin testé par l'auteur
  du cœur sur l'Arduino MKR Vidor 4000, qui a aussi un Cyclone 10 LP.
- Brochage repris de l'exemple QMTECH `Test13_project_HDMI` et vérifié sur le schéma :
  D2 = AA20/AB20, D1 = AA16/AB16, D0 = AA15/AB15, CLK = AA14/AB14, en `LVDS_E_3R`
  (LVDS émulé : on n'assigne que la broche +, Quartus place la broche −).

## Compiler

1. Ouvrir `HDMI_Start.qpf` dans Quartus Prime **Lite** 25.1.
2. *Processing > Start Compilation* (ou `quartus_sh --flow compile HDMI_Start`).
3. Le fichier `output_files/HDMI_Start.sof` est produit.

Si le Fitter refuse le 10CL080 (« license does not support »), Quartus Lite utilise
encore la licence de Quartus Pro : vider *Tools > License Setup* et les variables
`LM_LICENSE_FILE` / `QUARTUS_LICENSE_FILE`, puis relancer Quartus.

## Programmer

- **En RAM (test)** : brancher le USB-Blaster sur le JTAG, *Tools > Programmer*,
  *Hardware Setup* = USB-Blaster, mode JTAG, *Add File* `output_files/HDMI_Start.sof`, *Start*.
- **En flash (permanent)** : *File > Convert Programming Files*, type `.jic`,
  périphérique EPCQ128, Flash Loader 10CL080Y, ajouter le `.sof` dans *SOF Data*,
  puis programmer le `.jic` dans le Programmer.

Brancher un écran HDMI, alimenter la carte : la mire 0 s'affiche, KEY1 change de mire.

## Licence

Le cœur `hdl-util_hdmi/` est © 2019 Sameer Puri, sous double licence MIT **ou** Apache-2.0
(voir `hdl-util_hdmi/LICENSE-MIT` et `LICENSE-APACHE`, commit d'origine dans `PROVENANCE.txt`).
L'utilisation du protocole HDMI dans un produit commercial peut nécessiter d'être
« HDMI Adopter » ; voir le README du cœur (paramètre `DVI_OUTPUT`).
