module col_prom (//WIP!!!!
    input  logic       clk,
    input  logic [6:0] addr,
    output logic [7:0] data
);

    always_ff @(posedge clk) begin
        case (addr)
            // Bank 0: Background Tiles 0 (Sky / Road / Water Blues)
            7'h00: data <= 8'h00; // Black
            7'h01: data <= 8'h2A; // Medium Blue
            7'h02: data <= 8'h00; // Black
            7'h03: data <= 8'h2B; // Strong Blue
            7'h04: data <= 8'hFF; // White
            7'h05: data <= 8'h25; // Dark Slate Blue
            7'h06: data <= 8'h00; // Black
            7'h07: data <= 8'h2F; // Light Blue

            // Bank 1: Background Tiles 1 (Scenery / Markings)
            7'h08: data <= 8'h00; // Black
            7'h09: data <= 8'h0C; // Dark Green
            7'h0A: data <= 8'h03; // Pure Blue
            7'h0B: data <= 8'h1C; // Pure Green
            7'h0C: data <= 8'hFF; // White
            7'h0D: data <= 8'hE0; // Pure Red
            7'h0E: data <= 8'h06; // Deep Blue
            7'h0F: data <= 8'hFC; // Pure Yellow

            // Bank 2: Background Tiles 2 (Greens / Grass)
            7'h10: data <= 8'h00; // Black
            7'h11: data <= 8'h04; // Very Dark Green
            7'h12: data <= 8'h08; // Dark Green
            7'h13: data <= 8'h0C; // Medium-Dark Green
            7'h14: data <= 8'h10; // Medium Green
            7'h15: data <= 8'h14; // Light-Medium Green
            7'h16: data <= 8'h18; // Light Green
            7'h17: data <= 8'h1C; // Pure Green

            // Bank 3: Background Tiles 3 (Magentas)Desert?
            7'h18: data <= 8'h00; // Black
            7'h19: data <= 8'h20; // Very Dark Red/Magenta
            7'h1A: data <= 8'h41; // Dark Magenta
            7'h1B: data <= 8'h62; // Medium-Dark Magenta
            7'h1C: data <= 8'h82; // Medium Magenta
            7'h1D: data <= 8'hA3; // Light-Medium Magenta
            7'h1E: data <= 8'hC3; // Light Magenta
            7'h1F: data <= 8'hE3; // Pure Magenta

            // Bank 4: RED Player Car
            7'h20: data <= 8'h00; // Transparent / Black
            7'h21: data <= 8'h00; // Black (Windows & Wheels)
            7'h22: data <= 8'h60; // Darker Red
            7'h23: data <= 8'hFF; // White
            7'h24: data <= 8'hE4; // Light Red
            7'h25: data <= 8'hA0; // Medium Red
            7'h26: data <= 8'h00; // Black (Partial Windows)
            7'h27: data <= 8'hEE; // Yellow/Orange (Taillights) / Taito Copyright

            // Bank 5: Foreground Tiles 1 ("START" Sign: Red on Dark Blue)
            7'h28: data <= 8'h00; // Transparent / Black
            7'h29: data <= 8'h02; // Dark Blue
            7'h2A: data <= 8'h25; // Dark Slate Blue
            7'h2B: data <= 8'h6E; // Medium Gray 1
            7'h2C: data <= 8'h92; // Medium Gray 2
            7'h2D: data <= 8'hE0; // Pure Red
            7'h2E: data <= 8'hEA; // Light Red
            7'h2F: data <= 8'hFF; // White

            // Bank 6: Foreground Tiles 2 (Sidewalk / Yellowish Roadside)
            7'h30: data <= 8'h00; // Transparent / Black
            7'h31: data <= 8'h48; // Dark Ochre
            7'h32: data <= 8'h6C; // Ochre
            7'h33: data <= 8'h90; // Sand Yellow
            7'h34: data <= 8'hB4; // Medium Yellow
            7'h35: data <= 8'hD8; // Light Yellow
            7'h36: data <= 8'hFC; // Pure Yellow
            7'h37: data <= 8'hFF; // White

            // Bank 7: Foreground Tiles 3 (Title Screen SUPER SPEED RACE Jr.)
            7'h38: data <= 8'h00; // Transparent / Black
            7'h39: data <= 8'h00; // Black (Title Background)
            7'h3A: data <= 8'h03; // Pure Blue (Helmet & Hand)
            7'h3B: data <= 8'h1C; // Pure Green ("SPEED")
            7'h3C: data <= 8'hE4; // Reddish Orange ("Jr." Outline)
            7'h3D: data <= 8'hFC; // Pure Yellow ("SUPER" & Scarf)
            7'h3E: data <= 8'hE4; // Reddish Orange ("Jr." Body)
            7'h3F: data <= 8'hFF; // White ("RACE" & Eyes)

            // Bank 8: Sprites 0 (Blue Car - OK)
            7'h40: data <= 8'h00; // Transparent
            7'h41: data <= 8'h00; // Black (Windows & Wheels)
            7'h42: data <= 8'h02; // Dark Blue (Dark Shading)
            7'h43: data <= 8'hFF; // White
            7'h44: data <= 8'h4F; // Light Blue (Light Shading)
            7'h45: data <= 8'h03; // Medium Blue (Medium Shading)
            7'h46: data <= 8'h00; // Black (Partial Windows)
            7'h47: data <= 8'hE0; // Red (Taillights)

            // Bank 9: Sprites 1 (Yellow Car - OK)
            7'h48: data <= 8'h00; // Transparent
            7'h49: data <= 8'h00; // Black (Windows & Wheels)
            7'h4A: data <= 8'hD8; // Dark Yellow (Darkest Shading)
            7'h4B: data <= 8'hFF; // White
            7'h4C: data <= 8'hFD; // Light Yellow (Lightest Shading)
            7'h4D: data <= 8'hF8; // Medium Yellow (Light Shading)
            7'h4E: data <= 8'h00; // Black (Partial Windows)
            7'h4F: data <= 8'hF0; // Red/Orange (Taillights)

            // Bank 10: Sprites 2 (Desert?)
            7'h50: data <= 8'h00; // Transparent
            7'h51: data <= 8'h00; // Black (Windows & Wheels)
            7'h52: data <= 8'h60; // Dark Red (Dark Shading)
            7'h53: data <= 8'hFF; // White
            7'h54: data <= 8'hEE; // Light Red / Pink (Light Shading)
            7'h55: data <= 8'hC0; // Medium Red (Medium Shading)
            7'h56: data <= 8'h00; // Black (Partial Windows)
            7'h57: data <= 8'hFC; // Yellow/Orange (Taillights)

            // Bank 11: Sprites 3 (Forest?)
            7'h58: data <= 8'h00; // Transparent
            7'h59: data <= 8'h00; // Black (Windows & Wheels)
            7'h5A: data <= 8'h0C; // Dark Green (Dark Shading)
            7'h5B: data <= 8'hFF; // White
            7'h5C: data <= 8'h7E; // Light Green (Light Shading)
            7'h5D: data <= 8'h18; // Medium Green (Medium Shading)
            7'h5E: data <= 8'h00; // Black (Partial Windows)
            7'h5F: data <= 8'hF0; // Red/Orange (Taillights)

            // Bank 12: Overlay Tiles 0
            7'h60: data <= 8'h00; // Transparent
            7'h61: data <= 8'h24; // Dark Gray 1
            7'h62: data <= 8'h49; // Dark Gray 2
            7'h63: data <= 8'h6E; // Medium Gray 1
            7'h64: data <= 8'h92; // Medium Gray 2
            7'h65: data <= 8'hB7; // Light Gray 1
            7'h66: data <= 8'hDB; // Light Gray 2
            7'h67: data <= 8'hFF; // White

            // Bank 13: Overlay Tiles 1
            7'h68: data <= 8'h00; // Transparent
            7'h69: data <= 8'h24; // Dark Gray 1
            7'h6A: data <= 8'h49; // Dark Gray 2
            7'h6B: data <= 8'h6E; // Medium Gray 1
            7'h6C: data <= 8'h92; // Medium Gray 2
            7'h6D: data <= 8'hB7; // Light Gray 1
            7'h6E: data <= 8'hDB; // Light Gray 2
            7'h6F: data <= 8'hFF; // White

            // Bank 14: Overlay Tiles 2
            7'h70: data <= 8'h00; // Transparent
            7'h71: data <= 8'h24; // Dark Gray 1
            7'h72: data <= 8'h49; // Dark Gray 2
            7'h73: data <= 8'h6E; // Medium Gray 1
            7'h74: data <= 8'h92; // Medium Gray 2
            7'h75: data <= 8'hB7; // Light Gray 1
            7'h76: data <= 8'hDB; // Light Gray 2
            7'h77: data <= 8'hFF; // White

            // Bank 15: Overlay Tiles 3 (HUD / Text / Indicators)
            7'h78: data <= 8'h00; // Transparent
            7'h79: data <= 8'hF7; // Light Pink
            7'h7A: data <= 8'h03; // Pure Blue
            7'h7B: data <= 8'hFF; // White
            7'h7C: data <= 8'h00; // Black
            7'h7D: data <= 8'hEA; // Light Red / Coral
            7'h7E: data <= 8'hFC; // Pure Yellow
            7'h7F: data <= 8'h1C; // Pure Green

            default: data <= 8'h00;
        endcase
    end

endmodule
