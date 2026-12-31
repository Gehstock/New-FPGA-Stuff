library ieee;
use ieee.std_logic_1164.all,ieee.numeric_std.all;

entity dragrace_e0 is
port (
	clk  : in  std_logic;
	addr : in  std_logic_vector(8 downto 0);
	data : out std_logic_vector(7 downto 0)
);
end entity;

architecture prom of dragrace_e0 is
	type rom is array(0 to  511) of std_logic_vector(7 downto 0);
	signal rom_data: rom := (
		X"00",X"3F",X"1E",X"3C",X"FC",X"FC",X"17",X"1F",X"1F",X"10",X"38",X"7C",X"4D",X"6C",X"38",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"9E",X"BC",X"7E",X"7C",X"AC",X"50",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"06",X"09",X"01",X"0C",X"12",X"12",X"0C",X"00",
		X"00",X"3F",X"1E",X"3C",X"FC",X"FC",X"17",X"1F",X"1F",X"10",X"7C",X"7C",X"4D",X"6C",X"7C",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"80",X"9E",X"BC",X"3E",X"7C",X"AC",X"50",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"0F",X"09",X"01",X"1E",X"12",X"12",X"1E",X"00",
		X"3F",X"3E",X"3C",X"3C",X"FC",X"FF",X"17",X"1F",X"1F",X"10",X"1C",X"3E",X"26",X"36",X"1C",X"00",
		X"00",X"00",X"00",X"00",X"00",X"02",X"9C",X"BC",X"FE",X"1E",X"54",X"A8",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"06",X"09",X"09",X"06",X"09",X"09",X"06",X"00",X"00",X"00",X"00",
		X"0E",X"7C",X"3E",X"3C",X"FC",X"F3",X"0F",X"0F",X"0E",X"08",X"0E",X"1B",X"13",X"1F",X"0E",X"00",
		X"00",X"00",X"00",X"03",X"0E",X"9F",X"9E",X"3E",X"2A",X"54",X"50",X"40",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"06",X"09",X"00",X"06",X"09",X"09",X"06",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"7F",X"3E",X"7C",X"FC",X"FC",X"00",X"F0",X"F8",X"FC",X"FC",X"FC",X"7D",X"7C",X"38",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"1E",X"3C",X"FE",X"7C",X"AC",X"50",X"00",X"00",X"00",
		X"00",X"3F",X"1E",X"3C",X"FC",X"FC",X"17",X"9F",X"9F",X"F0",X"FC",X"FC",X"FD",X"FC",X"FC",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"9E",X"BC",X"7E",X"7C",X"AC",X"50",X"00",X"00",X"00",
		X"00",X"3F",X"1E",X"3C",X"3C",X"00",X"00",X"00",X"80",X"FC",X"FC",X"FC",X"FD",X"FC",X"FC",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"1E",X"3C",X"7E",X"7C",X"AC",X"50",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"07",X"07",X"07",X"01",X"03",X"07",X"07",X"1F",X"7F",X"00",
		X"00",X"00",X"0E",X"0E",X"FE",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"00",
		X"00",X"C0",X"E0",X"FC",X"FF",X"FF",X"FF",X"3F",X"1F",X"0F",X"0F",X"0F",X"0F",X"03",X"01",X"00",
		X"00",X"00",X"00",X"00",X"80",X"F0",X"F8",X"FE",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"00",
		X"00",X"3F",X"1F",X"3C",X"FC",X"FC",X"17",X"1F",X"1F",X"10",X"38",X"7C",X"4D",X"6C",X"39",X"01",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"80",X"80",X"47",X"38",X"0C",X"50",X"06",X"AE",X"6D",
		X"00",X"7F",X"3E",X"7E",X"FC",X"FC",X"17",X"1F",X"1F",X"10",X"38",X"7C",X"4D",X"6C",X"38",X"00",
		X"00",X"00",X"00",X"00",X"04",X"0C",X"18",X"B2",X"98",X"7E",X"7C",X"AC",X"40",X"00",X"00",X"00",
		X"00",X"3F",X"1E",X"3C",X"FC",X"FC",X"17",X"1F",X"1F",X"10",X"38",X"7C",X"4D",X"6C",X"38",X"00",
		X"00",X"00",X"00",X"04",X"0C",X"18",X"22",X"A0",X"94",X"00",X"7C",X"AC",X"50",X"03",X"00",X"00");
begin
process(clk)
begin
	if rising_edge(clk) then
		data <= rom_data(to_integer(unsigned(addr)));
	end if;
end process;
end architecture;
