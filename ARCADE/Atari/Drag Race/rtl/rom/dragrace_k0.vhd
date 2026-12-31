library ieee;
use ieee.std_logic_1164.all,ieee.numeric_std.all;

entity dragrace_k0 is
port (
	clk  : in  std_logic;
	addr : in  std_logic_vector(8 downto 0);
	data : out std_logic_vector(7 downto 0)
);
end entity;

architecture prom of dragrace_k0 is
	type rom is array(0 to  511) of std_logic_vector(7 downto 0);
	signal rom_data: rom := (
		X"00",X"0F",X"3F",X"7C",X"F8",X"F0",X"F0",X"F0",X"F0",X"F8",X"F8",X"FC",X"7E",X"3F",X"0F",X"00",
		X"00",X"E0",X"F8",X"7C",X"3C",X"00",X"00",X"FC",X"FC",X"3C",X"3C",X"3C",X"3C",X"FC",X"FC",X"00",
		X"00",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"FF",X"FF",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"00",
		X"00",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"FC",X"FC",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"00",
		X"00",X"FF",X"FF",X"0F",X"0F",X"0F",X"0F",X"0F",X"0F",X"0F",X"0F",X"0F",X"0F",X"FF",X"FF",X"00",
		X"00",X"F0",X"F0",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"F0",X"F0",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"F0",X"F0",X"F0",X"F8",X"7F",X"1F",X"00",
		X"00",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"7C",X"F8",X"E0",X"00",
		X"00",X"F0",X"F0",X"F0",X"F1",X"F3",X"F7",X"FF",X"FF",X"FF",X"FF",X"F7",X"F3",X"F1",X"F0",X"00",
		X"00",X"3C",X"7C",X"F8",X"F0",X"E0",X"C0",X"80",X"00",X"80",X"C0",X"E0",X"F0",X"F8",X"FC",X"00",
		X"00",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"FF",X"FF",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"FC",X"FC",X"00",
		X"00",X"E0",X"F0",X"F8",X"FC",X"FF",X"FF",X"FF",X"FF",X"F7",X"F3",X"F0",X"F0",X"F0",X"F0",X"00",
		X"00",X"1C",X"3C",X"7C",X"FC",X"FC",X"FC",X"FC",X"FC",X"BC",X"3C",X"3C",X"3C",X"3C",X"3C",X"00",
		X"00",X"E0",X"F0",X"F8",X"FC",X"FE",X"FF",X"FF",X"F7",X"F3",X"F1",X"F0",X"F0",X"F0",X"F0",X"00",
		X"00",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"BC",X"FC",X"FC",X"FC",X"FC",X"7C",X"3C",X"1C",X"00",
		X"00",X"00",X"00",X"03",X"0F",X"1F",X"1F",X"3F",X"3F",X"3F",X"1F",X"1F",X"0F",X"03",X"00",X"00",
		X"00",X"00",X"00",X"80",X"E0",X"F0",X"F0",X"F8",X"F8",X"F8",X"F0",X"F0",X"E0",X"80",X"00",X"00",
		X"00",X"FF",X"FF",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"FF",X"FF",X"F0",X"F0",X"F0",X"F0",X"00",
		X"00",X"E0",X"F8",X"FC",X"7C",X"3C",X"3C",X"3C",X"7C",X"F8",X"E0",X"00",X"00",X"00",X"00",X"00",
		X"00",X"1F",X"7F",X"F8",X"F0",X"F0",X"F0",X"F0",X"F0",X"F3",X"F3",X"F9",X"FC",X"7F",X"1F",X"00",
		X"00",X"E0",X"F8",X"FC",X"7C",X"3C",X"3C",X"3C",X"3C",X"BC",X"FC",X"F8",X"F8",X"FC",X"DC",X"00",
		X"00",X"FF",X"FF",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"FF",X"FF",X"F3",X"F1",X"F0",X"F0",X"00",
		X"00",X"E0",X"F8",X"FC",X"7C",X"3C",X"3C",X"7C",X"F8",X"F0",X"C0",X"E0",X"F0",X"F8",X"7C",X"00",
		X"00",X"1F",X"7F",X"F8",X"F0",X"F8",X"FF",X"7F",X"1F",X"01",X"00",X"F0",X"F8",X"7F",X"1F",X"00",
		X"00",X"C0",X"F0",X"78",X"38",X"00",X"C0",X"F0",X"F8",X"FC",X"3C",X"3C",X"7C",X"F8",X"E0",X"00",
		X"00",X"FF",X"FF",X"07",X"07",X"07",X"07",X"07",X"07",X"07",X"07",X"07",X"07",X"07",X"07",X"00",
		X"00",X"FC",X"FC",X"80",X"80",X"80",X"80",X"80",X"80",X"80",X"80",X"80",X"80",X"80",X"80",X"00",
		X"00",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F8",X"FC",X"7F",X"BF",X"00",
		X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"7C",X"FC",X"FC",X"BC",X"00",
		X"00",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F0",X"F8",X"7C",X"3F",X"1F",X"0F",X"07",X"03",X"00",
		X"00",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"3C",X"7C",X"F8",X"F0",X"E0",X"C0",X"80",X"00",X"00");
begin
process(clk)
begin
	if rising_edge(clk) then
		data <= rom_data(to_integer(unsigned(addr)));
	end if;
end process;
end architecture;
