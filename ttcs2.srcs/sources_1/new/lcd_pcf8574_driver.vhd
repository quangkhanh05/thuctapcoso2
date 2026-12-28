library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity lcd_pcf8574_driver is
    Generic (
        LCD_ADDR     : std_logic_vector(6 downto 0) := "0100111"; -- 0x27
        PWR_WAIT_CYC : integer := 5_000_000; -- 50 ms @ 100 MHz
        CMD_WAIT_CYC : integer := 500_000;   -- 5 ms  @ 100 MHz
        CHR_WAIT_CYC : integer := 10_000     -- 100 us @ 100 MHz
    );
    Port (
        clk       : in  STD_LOGIC;
        rst       : in  STD_LOGIC;
        i2c_ready : in  STD_LOGIC;
        cmd_valid : out STD_LOGIC;
        cmd       : out STD_LOGIC_VECTOR(1 downto 0);
        din       : out STD_LOGIC_VECTOR(7 downto 0);
        done      : out STD_LOGIC
    );
end lcd_pcf8574_driver;

architecture Behavioral of lcd_pcf8574_driver is

    constant C_START : std_logic_vector(1 downto 0) := "00";
    constant C_WRITE : std_logic_vector(1 downto 0) := "01";
    constant C_STOP  : std_logic_vector(1 downto 0) := "10";

    constant LAST_IDX : integer := 41;
    type rom_type is array (0 to LAST_IDX) of std_logic_vector(8 downto 0);

    constant ROM : rom_type := (
        -- Khởi tạo chuẩn HD44780 (4 lệnh 0..3 chỉ gửi 4 bit cao)
        0  => '0' & x"30", -- Lần 1: ép 8-bit
        1  => '0' & x"30", -- Lần 2: ép 8-bit
        2  => '0' & x"30", -- Lần 3: ép 8-bit
        3  => '0' & x"20", -- Chuyển sang chế độ 4-bit
        4  => '0' & x"28", -- 4-bit, 2 dòng, font 5x8
        5  => '0' & x"0C", -- Bật hiển thị, tắt con trỏ
        6  => '0' & x"06", -- Tự tăng con trỏ
        7  => '0' & x"01", -- Xóa màn hình

        -- Dòng 1 (0x80): "ARTY A7-35T FPGA"
        8  => '0' & x"80",
        9  => '1' & x"41", 10 => '1' & x"52", 11 => '1' & x"54", 12 => '1' & x"59",
        13 => '1' & x"20", 14 => '1' & x"41", 15 => '1' & x"37", 16 => '1' & x"2D",
        17 => '1' & x"33", 18 => '1' & x"35", 19 => '1' & x"54", 20 => '1' & x"20",
        21 => '1' & x"46", 22 => '1' & x"50", 23 => '1' & x"47", 24 => '1' & x"41",

        -- Dòng 2 (0xC0): "I2C LCD PCF8574 "
        25 => '0' & x"C0",
        26 => '1' & x"49", 27 => '1' & x"32", 28 => '1' & x"43", 29 => '1' & x"20",
        30 => '1' & x"4C", 31 => '1' & x"43", 32 => '1' & x"44", 33 => '1' & x"20",
        34 => '1' & x"50", 35 => '1' & x"43", 36 => '1' & x"46", 37 => '1' & x"38",
        38 => '1' & x"35", 39 => '1' & x"37", 40 => '1' & x"34", 41 => '1' & x"20"
    );

    type state_type is (
        S_PWR_WAIT, S_SEND_ST, S_SEND_ADDR,
        S_SEND_NIB, S_SEND_STP, S_BYTE_WAIT, S_DONE
    );
    signal st          : state_type := S_PWR_WAIT;
    signal dly_cnt     : integer range 0 to PWR_WAIT_CYC := 0;
    signal idx         : integer range 0 to LAST_IDX := 0;
    signal nib_step    : integer range 0 to 3 := 0;
    signal cmd_valid_r : std_logic := '0';

    signal cur_word    : std_logic_vector(8 downto 0);
    signal rs          : std_logic;
    signal nib_data    : std_logic_vector(3 downto 0);
    signal en_bit      : std_logic;
    signal pcf_byte    : std_logic_vector(7 downto 0);
    signal wait_target : integer range 0 to CMD_WAIT_CYC;

begin

    cmd_valid <= cmd_valid_r;

    cur_word <= ROM(idx);
    rs       <= cur_word(8);
    nib_data <= cur_word(7 downto 4) when (nib_step = 0 or nib_step = 1) else cur_word(3 downto 0);
    en_bit   <= '1' when (nib_step = 0 or nib_step = 2) else '0';

    pcf_byte    <= nib_data & '1' & en_bit & '0' & rs;
    wait_target <= CMD_WAIT_CYC when idx <= 7 else CHR_WAIT_CYC;

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                st          <= S_PWR_WAIT;
                dly_cnt     <= 0;
                idx         <= 0;
                nib_step    <= 0;
                cmd_valid_r <= '0';
                cmd         <= C_START;
                din         <= (others => '0');
                done        <= '0';
            else
                cmd_valid_r <= '0';

                case st is
                    when S_PWR_WAIT =>
                        if dly_cnt < PWR_WAIT_CYC then
                            dly_cnt <= dly_cnt + 1;
                        else
                            dly_cnt <= 0;
                            st      <= S_SEND_ST;
                        end if;

                    when S_SEND_ST =>
                        if i2c_ready = '1' and cmd_valid_r = '0' then
                            cmd         <= C_START;
                            cmd_valid_r <= '1';
                            st          <= S_SEND_ADDR;
                        end if;

                    when S_SEND_ADDR =>
                        if i2c_ready = '1' and cmd_valid_r = '0' then
                            cmd         <= C_WRITE;
                            din         <= LCD_ADDR & '0';
                            cmd_valid_r <= '1';
                            nib_step    <= 0;
                            st          <= S_SEND_NIB;
                        end if;

                    when S_SEND_NIB =>
                        if i2c_ready = '1' and cmd_valid_r = '0' then
                            cmd         <= C_WRITE;
                            din         <= pcf_byte;
                            cmd_valid_r <= '1';
                            if nib_step = 3 or (idx <= 3 and nib_step = 1) then
                                st <= S_SEND_STP;
                            else
                                nib_step <= nib_step + 1;
                            end if;
                        end if;

                    when S_SEND_STP =>
                        if i2c_ready = '1' and cmd_valid_r = '0' then
                            cmd         <= C_STOP;
                            cmd_valid_r <= '1';
                            dly_cnt     <= 0;
                            st          <= S_BYTE_WAIT;
                        end if;

                    when S_BYTE_WAIT =>
                        if i2c_ready = '1' then
                            if dly_cnt < wait_target then
                                dly_cnt <= dly_cnt + 1;
                            else
                                if idx = LAST_IDX then
                                    st <= S_DONE;
                                else
                                    idx <= idx + 1;
                                    st  <= S_SEND_ST;
                                end if;
                            end if;
                        end if;

                    when S_DONE =>
                        done <= '1';
                end case;
            end if;
        end if;
    end process;

end Behavioral;