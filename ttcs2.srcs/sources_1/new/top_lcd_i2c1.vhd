library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity top_lcd_i2c1 is
    Generic (
        PWR_WAIT_CYC : integer := 5_000_000;
        CMD_WAIT_CYC : integer := 500_000;
        CHR_WAIT_CYC : integer := 10_000
    );
    Port (
        clk     : in    STD_LOGIC;                    -- E3 (100 MHz)
        btn_rst : in    STD_LOGIC;                    -- D9 (BTN0 - tích cực mức cao)
        scl     : inout STD_LOGIC;                    -- G13 (Pmod JA1)
        sda     : inout STD_LOGIC;                    -- B11 (Pmod JA2)
        led     : out   STD_LOGIC_VECTOR(1 downto 0)  -- H5 (LD4), J5 (LD5)
    );
end top_lcd_i2c1;

architecture Behavioral of top_lcd_i2c1 is

    signal scl_i, sda_i   : std_logic;
    signal scl_oe, sda_oe : std_logic;

    signal cmd_valid : std_logic;
    signal cmd       : std_logic_vector(1 downto 0);
    signal din       : std_logic_vector(7 downto 0);
    signal i2c_ready : std_logic;
    signal ack_err   : std_logic;
    signal lcd_done  : std_logic;

    signal ack_err_latch : std_logic := '0';

begin

    scl   <= '0' when scl_oe = '1' else 'Z';
    sda   <= '0' when sda_oe = '1' else 'Z';
    scl_i <= scl;
    sda_i <= sda;

    process(clk)
    begin
        if rising_edge(clk) then
            if btn_rst = '1' then
                ack_err_latch <= '0';
            elsif ack_err = '1' then
                ack_err_latch <= '1';
            end if;
        end if;
    end process;

    led(0) <= lcd_done;
    led(1) <= ack_err_latch;

    u_lcd : entity work.lcd_pcf8574_driver
        generic map (
            LCD_ADDR     => "0100111", -- 0x27 (Đổi thành "0111111" cho 0x3F nếu dùng PCF8574A)
            PWR_WAIT_CYC => PWR_WAIT_CYC,
            CMD_WAIT_CYC => CMD_WAIT_CYC,
            CHR_WAIT_CYC => CHR_WAIT_CYC
        )
        port map (
            clk       => clk,
            rst       => btn_rst,
            i2c_ready => i2c_ready,
            cmd_valid => cmd_valid,
            cmd       => cmd,
            din       => din,
            done      => lcd_done
        );

    u_i2c : entity work.i2c_master
        generic map (
            CLK_HZ => 100_000_000,
            I2C_HZ => 100_000
        )
        port map (
            clk       => clk,
            rst       => btn_rst,
            cmd_valid => cmd_valid,
            cmd       => cmd,
            din       => din,
            rd_nack   => '1',
            ready     => i2c_ready,
            dout      => open,
            ack_err   => ack_err,
            scl_i     => scl_i,
            sda_i     => sda_i,
            scl_oe    => scl_oe,
            sda_oe    => sda_oe
        );

end Behavioral;