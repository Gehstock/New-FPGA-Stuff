library ieee;
use ieee.std_logic_1164.all,ieee.numeric_std.all;

entity dragrace_n0 is
port (
	clk  : in  std_logic;
	addr : in  std_logic_vector(8 downto 0);
	data : out std_logic_vector(7 downto 0)
);
end entity;

architecture prom of dragrace_n0 is
	type rom is array(0 to  511) of std_logic_vector(7 downto 0);
	signal rom_data: rom := (
		X"00",X"00",X"00",X"00",X"00",X"00",X"01",X"03",X"03",X"01",X"07",X"01",X"00",X"00",X"00",X"00",
		X"00",X"04",X"08",X"1F",X"1F",X"1F",X"DF",X"FE",X"FC",X"F8",X"F8",X"F0",X"D8",X"D8",X"F8",X"70",
		X"1C",X"38",X"70",X"E0",X"C0",X"80",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"01",X"03",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"0F",
		X"00",X"04",X"08",X"1C",X"1E",X"1E",X"DC",X"FE",X"94",X"88",X"08",X"F0",X"F8",X"D8",X"F8",X"F0",
		X"00",X"00",X"00",X"00",X"00",X"00",X"17",X"1F",X"1F",X"FF",X"3F",X"7F",X"4D",X"6C",X"38",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"9E",X"BC",X"FF",X"FF",X"AF",X"50",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"04",X"0C",X"3A",X"39",X"39",X"2A",X"1C",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"01",X"03",X"03",X"03",X"01",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"70",X"F0",X"F0",X"EC",X"F3",X"F9",X"E2",X"A4",X"68",X"30",X"00",
		X"0F",X"1F",X"30",X"60",X"60",X"EF",X"FF",X"FF",X"FF",X"FF",X"C0",X"60",X"30",X"1F",X"0F",X"00",
		X"00",X"80",X"40",X"20",X"10",X"E8",X"D4",X"CA",X"87",X"E1",X"0E",X"18",X"60",X"80",X"80",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"08",X"0B",X"0F",X"0F",X"3F",X"7F",X"4F",X"6D",X"38",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"80",X"D8",X"FE",X"FE",X"FF",X"FF",X"4F",X"10",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"03",X"FF",X"FC",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"06",X"09",X"FF",X"FF",X"12",X"12",X"0C",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"30",X"7C",X"FF",X"FF",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"03",X"0F",X"3C",X"F0",X"F0",X"C0",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"C0",X"FF",X"FF",X"FF",X"FF",X"FF",X"FE",X"00",
		X"00",X"00",X"00",X"03",X"0E",X"1F",X"1F",X"3F",X"3F",X"D4",X"50",X"40",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"03",X"07",X"0E",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"60",X"90",X"B0",X"78",X"E4",X"A4",X"18",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"F8",X"FE",X"FE",X"FE",X"3E",X"3E",X"3E",X"1C",X"00",
		X"00",X"00",X"00",X"00",X"00",X"02",X"1C",X"3F",X"7F",X"3F",X"00",X"A8",X"00",X"00",X"00",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"08",X"00",X"80",X"E0",X"FC",X"FC",X"FC",X"FD",X"F8",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"18",X"3E",X"7C",X"FF",X"FF",X"4F",X"10",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"0F",X"0F",X"0F",X"03",X"03",X"07",X"07",X"3F",X"00",
		X"00",X"00",X"00",X"00",X"00",X"F8",X"FC",X"FC",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"FF",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"1F",X"3F",X"7F",X"7F",X"FD",X"F8",X"00",
		X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"00",X"18",X"FE",X"FE",X"FF",X"FF",X"4F",X"10",X"00");
begin
process(clk)
begin
	if rising_edge(clk) then
		data <= rom_data(to_integer(unsigned(addr)));
	end if;
end process;
end architecture;
