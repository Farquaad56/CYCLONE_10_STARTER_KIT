# Horloge carte 50 MHz
create_clock -name sys_clk -period 20.000 [get_ports {sys_clk}]

# 25,2 MHz et 126 MHz issues de la PLL
derive_pll_clocks
derive_clock_uncertainty

# Horloge audio 48 kHz (registre diviseur dans le domaine pixel)
create_clock -name clk_audio -period 20833.333 [get_registers {clk_audio}]
set_clock_groups -asynchronous -group [get_clocks {clk_audio}]

# Boutons et LED : asynchrones
set_false_path -from [get_ports {sys_rst_n key_1}]
set_false_path -to   [get_ports {led_1}]
