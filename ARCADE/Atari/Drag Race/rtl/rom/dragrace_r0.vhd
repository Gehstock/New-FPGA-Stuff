library ieee;
use ieee.std_logic_1164.all,ieee.numeric_std.all;

entity dragrace_r0 is
port (
	clk  : in  std_logic;
	addr : in  std_logic_vector(8 downto 0);
	data : out std_logic_vector(7 downto 0)
);
end entity;

architecture prom of dragrace_r0 is
	type rom is array(0 to  511) of std_logic_vector(7 downto 0);
	signal rom_data: rom := (
		X"00",X"F0",X"F0",X"F0",X"F0",X"F3",X"F7",X"FF",X"FF",X"FF",X"FF",X"FC",X"F8",X"F0",X"E0",X"00",
		X"00",X"3C",X"3C",X"3C",X"3C",X"3C",X"BC",X"FC",X"FC",X"FC",X"FC",X"FC",X"7C",X"3C",X"1C",X"00",
		X"00",X"E0",X"F0",X"F8",X"FC",X"7F",X"3F",X"1F",X"0F",X"1F",X"3F",X"7D",X"F8",X"F0",X"E0",X"00",
		X"00",X"1C",X"3C",X"7C",X"F8",X"F0",X"E0",X"C0",X"C0",X"E0",X"F0",X"F8",X"FC",X"7C",X"3C",X"00",
		X"00",X"F0",X"F0",X"F0",X"F8",X"7C",X"3F",X"1F",X"0F",X"07",X"07",X"07",X"07",X"07",X"07",X"00",
		X"00",X"3C",X"3C",X"3C",X"7C",X"F8",X"F0",X"E0",X"C0",X"80",X"80",X"80",X"80",X"80",X"80",X"00",
		X"00",X"FF",X"FF",X"F0",X"01",X"03",X"07",X"0F",X"1F",X"3F",X"7E",X"FC",X"F8",X"FF",X"FF",X"00",
		X"00",X"FC",X"FC",X"FC",X"F8",X"F0",X"E0",X"C0",X"80",X"00",X"00",X"00",X"3C",X"FC",X"FC",X"00",
		X"00",X"07",X"07",X"07",X"07",X"07",X"07",X"07",X"7F",X"3F",X"1F",X"0F",X"07",X"03",X"01",X"00",
		X"00",X"E0",X"E0",X"E0",X"E0",X"E0",X"E0",X"E0",X"FE",X"FC",X"F8",X"F0",X"E0",X"C0",X"80",X"00",
		X"00",X"01",X"03",X"07",X"0F",X"1F",X"3F",X"7F",X"07",X"07",X"07",X"07",X"07",X"07",X"07",X"00",
		X"00",X"80",X"C0",X"E0",X"F0",X"F8",X"FC",X"FE",X"E0",X"E0",X"E0",X"E0",X"E0",X"E0",X"E0",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"60",X"FF",X"60",X"60",X"FF",X"60",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"FF",X"00",X"00",X"FF",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"FF",X"00",X"00",X"FF",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"FF",X"00",X"00",X"FF",X"00",
		X"03",X"03",X"02",X"06",X"07",X"0F",X"0C",X"1C",X"1F",X"18",X"38",X"30",X"70",X"60",X"60",X"E0",
		X"33",X"33",X"49",X"49",X"B6",X"32",X"CC",X"CC",X"30",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"60",X"FF",X"60",X"60",X"FF",X"60",X"60",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"FF",X"00",X"00",X"FF",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"FF",X"00",X"00",X"FF",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"FF",X"00",X"00",X"FF",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"81",X"03",X"06",X"0C",X"18",X"30",X"60",X"C0",X"81",X"03",X"06",X"0C",X"18",X"30",X"60",X"C0",
		X"81",X"03",X"06",X"0C",X"18",X"30",X"60",X"C0",X"81",X"03",X"06",X"0C",X"18",X"30",X"60",X"C0",
		X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",
		X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",X"66",
		X"E3",X"C7",X"8F",X"3F",X"7F",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",
		X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"07",X"0F",X"0F",X"07",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"C0",X"E0",X"E0",X"C0",X"00",
		X"00",X"0E",X"11",X"20",X"23",X"20",X"11",X"0E",X"04",X"04",X"05",X"05",X"06",X"05",X"05",X"00",
		X"00",X"00",X"00",X"00",X"80",X"80",X"00",X"00",X"00",X"00",X"77",X"44",X"66",X"44",X"77",X"00");
begin
process(clk)
begin
	if rising_edge(clk) then
		data <= rom_data(to_integer(unsigned(addr)));
	end if;
end process;
end architecture;
