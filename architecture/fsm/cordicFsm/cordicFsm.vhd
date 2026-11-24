library ieee;
use ieee.std_logic_1164.all;

entity FSM is
    port(
        clk     : in std_logic;
        res     : in std_logic;
        s       : in std_logic;
        e       : in std_logic;
        load    : out std_logic;
        en      : out std_logic;
        k_clr   : out std_logic;
        k_inc   : out std_logic;
        done    : out std_logic
    );
end FSM;

architecture behavioral of FSM is
    component register4bit is
        port(
            A       : in std_logic_vector(3 downto 0);
            En      : in std_logic;
            Res     : in std_logic;
            Clk     : in std_logic;
            Data    : out std_logic_vector(3 downto 0)
        );
    end component;
    signal  q1,q0   : std_logic;
    signal  d1,d0   : std_logic;
    signal  iter    : std_logic;
    signal  reg_in  : std_logic_vector(3 downto 0);
    signal  reg_out : std_logic_vector(3 downto 0);
    begin
        -- Definisikan nilai input D-FF
        reg_in <= "00" & d1 & d0;
        u_state : register4bit
        port map(
            A       => reg_in,
            En      => '1',
            Res     => res,
            Clk     => clk,
            Data    => reg_out
        );

        iter <= (NOT q1) AND q0;
        d1 <= (iter AND e) OR (q1 AND s);
        d0 <= s OR iter;

        q1 <= reg_out(1);
        q0 <= reg_out(0);
        
        en <= ((NOT q1) AND q0) OR ((NOT q1) AND s);
        load <= NOT q0;
        k_clr <= NOT q0;
        k_inc <= (NOT q1) AND q0;
        done <= q1;
end behavioral;

