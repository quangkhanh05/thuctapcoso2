library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_top_lcd_i2c1 is
end tb_top_lcd_i2c1;

architecture Behavioral of tb_top_lcd_i2c1 is

    signal clk     : std_logic := '0';
    signal btn_rst : std_logic := '1';
    signal scl     : std_logic;
    signal sda     : std_logic;
    signal led     : std_logic_vector(1 downto 0);

    -- Tin hieu mo phong Slave PCF8574
    signal slave_ack  : std_logic := '0';
    signal in_frame   : std_logic := '0';
    signal bit_idx    : integer range 0 to 15 := 0;
    signal byte_cnt   : integer := 0;
    signal rx_byte    : std_logic_vector(7 downto 0) := (others => '0');
    signal addr_match : std_logic := '0';

    -- Tin hieu giai ma nguoc 4-bit LCD
    signal prev_en    : std_logic := '0';
    signal nib_phase  : std_logic := '0';
    signal high_nib   : std_logic_vector(3 downto 0) := (others => '0');

begin

    -- Giam thoi gian cho de mo phong nhanh (khong anh huong khi nap kit)
    uut : entity work.top_lcd_i2c1
        generic map (
            PWR_WAIT_CYC => 50,
            CMD_WAIT_CYC => 20,
            CHR_WAIT_CYC => 10
        )
        port map (
            clk     => clk,
            btn_rst => btn_rst,
            scl     => scl,
            sda     => sda,
            led     => led
        );

    -- Xung nhip he thong 100 MHz (chu ky 10 ns)
    clk <= not clk after 5 ns;

    -- Mo phong dien tro keo len (Open-Drain) tren bus I2C
    scl <= 'H';
    sda <= '0' when slave_ack = '1' else 'H';

    -- Gia lap chip PCF8574 (dia chi 0x27 -> byte ghi 0x4E) va gom chuoi LCD
    process(scl, sda)
        variable full_byte : std_logic_vector(7 downto 0);
        variable line_buf  : string(1 to 16) := (others => ' ');
        variable char_pos  : integer range 0 to 16 := 0;
        variable line_num  : integer range 0 to 2 := 0;
    begin
        if falling_edge(sda) and (to_X01(scl) = '1') then
            in_frame   <= '1';
            bit_idx    <= 0;
            byte_cnt   <= 0;
            addr_match <= '0';
            slave_ack  <= '0';

        elsif rising_edge(sda) and (to_X01(scl) = '1') then
            in_frame   <= '0';
            slave_ack  <= '0';

        elsif rising_edge(scl) and in_frame = '1' then
            if bit_idx < 8 then
                rx_byte(7 - bit_idx) <= to_X01(sda);
            end if;
            bit_idx <= bit_idx + 1;

        elsif falling_edge(scl) and in_frame = '1' then
            if bit_idx = 8 then
                if byte_cnt = 0 then
                    if rx_byte = x"4E" then
                        addr_match <= '1';
                        slave_ack  <= '1';
                    else
                        addr_match <= '0';
                        slave_ack  <= '0';
                    end if;
                elsif addr_match = '1' then
                    slave_ack <= '1';
                end if;

            elsif bit_idx = 9 then
                slave_ack <= '0';
                bit_idx   <= 0;

                if byte_cnt > 0 and addr_match = '1' then
                    if prev_en = '1' and rx_byte(2) = '0' then
                        if nib_phase = '0' then
                            high_nib  <= rx_byte(7 downto 4);
                            nib_phase <= '1';
                        else
                            full_byte := high_nib & rx_byte(7 downto 4);
                            nib_phase <= '0';

                            if rx_byte(0) = '0' then
                                if full_byte = x"80" then
                                    line_num := 1;
                                    char_pos := 0;
                                    line_buf := (others => ' ');
                                elsif full_byte = x"C0" then
                                    line_num := 2;
                                    char_pos := 0;
                                    line_buf := (others => ' ');
                                end if;
                            else
                                if char_pos < 16 then
                                    char_pos := char_pos + 1;
                                    line_buf(char_pos) := character'val(to_integer(unsigned(full_byte)));
                                    if char_pos = 16 then
                                        report ">>> [LCD Dong " & integer'image(line_num) & "]: """ & line_buf & """"
                                            severity note;
                                    end if;
                                end if;
                            end if;
                        end if;
                    end if;
                    prev_en <= rx_byte(2);
                end if;

                byte_cnt <= byte_cnt + 1;
            end if;
        end if;
    end process;

    stim_proc : process
    begin
        btn_rst <= '1';
        wait for 100 ns;
        btn_rst <= '0';

        wait until led(0) = '1' for 25 ms;
        wait for 10 us;

        if led(0) = '1' and led(1) = '0' then
            report "========================================================" severity note;
            report "KET QUA: THANH CONG! Da gui xong 2 dong, khong loi NACK." severity note;
            report "========================================================" severity note;
        else
            report "KET QUA: LOI! led(0)=" & std_logic'image(led(0)) &
                   ", led(1)=" & std_logic'image(led(1)) severity error;
        end if;

        assert false report "Ket thuc mo phong." severity failure;
        wait;
    end process;

end Behavioral;