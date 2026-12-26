
set_property -dict {PACKAGE_PIN E3  IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -period 10.000 -name sys_clk [get_ports clk]

set_property -dict {PACKAGE_PIN D9  IOSTANDARD LVCMOS33} [get_ports btn_rst]

set_property -dict {PACKAGE_PIN G13 IOSTANDARD LVCMOS33 PULLUP true} [get_ports scl]
set_property -dict {PACKAGE_PIN B11 IOSTANDARD LVCMOS33 PULLUP true} [get_ports sda]

set_property -dict {PACKAGE_PIN H5  IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN J5  IOSTANDARD LVCMOS33} [get_ports {led[1]}]