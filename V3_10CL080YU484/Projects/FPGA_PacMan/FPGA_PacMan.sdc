# FPGA_PacMan - contraintes de timing

# Horloge carte 50 MHz
create_clock -name sys_clk -period 20.000 [get_ports {sys_clk}]

# PLL : 24,615 MHz (jeu), 25,2 MHz et 126 MHz (HDMI)
derive_pll_clocks
derive_clock_uncertainty

# Horloge audio 48 kHz (registre diviseur dans le domaine pixel)
create_clock -name clk_audio -period 20833.333 [get_registers {clk_audio}]

# Les domaines jeu, HDMI et audio sont independants : les passages se font par
# le tampon d'image double horloge et par des doubles bascules.
set_clock_groups -asynchronous \
    -group [get_clocks {*u_pll_game*}] \
    -group [get_clocks {*u_pll_hdmi*}] \
    -group [get_clocks {clk_audio}]

# Boutons, manettes et LED : signaux lents, asynchrones
set_false_path -from [get_ports {sys_rst_n key_1 btn_*}]
set_false_path -from [get_ports {ps2a_miso ps2b_miso}]
set_false_path -to   [get_ports {led_1 ps2a_cs_n ps2a_mosi ps2a_sclk ps2b_cs_n ps2b_mosi ps2b_sclk seg_n[*] seg_dig[*]}]

# Carte SD : SPI a 12 MHz au plus, sorties et entree registrees ; MISO est lu une
# demi-periode SCK entiere apres le front de la carte (voir rtl/menu/sd_spi.sv)
set_false_path -from [get_ports {sd_miso sd_cd}]
set_false_path -to   [get_ports {sd_cs_n sd_sck sd_mosi}]
