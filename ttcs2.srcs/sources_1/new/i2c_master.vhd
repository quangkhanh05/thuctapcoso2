library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity i2c_master is
    Generic (
        CLK_HZ : integer := 100_000_000;
        I2C_HZ : integer := 100_000
    );
    Port (
        clk       : in  STD_LOGIC;
        rst       : in  STD_LOGIC;
        cmd_valid : in  STD_LOGIC;
        cmd       : in  STD_LOGIC_VECTOR(1 downto 0);
        din       : in  STD_LOGIC_VECTOR(7 downto 0);
        rd_nack   : in  STD_LOGIC;
        ready     : out STD_LOGIC;
        dout      : out STD_LOGIC_VECTOR(7 downto 0);
        ack_err   : out STD_LOGIC;
        scl_i     : in  STD_LOGIC;
        sda_i     : in  STD_LOGIC;
        scl_oe    : out STD_LOGIC;
        sda_oe    : out STD_LOGIC
    );
end i2c_master;

architecture Behavioral of i2c_master is

    constant DIV : integer := CLK_HZ / (I2C_HZ * 4);

    constant C_START : std_logic_vector(1 downto 0) := "00";
    constant C_WRITE : std_logic_vector(1 downto 0) := "01";
    constant C_STOP  : std_logic_vector(1 downto 0) := "10";
    constant C_READ  : std_logic_vector(1 downto 0) := "11";

    type state_type is (IDLE, START, WR, WACK, RD, RACK, STP);
    signal st : state_type := IDLE;

    signal scl_r : std_logic := '1';
    signal sda_r : std_logic := '1';

    signal scl_q : std_logic_vector(1 downto 0) := "11";
    signal sda_q : std_logic_vector(1 downto 0) := "11";
    signal scl_s : std_logic;
    signal sda_s : std_logic;

    signal stall : std_logic;
    signal cnt   : integer range 0 to DIV := 0;
    signal tick  : std_logic;

    signal ph     : integer range 0 to 3 := 0;
    signal bitc   : integer range 0 to 7 := 0;
    signal sh     : std_logic_vector(7 downto 0) := (others => '0');
    signal nack_r : std_logic := '0';

begin

    scl_oe <= not scl_r;
    sda_oe <= not sda_r;
    ready  <= '1' when st = IDLE else '0';

    process(clk)
    begin
        if rising_edge(clk) then
            scl_q <= scl_q(0) & scl_i;
            sda_q <= sda_q(0) & sda_i;
        end if;
    end process;

    scl_s <= scl_q(1);
    sda_s <= sda_q(1);
    stall <= scl_r and (not scl_s);
    tick  <= '1' when cnt = DIV - 1 else '0';

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' or tick = '1' then
                cnt <= 0;
            elsif stall = '0' then
                cnt <= cnt + 1;
            end if;
        end if;
    end process;

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                st      <= IDLE;
                ph      <= 0;
                bitc    <= 0;
                sh      <= (others => '0');
                nack_r  <= '0';
                scl_r   <= '1';
                sda_r   <= '1';
                ack_err <= '0';
                dout    <= (others => '0');
            elsif st = IDLE then
                if cmd_valid = '1' then
                    ph   <= 0;
                    bitc <= 7;
                    case cmd is
                        when C_START =>
                            st      <= START;
                            ack_err <= '0';
                        when C_WRITE =>
                            st <= WR;
                            sh <= din;
                        when C_STOP =>
                            st <= STP;
                        when C_READ =>
                            st     <= RD;
                            nack_r <= rd_nack;
                        when others =>
                            st <= IDLE;
                    end case;
                end if;
            elsif tick = '1' then
                if ph = 3 then
                    ph <= 0;
                else
                    ph <= ph + 1;
                end if;

                case st is
                    when START =>
                        case ph is
                            when 0 => sda_r <= '1';
                            when 1 => scl_r <= '1';
                            when 2 => sda_r <= '0';
                            when 3 => scl_r <= '0'; st <= IDLE;
                        end case;

                    when WR =>
                        case ph is
                            when 0 => scl_r <= '0'; sda_r <= sh(7);
                            when 1 => scl_r <= '1';
                            when 2 => null;
                            when 3 =>
                                scl_r <= '0';
                                sh    <= sh(6 downto 0) & '0';
                                if bitc = 0 then
                                    st <= WACK;
                                else
                                    bitc <= bitc - 1;
                                end if;
                        end case;

                    when WACK =>
                        case ph is
                            when 0 => scl_r <= '0'; sda_r <= '1';
                            when 1 => scl_r <= '1';
                            when 2 => if sda_s = '1' then ack_err <= '1'; end if;
                            when 3 => scl_r <= '0'; st <= IDLE;
                        end case;

                    when RD =>
                        case ph is
                            when 0 => scl_r <= '0'; sda_r <= '1';
                            when 1 => scl_r <= '1';
                            when 2 => sh <= sh(6 downto 0) & sda_s;
                            when 3 =>
                                scl_r <= '0';
                                if bitc = 0 then
                                    dout <= sh;
                                    st   <= RACK;
                                else
                                    bitc <= bitc - 1;
                                end if;
                        end case;

                    when RACK =>
                        case ph is
                            when 0 => scl_r <= '0'; sda_r <= nack_r;
                            when 1 => scl_r <= '1';
                            when 2 => null;
                            when 3 => scl_r <= '0'; st <= IDLE;
                        end case;

                    when STP =>
                        case ph is
                            when 0 => scl_r <= '0'; sda_r <= '0';
                            when 1 => scl_r <= '1';
                            when 2 => sda_r <= '1';
                            when 3 => st <= IDLE;
                        end case;

                    when others =>
                        st <= IDLE;
                end case;
            end if;
        end if;
    end process;

end Behavioral;