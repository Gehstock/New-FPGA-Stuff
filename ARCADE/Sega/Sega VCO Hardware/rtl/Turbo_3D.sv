module Turbo_3D (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic [1:0]  core_mod,
    input  logic [2:0]  div,
    input  logic [8:0]  h,
    input  logic [8:0]  v,
    input  logic        pix_ce,

    input  logic [7:0]  he_lo,
    input  logic [7:0]  he_hi,
    input  logic        road_line,

    output logic [7:0]  sp_ra,
    output logic [7:0]  sp_wd,
    output logic        sp_we,
    input  logic [7:0]  sp_q,

    output logic        spr_req,
    output logic [24:0] spr_addr,
    input  logic [63:0] spr_q,
    input  logic        spr_rdy,

    input  logic        pr1119_wr,
    input  logic [8:0]  pr1119_waddr,
    input  logic [7:0]  pr1119_wdata,

    output logic [31:0] sprbits,
    output logic  [7:0] sprplb
);

    function automatic [23:0] xstep_turbo(input [7:0] d);
        case (d)
            8'd0:   xstep_turbo = 24'd2179156; 8'd1:   xstep_turbo = 24'd2204615; 8'd2:   xstep_turbo = 24'd2230269; 8'd3:   xstep_turbo = 24'd2256120;
            8'd4:   xstep_turbo = 24'd2282168; 8'd5:   xstep_turbo = 24'd2308411; 8'd6:   xstep_turbo = 24'd2334850; 8'd7:   xstep_turbo = 24'd2361485;
            8'd8:   xstep_turbo = 24'd2388315; 8'd9:   xstep_turbo = 24'd2415341; 8'd10:  xstep_turbo = 24'd2442561; 8'd11:  xstep_turbo = 24'd2469977;
            8'd12:  xstep_turbo = 24'd2497587; 8'd13:  xstep_turbo = 24'd2525391; 8'd14:  xstep_turbo = 24'd2553389; 8'd15:  xstep_turbo = 24'd2581581;
            8'd16:  xstep_turbo = 24'd2609965; 8'd17:  xstep_turbo = 24'd2638542; 8'd18:  xstep_turbo = 24'd2667310; 8'd19:  xstep_turbo = 24'd2696270;
            8'd20:  xstep_turbo = 24'd2725421; 8'd21:  xstep_turbo = 24'd2754762; 8'd22:  xstep_turbo = 24'd2784293; 8'd23:  xstep_turbo = 24'd2814013;
            8'd24:  xstep_turbo = 24'd2843921; 8'd25:  xstep_turbo = 24'd2874017; 8'd26:  xstep_turbo = 24'd2904300; 8'd27:  xstep_turbo = 24'd2934768;
            8'd28:  xstep_turbo = 24'd2965422; 8'd29:  xstep_turbo = 24'd2996260; 8'd30:  xstep_turbo = 24'd3027281; 8'd31:  xstep_turbo = 24'd3058486;
            8'd32:  xstep_turbo = 24'd3089871; 8'd33:  xstep_turbo = 24'd3121437; 8'd34:  xstep_turbo = 24'd3153183; 8'd35:  xstep_turbo = 24'd3185107;
            8'd36:  xstep_turbo = 24'd3217208; 8'd37:  xstep_turbo = 24'd3249486; 8'd38:  xstep_turbo = 24'd3281939; 8'd39:  xstep_turbo = 24'd3314565;
            8'd40:  xstep_turbo = 24'd3347364; 8'd41:  xstep_turbo = 24'd3380335; 8'd42:  xstep_turbo = 24'd3413475; 8'd43:  xstep_turbo = 24'd3446784;
            8'd44:  xstep_turbo = 24'd3480261; 8'd45:  xstep_turbo = 24'd3513903; 8'd46:  xstep_turbo = 24'd3547709; 8'd47:  xstep_turbo = 24'd3581679;
            8'd48:  xstep_turbo = 24'd3615809; 8'd49:  xstep_turbo = 24'd3650100; 8'd50:  xstep_turbo = 24'd3684548; 8'd51:  xstep_turbo = 24'd3719153;
            8'd52:  xstep_turbo = 24'd3753913; 8'd53:  xstep_turbo = 24'd3788826; 8'd54:  xstep_turbo = 24'd3823890; 8'd55:  xstep_turbo = 24'd3859104;
            8'd56:  xstep_turbo = 24'd3894466; 8'd57:  xstep_turbo = 24'd3929973; 8'd58:  xstep_turbo = 24'd3965624; 8'd59:  xstep_turbo = 24'd4001418;
            8'd60:  xstep_turbo = 24'd4037351; 8'd61:  xstep_turbo = 24'd4073422; 8'd62:  xstep_turbo = 24'd4109630; 8'd63:  xstep_turbo = 24'd4145971;
            8'd64:  xstep_turbo = 24'd4182444; 8'd65:  xstep_turbo = 24'd4219046; 8'd66:  xstep_turbo = 24'd4255776; 8'd67:  xstep_turbo = 24'd4292631;
            8'd68:  xstep_turbo = 24'd4329609; 8'd69:  xstep_turbo = 24'd4366707; 8'd70:  xstep_turbo = 24'd4403924; 8'd71:  xstep_turbo = 24'd4441256;
            8'd72:  xstep_turbo = 24'd4478702; 8'd73:  xstep_turbo = 24'd4516259; 8'd74:  xstep_turbo = 24'd4553924; 8'd75:  xstep_turbo = 24'd4591696;
            8'd76:  xstep_turbo = 24'd4629570; 8'd77:  xstep_turbo = 24'd4667546; 8'd78:  xstep_turbo = 24'd4705619; 8'd79:  xstep_turbo = 24'd4743788;
            8'd80:  xstep_turbo = 24'd4782050; 8'd81:  xstep_turbo = 24'd4820402; 8'd82:  xstep_turbo = 24'd4858841; 8'd83:  xstep_turbo = 24'd4897365;
            8'd84:  xstep_turbo = 24'd4935970; 8'd85:  xstep_turbo = 24'd4974655; 8'd86:  xstep_turbo = 24'd5013415; 8'd87:  xstep_turbo = 24'd5052248;
            8'd88:  xstep_turbo = 24'd5091150; 8'd89:  xstep_turbo = 24'd5130120; 8'd90:  xstep_turbo = 24'd5169154; 8'd91:  xstep_turbo = 24'd5208249;
            8'd92:  xstep_turbo = 24'd5247401; 8'd93:  xstep_turbo = 24'd5286608; 8'd94:  xstep_turbo = 24'd5325867; 8'd95:  xstep_turbo = 24'd5365174;
            8'd96:  xstep_turbo = 24'd5404526; 8'd97:  xstep_turbo = 24'd5443920; 8'd98:  xstep_turbo = 24'd5483352; 8'd99:  xstep_turbo = 24'd5522819;
            8'd100: xstep_turbo = 24'd5562319; 8'd101: xstep_turbo = 24'd5601847; 8'd102: xstep_turbo = 24'd5641400; 8'd103: xstep_turbo = 24'd5680975;
            8'd104: xstep_turbo = 24'd5720568; 8'd105: xstep_turbo = 24'd5760176; 8'd106: xstep_turbo = 24'd5799795; 8'd107: xstep_turbo = 24'd5839421;
            8'd108: xstep_turbo = 24'd5879053; 8'd109: xstep_turbo = 24'd5918684; 8'd110: xstep_turbo = 24'd5958313; 8'd111: xstep_turbo = 24'd5997935;
            8'd112: xstep_turbo = 24'd6037547; 8'd113: xstep_turbo = 24'd6077145; 8'd114: xstep_turbo = 24'd6116725; 8'd115: xstep_turbo = 24'd6156284;
            8'd116: xstep_turbo = 24'd6195818; 8'd117: xstep_turbo = 24'd6235323; 8'd118: xstep_turbo = 24'd6274796; 8'd119: xstep_turbo = 24'd6314232;
            8'd120: xstep_turbo = 24'd6353628; 8'd121: xstep_turbo = 24'd6392980; 8'd122: xstep_turbo = 24'd6432284; 8'd123: xstep_turbo = 24'd6471536;
            8'd124: xstep_turbo = 24'd6510732; 8'd125: xstep_turbo = 24'd6549869; 8'd126: xstep_turbo = 24'd6588943; 8'd127: xstep_turbo = 24'd6627949;
            8'd128: xstep_turbo = 24'd6666884; 8'd129: xstep_turbo = 24'd6705743; 8'd130: xstep_turbo = 24'd6744523; 8'd131: xstep_turbo = 24'd6783220;
            8'd132: xstep_turbo = 24'd6821830; 8'd133: xstep_turbo = 24'd6860348; 8'd134: xstep_turbo = 24'd6898771; 8'd135: xstep_turbo = 24'd6937095;
            8'd136: xstep_turbo = 24'd6975316; 8'd137: xstep_turbo = 24'd7013429; 8'd138: xstep_turbo = 24'd7051430; 8'd139: xstep_turbo = 24'd7089316;
            8'd140: xstep_turbo = 24'd7127083; 8'd141: xstep_turbo = 24'd7164725; 8'd142: xstep_turbo = 24'd7202241; 8'd143: xstep_turbo = 24'd7239624;
            8'd144: xstep_turbo = 24'd7276871; 8'd145: xstep_turbo = 24'd7313979; 8'd146: xstep_turbo = 24'd7350942; 8'd147: xstep_turbo = 24'd7387757;
            8'd148: xstep_turbo = 24'd7424420; 8'd149: xstep_turbo = 24'd7460927; 8'd150: xstep_turbo = 24'd7497273; 8'd151: xstep_turbo = 24'd7533455;
            8'd152: xstep_turbo = 24'd7569469; 8'd153: xstep_turbo = 24'd7605309; 8'd154: xstep_turbo = 24'd7640973; 8'd155: xstep_turbo = 24'd7676456;
            8'd156: xstep_turbo = 24'd7711754; 8'd157: xstep_turbo = 24'd7746864; 8'd158: xstep_turbo = 24'd7781780; 8'd159: xstep_turbo = 24'd7816499;
            8'd160: xstep_turbo = 24'd7851018; 8'd161: xstep_turbo = 24'd7885331; 8'd162: xstep_turbo = 24'd7919435; 8'd163: xstep_turbo = 24'd7953326;
            8'd164: xstep_turbo = 24'd7987000; 8'd165: xstep_turbo = 24'd8020453; 8'd166: xstep_turbo = 24'd8053681; 8'd167: xstep_turbo = 24'd8086679;
            8'd168: xstep_turbo = 24'd8119445; 8'd169: xstep_turbo = 24'd8151975; 8'd170: xstep_turbo = 24'd8184263; 8'd171: xstep_turbo = 24'd8216307;
            8'd172: xstep_turbo = 24'd8248102; 8'd173: xstep_turbo = 24'd8279645; 8'd174: xstep_turbo = 24'd8310932; 8'd175: xstep_turbo = 24'd8341958;
            8'd176: xstep_turbo = 24'd8372721; 8'd177: xstep_turbo = 24'd8403217; 8'd178: xstep_turbo = 24'd8433441; 8'd179: xstep_turbo = 24'd8463390;
            8'd180: xstep_turbo = 24'd8493061; 8'd181: xstep_turbo = 24'd8522449; 8'd182: xstep_turbo = 24'd8551551; 8'd183: xstep_turbo = 24'd8580363;
            8'd184: xstep_turbo = 24'd8608883; 8'd185: xstep_turbo = 24'd8637105; 8'd186: xstep_turbo = 24'd8665027; 8'd187: xstep_turbo = 24'd8692645;
            8'd188: xstep_turbo = 24'd8719956; 8'd189: xstep_turbo = 24'd8746956; 8'd190: xstep_turbo = 24'd8773642; 8'd191: xstep_turbo = 24'd8800011;
            8'd192: xstep_turbo = 24'd8826058; 8'd193: xstep_turbo = 24'd8851782; 8'd194: xstep_turbo = 24'd8877177; 8'd195: xstep_turbo = 24'd8902242;
            8'd196: xstep_turbo = 24'd8926973; 8'd197: xstep_turbo = 24'd8951367; 8'd198: xstep_turbo = 24'd8975421; 8'd199: xstep_turbo = 24'd8999131;
            8'd200: xstep_turbo = 24'd9022495; 8'd201: xstep_turbo = 24'd9045509; 8'd202: xstep_turbo = 24'd9068171; 8'd203: xstep_turbo = 24'd9090478;
            8'd204: xstep_turbo = 24'd9112426; 8'd205: xstep_turbo = 24'd9134014; 8'd206: xstep_turbo = 24'd9155237; 8'd207: xstep_turbo = 24'd9176093;
            8'd208: xstep_turbo = 24'd9196581; 8'd209: xstep_turbo = 24'd9216696; 8'd210: xstep_turbo = 24'd9236436; 8'd211: xstep_turbo = 24'd9255799;
            8'd212: xstep_turbo = 24'd9274782; 8'd213: xstep_turbo = 24'd9293382; 8'd214: xstep_turbo = 24'd9311598; 8'd215: xstep_turbo = 24'd9329426;
            8'd216: xstep_turbo = 24'd9346865; 8'd217: xstep_turbo = 24'd9363912; 8'd218: xstep_turbo = 24'd9380564; 8'd219: xstep_turbo = 24'd9396820;
            8'd220: xstep_turbo = 24'd9412678; 8'd221: xstep_turbo = 24'd9428135; 8'd222: xstep_turbo = 24'd9443189; 8'd223: xstep_turbo = 24'd9457839;
            8'd224: xstep_turbo = 24'd9472081; 8'd225: xstep_turbo = 24'd9485915; default: xstep_turbo = 24'd9493436;
        endcase
    endfunction

    function automatic [23:0] xstep_subroc(input [7:0] d);
        case (d)
            8'd0:   xstep_subroc = 24'd907268;  8'd1:   xstep_subroc = 24'd917027;  8'd2:   xstep_subroc = 24'd926858;  8'd3:   xstep_subroc = 24'd936760;
            8'd4:   xstep_subroc = 24'd946733;  8'd5:   xstep_subroc = 24'd956778;  8'd6:   xstep_subroc = 24'd966895;  8'd7:   xstep_subroc = 24'd977084;
            8'd8:   xstep_subroc = 24'd987344;  8'd9:   xstep_subroc = 24'd997676;  8'd10:  xstep_subroc = 24'd1008080; 8'd11:  xstep_subroc = 24'd1018555;
            8'd12:  xstep_subroc = 24'd1029103; 8'd13:  xstep_subroc = 24'd1039721; 8'd14:  xstep_subroc = 24'd1050412; 8'd15:  xstep_subroc = 24'd1061174;
            8'd16:  xstep_subroc = 24'd1072007; 8'd17:  xstep_subroc = 24'd1082912; 8'd18:  xstep_subroc = 24'd1093888; 8'd19:  xstep_subroc = 24'd1104936;
            8'd20:  xstep_subroc = 24'd1116055; 8'd21:  xstep_subroc = 24'd1127245; 8'd22:  xstep_subroc = 24'd1138507; 8'd23:  xstep_subroc = 24'd1149839;
            8'd24:  xstep_subroc = 24'd1161242; 8'd25:  xstep_subroc = 24'd1172716; 8'd26:  xstep_subroc = 24'd1184260; 8'd27:  xstep_subroc = 24'd1195875;
            8'd28:  xstep_subroc = 24'd1207560; 8'd29:  xstep_subroc = 24'd1219315; 8'd30:  xstep_subroc = 24'd1231140; 8'd31:  xstep_subroc = 24'd1243035;
            8'd32:  xstep_subroc = 24'd1255000; 8'd33:  xstep_subroc = 24'd1267034; 8'd34:  xstep_subroc = 24'd1279137; 8'd35:  xstep_subroc = 24'd1291309;
            8'd36:  xstep_subroc = 24'd1303550; 8'd37:  xstep_subroc = 24'd1315860; 8'd38:  xstep_subroc = 24'd1328237; 8'd39:  xstep_subroc = 24'd1340683;
            8'd40:  xstep_subroc = 24'd1353196; 8'd41:  xstep_subroc = 24'd1365777; 8'd42:  xstep_subroc = 24'd1378425; 8'd43:  xstep_subroc = 24'd1391140;
            8'd44:  xstep_subroc = 24'd1403922; 8'd45:  xstep_subroc = 24'd1416769; 8'd46:  xstep_subroc = 24'd1429683; 8'd47:  xstep_subroc = 24'd1442662;
            8'd48:  xstep_subroc = 24'd1455707; 8'd49:  xstep_subroc = 24'd1468816; 8'd50:  xstep_subroc = 24'd1481990; 8'd51:  xstep_subroc = 24'd1495228;
            8'd52:  xstep_subroc = 24'd1508530; 8'd53:  xstep_subroc = 24'd1521895; 8'd54:  xstep_subroc = 24'd1535323; 8'd55:  xstep_subroc = 24'd1548814;
            8'd56:  xstep_subroc = 24'd1562367; 8'd57:  xstep_subroc = 24'd1575981; 8'd58:  xstep_subroc = 24'd1589657; 8'd59:  xstep_subroc = 24'd1603394;
            8'd60:  xstep_subroc = 24'd1617190; 8'd61:  xstep_subroc = 24'd1631047; 8'd62:  xstep_subroc = 24'd1644963; 8'd63:  xstep_subroc = 24'd1658937;
            8'd64:  xstep_subroc = 24'd1672970; 8'd65:  xstep_subroc = 24'd1687061; 8'd66:  xstep_subroc = 24'd1701209; 8'd67:  xstep_subroc = 24'd1715413;
            8'd68:  xstep_subroc = 24'd1729674; 8'd69:  xstep_subroc = 24'd1743990; 8'd70:  xstep_subroc = 24'd1758362; 8'd71:  xstep_subroc = 24'd1772787;
            8'd72:  xstep_subroc = 24'd1787267; 8'd73:  xstep_subroc = 24'd1801799; 8'd74:  xstep_subroc = 24'd1816384; 8'd75:  xstep_subroc = 24'd1831021;
            8'd76:  xstep_subroc = 24'd1845710; 8'd77:  xstep_subroc = 24'd1860449; 8'd78:  xstep_subroc = 24'd1875238; 8'd79:  xstep_subroc = 24'd1890076;
            8'd80:  xstep_subroc = 24'd1904963; 8'd81:  xstep_subroc = 24'd1919898; 8'd82:  xstep_subroc = 24'd1934880; 8'd83:  xstep_subroc = 24'd1949908;
            8'd84:  xstep_subroc = 24'd1964982; 8'd85:  xstep_subroc = 24'd1980101; 8'd86:  xstep_subroc = 24'd1995265; 8'd87:  xstep_subroc = 24'd2010472;
            8'd88:  xstep_subroc = 24'd2025721; 8'd89:  xstep_subroc = 24'd2041013; 8'd90:  xstep_subroc = 24'd2056346; 8'd91:  xstep_subroc = 24'd2071719;
            8'd92:  xstep_subroc = 24'd2087132; 8'd93:  xstep_subroc = 24'd2102583; 8'd94:  xstep_subroc = 24'd2118072; 8'd95:  xstep_subroc = 24'd2133598;
            8'd96:  xstep_subroc = 24'd2149161; 8'd97:  xstep_subroc = 24'd2164759; 8'd98:  xstep_subroc = 24'd2180391; 8'd99:  xstep_subroc = 24'd2196057;
            8'd100: xstep_subroc = 24'd2211755; 8'd101: xstep_subroc = 24'd2227485; 8'd102: xstep_subroc = 24'd2243246; 8'd103: xstep_subroc = 24'd2259037;
            8'd104: xstep_subroc = 24'd2274857; 8'd105: xstep_subroc = 24'd2290705; 8'd106: xstep_subroc = 24'd2306580; 8'd107: xstep_subroc = 24'd2322482;
            8'd108: xstep_subroc = 24'd2338408; 8'd109: xstep_subroc = 24'd2354359; 8'd110: xstep_subroc = 24'd2370332; 8'd111: xstep_subroc = 24'd2386328;
            8'd112: xstep_subroc = 24'd2402345; 8'd113: xstep_subroc = 24'd2418383; 8'd114: xstep_subroc = 24'd2434439; 8'd115: xstep_subroc = 24'd2450513;
            8'd116: xstep_subroc = 24'd2466605; 8'd117: xstep_subroc = 24'd2482712; 8'd118: xstep_subroc = 24'd2498835; 8'd119: xstep_subroc = 24'd2514971;
            8'd120: xstep_subroc = 24'd2531120; 8'd121: xstep_subroc = 24'd2547281; 8'd122: xstep_subroc = 24'd2563452; 8'd123: xstep_subroc = 24'd2579633;
            8'd124: xstep_subroc = 24'd2595822; 8'd125: xstep_subroc = 24'd2612018; 8'd126: xstep_subroc = 24'd2628221; 8'd127: xstep_subroc = 24'd2644428;
            8'd128: xstep_subroc = 24'd2660639; 8'd129: xstep_subroc = 24'd2676853; 8'd130: xstep_subroc = 24'd2693069; 8'd131: xstep_subroc = 24'd2709285;
            8'd132: xstep_subroc = 24'd2725500; 8'd133: xstep_subroc = 24'd2741713; 8'd134: xstep_subroc = 24'd2757923; 8'd135: xstep_subroc = 24'd2774128;
            8'd136: xstep_subroc = 24'd2790328; 8'd137: xstep_subroc = 24'd2806522; 8'd138: xstep_subroc = 24'd2822707; 8'd139: xstep_subroc = 24'd2838883;
            8'd140: xstep_subroc = 24'd2855048; 8'd141: xstep_subroc = 24'd2871202; 8'd142: xstep_subroc = 24'd2887343; 8'd143: xstep_subroc = 24'd2903470;
            8'd144: xstep_subroc = 24'd2919582; 8'd145: xstep_subroc = 24'd2935677; 8'd146: xstep_subroc = 24'd2951754; 8'd147: xstep_subroc = 24'd2967812;
            8'd148: xstep_subroc = 24'd2983849; 8'd149: xstep_subroc = 24'd2999865; 8'd150: xstep_subroc = 24'd3015857; 8'd151: xstep_subroc = 24'd3031826;
            8'd152: xstep_subroc = 24'd3047769; 8'd153: xstep_subroc = 24'd3063685; 8'd154: xstep_subroc = 24'd3079573; 8'd155: xstep_subroc = 24'd3095431;
            8'd156: xstep_subroc = 24'd3111259; 8'd157: xstep_subroc = 24'd3127055; 8'd158: xstep_subroc = 24'd3142818; 8'd159: xstep_subroc = 24'd3158545;
            8'd160: xstep_subroc = 24'd3174237; 8'd161: xstep_subroc = 24'd3189892; 8'd162: xstep_subroc = 24'd3205508; 8'd163: xstep_subroc = 24'd3221084;
            8'd164: xstep_subroc = 24'd3236619; 8'd165: xstep_subroc = 24'd3252111; 8'd166: xstep_subroc = 24'd3267560; 8'd167: xstep_subroc = 24'd3282963;
            8'd168: xstep_subroc = 24'd3298320; 8'd169: xstep_subroc = 24'd3313629; 8'd170: xstep_subroc = 24'd3328889; 8'd171: xstep_subroc = 24'd3344098;
            8'd172: xstep_subroc = 24'd3359255; 8'd173: xstep_subroc = 24'd3374359; 8'd174: xstep_subroc = 24'd3389409; 8'd175: xstep_subroc = 24'd3404403;
            8'd176: xstep_subroc = 24'd3419339; 8'd177: xstep_subroc = 24'd3434217; 8'd178: xstep_subroc = 24'd3449036; 8'd179: xstep_subroc = 24'd3463793;
            8'd180: xstep_subroc = 24'd3478487; 8'd181: xstep_subroc = 24'd3493118; 8'd182: xstep_subroc = 24'd3507684; 8'd183: xstep_subroc = 24'd3522183;
            8'd184: xstep_subroc = 24'd3536614; 8'd185: xstep_subroc = 24'd3550976; 8'd186: xstep_subroc = 24'd3565268; 8'd187: xstep_subroc = 24'd3579487;
            8'd188: xstep_subroc = 24'd3593634; 8'd189: xstep_subroc = 24'd3607707; 8'd190: xstep_subroc = 24'd3621703; 8'd191: xstep_subroc = 24'd3635623;
            8'd192: xstep_subroc = 24'd3649464; 8'd193: xstep_subroc = 24'd3663226; 8'd194: xstep_subroc = 24'd3676907; 8'd195: xstep_subroc = 24'd3690505;
            8'd196: xstep_subroc = 24'd3704020; 8'd197: xstep_subroc = 24'd3717450; 8'd198: xstep_subroc = 24'd3730794; 8'd199: xstep_subroc = 24'd3744051;
            8'd200: xstep_subroc = 24'd3757220; 8'd201: xstep_subroc = 24'd3770298; 8'd202: xstep_subroc = 24'd3783285; 8'd203: xstep_subroc = 24'd3796180;
            8'd204: xstep_subroc = 24'd3808981; 8'd205: xstep_subroc = 24'd3821687; 8'd206: xstep_subroc = 24'd3834298; 8'd207: xstep_subroc = 24'd3846810;
            8'd208: xstep_subroc = 24'd3859225; 8'd209: xstep_subroc = 24'd3871539; 8'd210: xstep_subroc = 24'd3883753; 8'd211: xstep_subroc = 24'd3895864;
            8'd212: xstep_subroc = 24'd3907872; 8'd213: xstep_subroc = 24'd3919775; 8'd214: xstep_subroc = 24'd3931573; 8'd215: xstep_subroc = 24'd3943264;
            8'd216: xstep_subroc = 24'd3954846; 8'd217: xstep_subroc = 24'd3966319; 8'd218: xstep_subroc = 24'd3977682; 8'd219: xstep_subroc = 24'd3988934;
            8'd220: xstep_subroc = 24'd4000072; 8'd221: xstep_subroc = 24'd4011097; 8'd222: xstep_subroc = 24'd4022007; 8'd223: xstep_subroc = 24'd4032801;
            8'd224: xstep_subroc = 24'd4043478; 8'd225: xstep_subroc = 24'd4054037; 8'd226: xstep_subroc = 24'd4064477; 8'd227: xstep_subroc = 24'd4074796;
            8'd228: xstep_subroc = 24'd4084994; 8'd229: xstep_subroc = 24'd4095069; 8'd230: xstep_subroc = 24'd4105021; 8'd231: xstep_subroc = 24'd4114849;
            8'd232: xstep_subroc = 24'd4124551; 8'd233: xstep_subroc = 24'd4134127; 8'd234: xstep_subroc = 24'd4143575; 8'd235: xstep_subroc = 24'd4152895;
            8'd236: xstep_subroc = 24'd4162085; 8'd237: xstep_subroc = 24'd4171145; 8'd238: xstep_subroc = 24'd4180074; 8'd239: xstep_subroc = 24'd4188871;
            8'd240: xstep_subroc = 24'd4197534; 8'd241: xstep_subroc = 24'd4206064; 8'd242: xstep_subroc = 24'd4214459; 8'd243: xstep_subroc = 24'd4222717;
            8'd244: xstep_subroc = 24'd4230840; 8'd245: xstep_subroc = 24'd4238824; 8'd246: xstep_subroc = 24'd4246671; 8'd247: xstep_subroc = 24'd4254378;
            8'd248: xstep_subroc = 24'd4261945; 8'd249: xstep_subroc = 24'd4269372; 8'd250: xstep_subroc = 24'd4276657; 8'd251: xstep_subroc = 24'd4283799;
            8'd252: xstep_subroc = 24'd4290799; 8'd253: xstep_subroc = 24'd4297655; 8'd254: xstep_subroc = 24'd4304366; default: xstep_subroc = 24'd4310932;
        endcase
    endfunction

    function automatic [23:0] xstep_buck(input [7:0] d);
        case (d)
            8'd0:   xstep_buck = 24'd907268;  8'd1:   xstep_buck = 24'd918632;  8'd2:   xstep_buck = 24'd930093;  8'd3:   xstep_buck = 24'd941651;
            8'd4:   xstep_buck = 24'd953307;  8'd5:   xstep_buck = 24'd965059;  8'd6:   xstep_buck = 24'd976908;  8'd7:   xstep_buck = 24'd988854;
            8'd8:   xstep_buck = 24'd1000897; 8'd9:   xstep_buck = 24'd1013038; 8'd10:  xstep_buck = 24'd1025275; 8'd11:  xstep_buck = 24'd1037610;
            8'd12:  xstep_buck = 24'd1050042; 8'd13:  xstep_buck = 24'd1062570; 8'd14:  xstep_buck = 24'd1075196; 8'd15:  xstep_buck = 24'd1087918;
            8'd16:  xstep_buck = 24'd1100737; 8'd17:  xstep_buck = 24'd1113653; 8'd18:  xstep_buck = 24'd1126665; 8'd19:  xstep_buck = 24'd1139773;
            8'd20:  xstep_buck = 24'd1152977; 8'd21:  xstep_buck = 24'd1166278; 8'd22:  xstep_buck = 24'd1179674; 8'd23:  xstep_buck = 24'd1193165;
            8'd24:  xstep_buck = 24'd1206752; 8'd25:  xstep_buck = 24'd1220434; 8'd26:  xstep_buck = 24'd1234210; 8'd27:  xstep_buck = 24'd1248081;
            8'd28:  xstep_buck = 24'd1262046; 8'd29:  xstep_buck = 24'd1276105; 8'd30:  xstep_buck = 24'd1290257; 8'd31:  xstep_buck = 24'd1304503;
            8'd32:  xstep_buck = 24'd1318841; 8'd33:  xstep_buck = 24'd1333272; 8'd34:  xstep_buck = 24'd1347794; 8'd35:  xstep_buck = 24'd1362409;
            8'd36:  xstep_buck = 24'd1377114; 8'd37:  xstep_buck = 24'd1391910; 8'd38:  xstep_buck = 24'd1406796; 8'd39:  xstep_buck = 24'd1421771;
            8'd40:  xstep_buck = 24'd1436836; 8'd41:  xstep_buck = 24'd1451989; 8'd42:  xstep_buck = 24'd1467231; 8'd43:  xstep_buck = 24'd1482559;
            8'd44:  xstep_buck = 24'd1497975; 8'd45:  xstep_buck = 24'd1513477; 8'd46:  xstep_buck = 24'd1529065; 8'd47:  xstep_buck = 24'd1544737;
            8'd48:  xstep_buck = 24'd1560494; 8'd49:  xstep_buck = 24'd1576334; 8'd50:  xstep_buck = 24'd1592258; 8'd51:  xstep_buck = 24'd1608263;
            8'd52:  xstep_buck = 24'd1624350; 8'd53:  xstep_buck = 24'd1640518; 8'd54:  xstep_buck = 24'd1656765; 8'd55:  xstep_buck = 24'd1673091;
            8'd56:  xstep_buck = 24'd1689496; 8'd57:  xstep_buck = 24'd1705978; 8'd58:  xstep_buck = 24'd1722537; 8'd59:  xstep_buck = 24'd1739171;
            8'd60:  xstep_buck = 24'd1755880; 8'd61:  xstep_buck = 24'd1772663; 8'd62:  xstep_buck = 24'd1789518; 8'd63:  xstep_buck = 24'd1806446;
            8'd64:  xstep_buck = 24'd1823444; 8'd65:  xstep_buck = 24'd1840512; 8'd66:  xstep_buck = 24'd1857650; 8'd67:  xstep_buck = 24'd1874855;
            8'd68:  xstep_buck = 24'd1892127; 8'd69:  xstep_buck = 24'd1909464; 8'd70:  xstep_buck = 24'd1926866; 8'd71:  xstep_buck = 24'd1944332;
            8'd72:  xstep_buck = 24'd1961860; 8'd73:  xstep_buck = 24'd1979449; 8'd74:  xstep_buck = 24'd1997098; 8'd75:  xstep_buck = 24'd2014806;
            8'd76:  xstep_buck = 24'd2032571; 8'd77:  xstep_buck = 24'd2050393; 8'd78:  xstep_buck = 24'd2068270; 8'd79:  xstep_buck = 24'd2086200;
            8'd80:  xstep_buck = 24'd2104184; 8'd81:  xstep_buck = 24'd2122218; 8'd82:  xstep_buck = 24'd2140302; 8'd83:  xstep_buck = 24'd2158435;
            8'd84:  xstep_buck = 24'd2176615; 8'd85:  xstep_buck = 24'd2194840; 8'd86:  xstep_buck = 24'd2213110; 8'd87:  xstep_buck = 24'd2231423;
            8'd88:  xstep_buck = 24'd2249777; 8'd89:  xstep_buck = 24'd2268171; 8'd90:  xstep_buck = 24'd2286604; 8'd91:  xstep_buck = 24'd2305074;
            8'd92:  xstep_buck = 24'd2323579; 8'd93:  xstep_buck = 24'd2342119; 8'd94:  xstep_buck = 24'd2360690; 8'd95:  xstep_buck = 24'd2379293;
            8'd96:  xstep_buck = 24'd2397925; 8'd97:  xstep_buck = 24'd2416584; 8'd98:  xstep_buck = 24'd2435270; 8'd99:  xstep_buck = 24'd2453980;
            8'd100: xstep_buck = 24'd2472713; 8'd101: xstep_buck = 24'd2491467; 8'd102: xstep_buck = 24'd2510240; 8'd103: xstep_buck = 24'd2529031;
            8'd104: xstep_buck = 24'd2547838; 8'd105: xstep_buck = 24'd2566659; 8'd106: xstep_buck = 24'd2585493; 8'd107: xstep_buck = 24'd2604338;
            8'd108: xstep_buck = 24'd2623192; 8'd109: xstep_buck = 24'd2642052; 8'd110: xstep_buck = 24'd2660919; 8'd111: xstep_buck = 24'd2679789;
            8'd112: xstep_buck = 24'd2698661; 8'd113: xstep_buck = 24'd2717532; 8'd114: xstep_buck = 24'd2736402; 8'd115: xstep_buck = 24'd2755268;
            8'd116: xstep_buck = 24'd2774128; 8'd117: xstep_buck = 24'd2792981; 8'd118: xstep_buck = 24'd2811825; 8'd119: xstep_buck = 24'd2830657;
            8'd120: xstep_buck = 24'd2849475; 8'd121: xstep_buck = 24'd2868279; 8'd122: xstep_buck = 24'd2887065; 8'd123: xstep_buck = 24'd2905832;
            8'd124: xstep_buck = 24'd2924579; 8'd125: xstep_buck = 24'd2943302; 8'd126: xstep_buck = 24'd2962000; 8'd127: xstep_buck = 24'd2980671;
            8'd128: xstep_buck = 24'd2999313; 8'd129: xstep_buck = 24'd3017924; 8'd130: xstep_buck = 24'd3036501; 8'd131: xstep_buck = 24'd3055044;
            8'd132: xstep_buck = 24'd3073550; 8'd133: xstep_buck = 24'd3092016; 8'd134: xstep_buck = 24'd3110441; 8'd135: xstep_buck = 24'd3128823;
            8'd136: xstep_buck = 24'd3147160; 8'd137: xstep_buck = 24'd3165449; 8'd138: xstep_buck = 24'd3183689; 8'd139: xstep_buck = 24'd3201877;
            8'd140: xstep_buck = 24'd3220011; 8'd141: xstep_buck = 24'd3238090; 8'd142: xstep_buck = 24'd3256111; 8'd143: xstep_buck = 24'd3274072;
            8'd144: xstep_buck = 24'd3291971; 8'd145: xstep_buck = 24'd3309806; 8'd146: xstep_buck = 24'd3327575; 8'd147: xstep_buck = 24'd3345276;
            8'd148: xstep_buck = 24'd3362906; 8'd149: xstep_buck = 24'd3380464; 8'd150: xstep_buck = 24'd3397947; 8'd151: xstep_buck = 24'd3415353;
            8'd152: xstep_buck = 24'd3432681; 8'd153: xstep_buck = 24'd3449928; 8'd154: xstep_buck = 24'd3467092; 8'd155: xstep_buck = 24'd3484171;
            8'd156: xstep_buck = 24'd3501162; 8'd157: xstep_buck = 24'd3518065; 8'd158: xstep_buck = 24'd3534876; 8'd159: xstep_buck = 24'd3551593;
            8'd160: xstep_buck = 24'd3568216; 8'd161: xstep_buck = 24'd3584740; 8'd162: xstep_buck = 24'd3601165; 8'd163: xstep_buck = 24'd3617488;
            8'd164: xstep_buck = 24'd3633707; 8'd165: xstep_buck = 24'd3649821; 8'd166: xstep_buck = 24'd3665827; 8'd167: xstep_buck = 24'd3681722;
            8'd168: xstep_buck = 24'd3697506; 8'd169: xstep_buck = 24'd3713176; 8'd170: xstep_buck = 24'd3728730; 8'd171: xstep_buck = 24'd3744165;
            8'd172: xstep_buck = 24'd3759481; 8'd173: xstep_buck = 24'd3774675; 8'd174: xstep_buck = 24'd3789744; 8'd175: xstep_buck = 24'd3804688;
            8'd176: xstep_buck = 24'd3819504; 8'd177: xstep_buck = 24'd3834189; 8'd178: xstep_buck = 24'd3848743; 8'd179: xstep_buck = 24'd3863164;
            8'd180: xstep_buck = 24'd3877448; 8'd181: xstep_buck = 24'd3891595; 8'd182: xstep_buck = 24'd3905603; 8'd183: xstep_buck = 24'd3919469;
            8'd184: xstep_buck = 24'd3933192; 8'd185: xstep_buck = 24'd3946770; 8'd186: xstep_buck = 24'd3960201; 8'd187: xstep_buck = 24'd3973483;
            8'd188: xstep_buck = 24'd3986615; 8'd189: xstep_buck = 24'd3999595; 8'd190: xstep_buck = 24'd4012420; 8'd191: xstep_buck = 24'd4025090;
            8'd192: xstep_buck = 24'd4037602; 8'd193: xstep_buck = 24'd4049955; 8'd194: xstep_buck = 24'd4062147; 8'd195: xstep_buck = 24'd4074177;
            8'd196: xstep_buck = 24'd4086042; 8'd197: xstep_buck = 24'd4097741; 8'd198: xstep_buck = 24'd4109273; 8'd199: xstep_buck = 24'd4120635;
            8'd200: xstep_buck = 24'd4131827; 8'd201: xstep_buck = 24'd4142847; 8'd202: xstep_buck = 24'd4153692; 8'd203: xstep_buck = 24'd4164363;
            8'd204: xstep_buck = 24'd4174856; 8'd205: xstep_buck = 24'd4185171; 8'd206: xstep_buck = 24'd4195307; 8'd207: xstep_buck = 24'd4205261;
            8'd208: xstep_buck = 24'd4215033; 8'd209: xstep_buck = 24'd4224620; 8'd210: xstep_buck = 24'd4234022; 8'd211: xstep_buck = 24'd4243238;
            8'd212: xstep_buck = 24'd4252266; 8'd213: xstep_buck = 24'd4261104; 8'd214: xstep_buck = 24'd4269752; 8'd215: xstep_buck = 24'd4278208;
            8'd216: xstep_buck = 24'd4286471; 8'd217: xstep_buck = 24'd4294540; 8'd218: xstep_buck = 24'd4302414; 8'd219: xstep_buck = 24'd4310091;
            8'd220: xstep_buck = 24'd4317571; 8'd221: xstep_buck = 24'd4324852; 8'd222: xstep_buck = 24'd4331934; 8'd223: xstep_buck = 24'd4338814;
            8'd224: xstep_buck = 24'd4345494; default: xstep_buck = 24'd4351777;
        endcase
    endfunction

    logic [15:0] lp_off  [2][8];
    logic [23:0] lp_step [2][8];
    logic [14:0] lp_b0   [2][8];
    logic [15:0] lp_ve   [0:1];

    typedef enum logic [2:0] {E_IDLE, E_RD, E_TEST, E_P19, E_WB0, E_WB1, E_NEXT} ev_t;
    ev_t         ev = E_IDLE;
    logic  [8:0] ye;
    logic        eb, eclo;
    logic  [3:0] en, ek;
    logic  [7:0] er [0:7];
    logic [16:0] esum;
    logic  [2:0] fl, fj;
    logic  [7:0] lv_on;

    wire [8:0] pr1119_a = {er[3][3], esum[7:0]};
    wire [7:0] pr1119_q;

    dpram #( 9, 8 ) pr1119_inst (
        .clk_a    ( clk_sys      ),
        .enable_a ( 1'b1         ),
        .we_a     ( pr1119_wr    ),
        .addr_a   ( pr1119_waddr ),
        .din_a    ( pr1119_wdata ),
        .dout_a   (              ),
        .clk_b    ( clk_sys      ),
        .enable_b ( 1'b1         ),
        .we_b     ( 1'b0         ),
        .addr_b   ( pr1119_a     ),
        .din_b    ( 8'd0         ),
        .dout_b   ( pr1119_q     )
    );

    logic [7:0] c_wa, c_wd;
    logic [2:0] c_wl;
    logic       c_we;
    logic [7:0] c_ra  [0:7];
    logic [7:0] s_cur [0:7];

    genvar gl;
    generate
        for (gl = 0; gl < 8; gl++) begin : cache_gen
            dpram #( 8, 8 ) line_cache_inst (
                .clk_a    ( clk_sys                   ),
                .enable_a ( 1'b1                      ),
                .we_a     ( c_we && (c_wl == gl[2:0]) ),
                .addr_a   ( c_wa                      ),
                .din_a    ( c_wd                      ),
                .dout_a   (                           ),
                .clk_b    ( clk_sys                   ),
                .enable_b ( 1'b1                      ),
                .we_b     ( 1'b0                      ),
                .addr_b   ( c_ra[gl]                  ),
                .din_b    ( 8'd0                      ),
                .dout_b   ( s_cur[gl]                 )
            );
        end
    endgenerate

    function automatic [17:0] br_base(input [2:0] l);
        case (l)
            3'd0: br_base = 18'h00000; 3'd1: br_base = 18'h02000; 3'd2: br_base = 18'h04000; 3'd3: br_base = 18'h08000;
            3'd4: br_base = 18'h0C000; 3'd5: br_base = 18'h10000; 3'd6: br_base = 18'h16000; default: br_base = 18'h1C000;
        endcase
    endfunction

    function automatic [14:0] br_len(input [2:0] l);
        case (l)
            3'd0, 3'd1:       br_len = 15'h2000;
            3'd2, 3'd3, 3'd4: br_len = 15'h4000;
            default:          br_len = 15'h6000;
        endcase
    endfunction

    logic        fill_go, f_run, f_out, f_drop, fa_v, fb_v;
    logic  [4:0] f_req, f_done;
    logic [11:0] fwa0, fa_w, fb_w, f_rw;
    logic [63:0] fa_q, fb_q;

    wire [14:0] fb0       = lp_b0[eb][fl];
    wire        fdir      = lp_off[eb][fl][15];
    wire [14:0] fbyte     = {fa_w, fj};
    wire [14:0] fidx      = fdir ? (fb0 - fbyte) : (fbyte - fb0);
    wire [11:0] f_nw      = fdir ? (fwa0 - {7'd0, f_req}) : (fwa0 + {7'd0, f_req});
    wire        ev_start  = (ev == E_IDLE) && pix_ce && (h == ((core_mod == 2'd1) ? 9'd262 : 9'd259));
    wire [17:0] f_spr_off = (core_mod == 2'd0) ? {1'b0, fl, f_nw[10:0], 3'd0} :
                            (core_mod == 2'd1) ? {fl, f_nw, 3'd0} :
                                                 (br_base(fl) + {3'd0, f_nw, 3'd0});

    always_ff @(posedge clk_sys) begin
        c_we    <= 1'b0;
        spr_req <= 1'b0;
        if (reset || ev_start) begin
            f_run  <= 1'b0;
            fa_v   <= 1'b0;
            fb_v   <= 1'b0;
            f_drop <= f_out & ~spr_rdy;
            f_out  <= 1'b0;
            if (reset) f_drop <= 1'b0;
        end else begin
            if (spr_rdy && f_drop) f_drop <= 1'b0;
            if (fill_go) begin
                f_run  <= 1'b1;
                fl     <= 3'd0;
                f_req  <= 5'd0;
                f_done <= 5'd0;
                fwa0   <= lp_b0[eb][0][14:3];
            end else if (f_run) begin
                if (!lv_on[fl] || (f_done == 5'd17)) begin
                    if (!f_out && !fa_v && !fb_v) begin
                        if (fl == 3'd7) f_run <= 1'b0;
                        fl     <= fl + 3'd1;
                        f_req  <= 5'd0;
                        f_done <= 5'd0;
                        fwa0   <= lp_b0[eb][fl + 3'd1][14:3];
                    end
                end else begin
                    if (!f_out && !f_drop && !fb_v && (f_req != 5'd17)) begin
                        spr_addr <= {7'd0, f_spr_off};
                        spr_req  <= 1'b1;
                        f_rw     <= f_nw;
                        f_out    <= 1'b1;
                        f_req    <= f_req + 5'd1;
                    end
                    if (spr_rdy && f_out) f_out <= 1'b0;
                end
            end

            if (fa_v) begin
                fj <= fj + 3'd1;
                if (fidx < 15'd128) begin
                    c_wl <= fl;
                    c_wa <= {eb, fidx[6:0]};
                    c_wd <= ((core_mod == 2'd2) && ({fa_w, fj} >= br_len(fl))) ? 8'd0 : fa_q[{fj, 3'b000} +: 8];
                    c_we <= 1'b1;
                end
            end

            begin : f_buf
                logic a_free;
                a_free = !fa_v || (fj == 3'd7);
                if (fa_v && (fj == 3'd7)) f_done <= f_done + 5'd1;
                if (spr_rdy && f_out && !f_drop && f_run) begin
                    if (a_free && !fb_v) begin
                        fa_q <= spr_q;
                        fa_w <= f_rw;
                        fa_v <= 1'b1;
                        fj   <= 3'd0;
                    end else begin
                        fb_q <= spr_q;
                        fb_w <= f_rw;
                        fb_v <= 1'b1;
                        if (a_free) begin
                            fa_q <= fb_q;
                            fa_w <= fb_w;
                            fa_v <= 1'b1;
                            fj   <= 3'd0;
                        end
                    end
                end else if (a_free) begin
                    if (fb_v) begin
                        fa_q <= fb_q;
                        fa_w <= fb_w;
                        fa_v <= 1'b1;
                        fb_v <= 1'b0;
                        fj   <= 3'd0;
                    end else begin
                        fa_v <= 1'b0;
                    end
                end
            end
        end
    end

    always_ff @(posedge clk_sys) begin
        sp_we   <= 1'b0;
        fill_go <= 1'b0;
        if (reset) begin
            ev <= E_IDLE;
        end else case (ev)
            E_IDLE:
                if (pix_ce && (h == ((core_mod == 2'd1) ? 9'd262 : 9'd259))) begin
                    ye          <= (v >= 9'd262) ? (v - 9'd262) : (v + 9'd2);
                    eb          <= v[0];
                    en          <= 4'd0;
                    ek          <= 4'd0;
                    lv_on       <= 8'd0;
                    lp_ve[v[0]] <= 16'd0;
                    ev          <= (((v >= 9'd262) ? (v - 9'd262) : (v + 9'd2)) < 9'd224) ? E_RD : E_IDLE;
                end
            E_RD: begin
                ek    <= ek + 4'd1;
                sp_ra <= {1'b0, en, ek[2:0]};
                if (ek >= 4'd2) er[3'(ek - 4'd2)] <= sp_q;
                if (ek == 4'd9) ev <= E_TEST;
            end
            E_TEST: begin : e_test
                logic [9:0] s0;
                logic [7:0] er0_adj, er1_adj;
                er0_adj = (core_mod == 2'd0) ? ~er[0] : er[0];
                er1_adj = (core_mod == 2'd0) ? ~er[1] : er[1];
                s0   = {1'b0, ye} + {2'b00, er0_adj};
                esum <= {7'd0, s0} + {ye, 8'd0} + {1'b0, er1_adj, 8'd0};
                eclo <= s0[8];
                ev   <= E_P19;
                ek   <= 4'd0;
            end
            E_P19: begin : e_p19
                logic [15:0] eoff;
                logic [23:0] stp;
                ek <= ek + 4'd1;
                if (ek == 4'd2) begin
                    if (eclo && !esum[16]) begin
                        eoff = {er[7], er[6]};
                        if (!pr1119_q[er[3][2:0]]) eoff = eoff + {er[5], er[4]};
                        stp                  = (core_mod == 2'd0) ? xstep_turbo(~er[2]) :
                                               (core_mod == 2'd1) ? xstep_subroc(~er[2]) :
                                                                    xstep_buck(~er[2]);
                        lp_ve[eb][en]        <= 1'b1;
                        lp_off[eb][en[2:0]]  <= eoff;
                        lp_b0[eb][en[2:0]]   <= (core_mod == 2'd0) ? {1'b0, eoff[14:1]} : eoff[14:0];
                        lp_step[eb][en[2:0]] <= stp;
                        lv_on[en[2:0]]       <= 1'b1;
                        er[6]                <= eoff[7:0];
                        er[7]                <= eoff[15:8];
                        ev                   <= (eoff != {er[7], er[6]}) ? E_WB0 : E_NEXT;
                    end else begin
                        ev <= E_NEXT;
                    end
                end
            end
            E_WB0: begin
                sp_ra <= {1'b0, en, 3'd6};
                sp_wd <= er[6];
                sp_we <= 1'b1;
                ev    <= E_WB1;
            end
            E_WB1: begin
                sp_ra <= {1'b0, en, 3'd7};
                sp_wd <= er[7];
                sp_we <= 1'b1;
                ev    <= E_NEXT;
            end
            E_NEXT: begin
                ek <= 4'd0;
                en <= en + 4'd1;
                if (en == 4'd15) begin
                    fill_go <= 1'b1;
                    ev      <= E_IDLE;
                end else begin
                    ev <= E_RD;
                end
            end
            default: ev <= E_IDLE;
        endcase
    end

    wire         lb = v[0];
    logic [16:0] s_off  [0:7];
    logic [23:0] s_frac [0:7];
    logic  [3:0] s_lat  [0:7];
    logic  [7:0] s_plb = 8'd0;
    logic  [7:0] lst   = 8'd0;
    logic [15:0] ve    = 16'd0;
    wire         sub_tick = (div == 3'd3) || (div == 3'd7);
    wire         slot_c   = (h >= 9'd2) && (h < 9'd258) && (v < 9'd224);

    always_comb begin
        for (int l = 0; l < 8; l++) begin : c_rd
            logic [14:0] ob, ix;
            ob      = s_off[l][15:1];
            ix      = s_off[l][16] ? (lp_b0[lb][l] - ob) : (ob - lp_b0[lb][l]);
            c_ra[l] = {lb, ix[6:0]};
        end
    end

    wire [15:0] he_v = {he_hi, he_lo} & ve;

    always_ff @(posedge clk_sys) begin
        if (pix_ce && (h == 9'd319)) begin
            for (int l = 0; l < 8; l++) begin
                if (lp_ve[~v[0]][l] || lp_ve[~v[0]][l + 8]) begin
                    s_off[l]  <= (core_mod == 2'd0) ? {1'b0, lp_off[~v[0]][l]} : {lp_off[~v[0]][l], 1'b0};
                    s_frac[l] <= 24'd0;
                    s_lat[l]  <= 4'd0;
                    s_plb[l]  <= 1'b0;
                end
            end
            lst <= 8'd0;
            ve  <= lp_ve[~v[0]];
        end else if (sub_tick && slot_c) begin : s_step
            logic [7:0] lsn, live;
            lsn  = (div == 3'd3) ? (lst | he_v[15:8] | he_v[7:0]) : lst;
            live = lsn & ((road_line || (core_mod != 2'd0)) ? 8'hFF : 8'h07);
            for (int l = 0; l < 8; l++) begin : s_lvl
                logic [24:0] f;
                logic  [3:0] nib;
                logic        is_end;
                logic        step_ok;
                sprbits[l]      <= live[l] & s_lat[l][0];
                sprbits[8 + l]  <= live[l] & s_lat[l][1];
                sprbits[16 + l] <= live[l] & s_lat[l][2];
                sprbits[24 + l] <= live[l] & s_lat[l][3];
                sprplb[l]       <= live[l] & s_plb[l];
                f       = {1'b0, s_frac[l]} + {1'b0, lp_step[lb][l]};
                nib     = s_off[l][0] ? s_cur[l][3:0] : s_cur[l][7:4];
                is_end  = (core_mod == 2'd0) ? (nib[3:2] == 2'b01) :
                          (core_mod == 2'd1) ? ((nib == 4'h3) || (nib == 4'hF)) :
                                               (nib == 4'hF);
                step_ok = (core_mod == 2'd0) ? f[24] : (f >= 25'h0800000);
                if (live[l]) begin
                    if (step_ok) begin
                        s_frac[l] <= (core_mod == 2'd0) ? f[23:0] : 24'(f - 25'h0800000);
                        s_lat[l]  <= nib;
                        s_plb[l]  <= (core_mod == 2'd1) ? !(nib == 4'h0 || nib == 4'h3 || nib == 4'hC || nib == 4'hF) :
                                                          ((nib != 4'h0) && (nib != 4'hF));
                        if (is_end) lsn[l] = 1'b0;
                        s_off[l] <= s_off[l][16] ? (s_off[l] - 17'd1) : (s_off[l] + 17'd1);
                    end else begin
                        s_frac[l] <= f[23:0];
                    end
                end
            end
            lst <= lsn;
        end
    end

endmodule

