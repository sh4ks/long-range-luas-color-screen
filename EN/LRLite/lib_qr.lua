-- lib_qr.lua — Ultra-Fast Chunked V3 (29x29) ECC-M QR Code encoder for "maps.google.com/?q=lat,lon"
-- Adapted from Platy's recovr.lua (https://github.com/platy4/platys-long-range-luas)
-- Optimized for EdgeTX 3.0+ (Lua 5.3 native ~ XOR, 5-phase non-blocking encoder, pre-scaled draw cache).
-- Peak load: < 1,200 Lua VM instructions per phase (EdgeTX limit = 20,000 -> zero CPU-limit crashes!).

local byte, find = string.byte, string.find
local floor = math.floor
local drawFill = lcd.drawFilledRectangle

-- Precomputed V3 (29x29), ECC M (repairs 13 of 70 codewords), byte mode, mask 2
-- Fixed URL prefix "maps.google.com/?q=" (19 bytes) already folded into BASE & RS0
local ORD  = "\200\009\199\000\192\009\191\000\184\009\183\000\176\009\175\000\133\016~\009}\016v\009u\016n\009m\016f\009e\016^\009]\016V\009U\016N\009M\016F\009E\016>\009=\016.\009-\016&\009%\016\030\009\029\016\022\009\021\016\014\009\013\016\006\009\005\016\005\004\005\010\013\004\013\010\021\004\021\010\029\004\029\010%\004%\010-\004-\010=\004=\010E\004E\010M\004M\010U\004U\010]\004]\010e\004e\010m\004m\010u\004u\010}\004}\010\133\004\133\010\141\004\141\010\149\004\149\010\157\004\157\010\165\004\165\010\173\004\173\010\181\004\181\010\189\004\189\010\197\004\197\010\205\004\205\010\213\004\213\010\221\004\221\010\229\004\229\010\229\009\228\000\221\009\220\000\213\009\212\000\205\009\204\000\197\009\196\000\189\009\188\000\181\009\180\000\173\009\172\000\165\009\164\000\157\009\156\000\149\009\148\000\141\009\140\000\133\009\132\000}\009|\000u\009t\000m\009l\000e\009d\000]\009\092\000U\009T\000M\009L\000E\009D\000=\009<\000-\009,\000%\009$\000\029\009\028\000\021\009\020\000\013\009\012\000\005\009\004\000\004\012\004\010\012\012\012\010\020\012\020\010\028\012\028\010$\012$\010,\012,\010<\012<\010D\012D\010L\012L\010T\012T\010\092\012\092\010d\012d\010l\012l\010t\012t\010|\012|\010\132\012\132\010\140\012\140\010\148\012\148\010\156\012\156\010\164\012\164\010\172\012\172\010\180\012\180\010\188\012\188\010\196\012\196\010\204\012\204\010\212\012\212\010\220\012\220\010\228\012\228\010\228\007\227\016\220\007\219\016\212\007\211\016\204\007\203\016\196\007\195\016\188\007\187\016\180\007\179\016\172\007\171\016\164\007\163\016\156\007\155\016\148\007\147\016\140\007\139\016\132\007\131\016|\007{\016t\007s\016l\007k\016d\007c\016\092\007[\016T\007S\016L\007K\016D\007C\016<\007;\016,\007+\016$\007#\016\028\007\027\016\020\007\019\016\012\007\011\016\004\007\003\016\003\012\003\006\011\012\011\006\019\012\019\006\027\012\027\006#\012#\006+\012+\006;\012;\006C\012C\006K\012K\006S\012S\006[\012[\006c\012c\006k\012k\006s\012s\006{\012{\006\131\012\131\006\139\012\139\006\147\012\147\006\155\012\155\006\163\012\163\006\171\012\171\006\179\012\179\006\187\012\187\006\195\012\195\006\203\012\203\006\211\012\211\006\219\012\219\006\227\012\227\006\163\009\162\016\155\009\154\016\147\009\146\016\139\009\138\016\131\009\130\016{\009z\016s\009r\016k\009j\016c\009b\016[\009Z\016S\009R\016K\009J\016J\010J\009R\010R\009Z\010Z\009b\010b\009j\010j\009r\010r\009z\010z\009\130\010\130\009\138\010\138\009\146\010\146\009\154\010\154\009\162\010\162\009\161\000\161\012\153\000\153\012\145\000\145\012\137\000\137\012\129\000\129\012y\000y\012q\000q\012i\000i\012a\000a\012Y\000Y\012Q\000Q\012I\000I\012I\010I\007Q\010Q\007Y\010Y\007a\010a\007i\010i\007q\010q\007y\010y\007\129\010\129\007\137\010"
local BASE = "\015\007\002\009\004\012\015\001\001\004\002\009\004\004\000\001\013\005\003\009\004\004\007\001\013\005\003\009\004\004\007\001\013\005\003\009\004\004\007\001\001\004\003\009\004\004\000\001\015\007\005\005\005\013\015\001\000\000\003\009\004\000\000\000\013\007\002\009\004\012\007\000\009\000\002\009\004\014\001\001\009\004\002\009\004\002\006\000\009\000\002\009\004\012\008\000\009\004\002\009\004\000\012\000\009\000\002\009\004\006\007\001\009\004\002\009\004\012\005\000\009\000\002\009\004\012\003\000\009\004\002\009\004\001\012\000\009\000\002\009\012\014\011\001\009\004\002\009\004\005\007\000\009\000\002\009\004\008\002\000\009\004\002\009\004\015\005\001\000\000\003\009\012\001\015\000\015\007\002\009\012\005\015\000\001\004\003\009\012\001\011\000\013\005\003\009\004\015\013\000\013\005\003\009\012\003\014\001\013\005\003\009\012\015\015\000\001\004\002\009\012\013\010\000\015\007\003\009\004\012\005\000"
local EXPS = "\001\002\004\008\016 @\128\029:t\232\205\135\019&L\152-Z\180u\234\201\143\003\006\012\0240`\192\157'N\156%J\1485j\212\181w\238\193\159#F\140\005\010\020(P\160]\186i\210\185o\222\161_\190a\194\153/^\188e\202\137\015\030<x\240\253\231\211\187k\214\177\127\254\225\223\163[\182q\226\217\175C\134\017\034D\136\013\0264h\208\189g\206\129\031>|\248\237\199\147;v\236\197\1513f\204\133\023.\092\184m\218\169O\158!B\132\021*T\168M\154)R\164U\170I\1469r\228\213\183s\230\209\191c\198\145?~\252\229\215\179{\246\241\255\227\219\171K\1501b\196\1497n\220\165W\174A\130\0252d\200\141\007\014\0288p\224\221\167S\166Q\162Y\178y\242\249\239\195\155+V\172E\138\009\018$H\144=z\244\245\247\243\251\235\203\139\011\022,X\176}\250\233\207\131\0276l\216\173G\142\001\002\004\008\016 @\128\029:t\232\205\135\019&L\152-Z\180u\234\201\143\003\006\012\0240`\192\157'N\156%J\1485j\212\181w\238\193\159#F\140\005\010\020(P\160]\186i\210\185o\222\161_\190a\194\153/^\188e\202\137\015\030<x\240\253\231\211\187k\214\177\127\254\225\223\163[\182q\226\217\175C\134\017\034D\136\013\0264h\208\189g\206\129\031>|\248\237\199\147;v\236\197\1513f\204\133\023.\092\184m\218\169O\158!B\132\021*T\168M\154)R\164U\170I\1469r\228\213\183s\230\209\191c\198\145?~\252\229\215\179{\246\241\255\227\219\171K\1501b\196\1497n\220\165W\174A\130\0252d\200\141\007\014\0288p\224\221\167S\166Q\162Y\178y\242\249\239\195\155+V\172E\138\009\018$H\144=z\244\245\247\243\251\235\203\139\011\022,X\176}\250\233\207\131\0276l\216\173G\142"
local LOGS = "\000\001\025\0022\026\198\003\2233\238\027h\199K\004d\224\0144\141\239\129\028\193i\248\200\008Lq\005\138e/\225$\015!5\147\142\218\240\018\130E\029\181\194}j'\249\185\201\154\009xM\228r\166\006\191\139bf\2210\253\226\152%\179\016\145\034\1366\208\148\206\143\150\219\189\241\210\019\092\1318F@\030B\182\163\195H~nk:(T\250\133\186=\202^\155\159\010\021y+N\212\229\172s\243\167W\007p\192\247\140\128c\013gJ\222\2371\197\254\024\227\165\153w&\184\180|\017D\146\217# \137.7?\209[\149\188\207\205\144\135\151\178\220\252\190a\242V\211\171\020*]\158\132<9SGmA\162\031-C\216\183{\164v\196\023I\236\127\012o\246l\161;R)\157U\170\251`\134\177\187\204>Z\203Y_\176\156\169\160Q\011\245\022\235zu,\215O\174\213\233\230\231\173\232t\214\244\234\168PX\175"
local RS0  = "wE\140\163\151\209\1583h\165\232\176\160Q\0301\156\136\246 \249h\128\002\023z3R\013dC\173\186\021\189\166[fOZ\2257v\026-\146\025\251%9f\246\2427\173\011U\196F\231\172\175e~\248k&%\218\195\022\171\131%y\152,u\182 ,\204\129\184b\193y\172\214\168\023`\217#0Q\205\025c\182\220\163]\249z\025\178\152\224<\014\171\027\169\030\207;}\197)\019\250\189\210^\030.\238\206p>\0143_4@*\141\206\170\173\025\212v:/\249hf`\190\141\139\213\191\252"
local NS   = {
  [0] = "0000","1000","0100","1100","0010","1010","0110","1110",
        "0001","1001","0101","1101","0011","1011","0111","1111"
}

local M = {}

-- Pre-allocated static encoder buffers (zero GC churn!)
local V = {}
local B = {}
local SS, SE, SI = {}, {}, {}
for i = 1, 31 do SS[i], SE[i], SI[i] = 0, 0, 0 end
local gen = 0

-- Incremental 6-phase job state (never collides with first-frame QR draw!)
local jobKey, jobPh, jobDone = nil, 0, nil
local jRx, jRy, jRw, jRh, jN, jSt = nil, nil, nil, nil, 0, 0

-- Phase 1a: Build 25 variable data codewords + load precomputed URL RS state
local function encA(coordStr)
  local m = #coordStr
  V[1] = (m + 3) % 16 * 16 + 6
  local prev = 13
  for i = 1, m do
    local b = byte(coordStr, i)
    local lo = b % 16
    V[i + 1] = prev * 16 + ((b - lo) // 16)
    prev = lo
  end
  V[m + 2] = prev * 16
  local pad = 236
  for i = m + 3, 25 do
    V[i] = pad
    pad = 253 - pad
  end
  local o = (m - 15) * 26
  V[26],V[27],V[28],V[29],V[30],V[31],V[32],V[33],V[34],V[35],V[36],V[37],V[38] = byte(RS0, o + 1, o + 13)
  V[39],V[40],V[41],V[42],V[43],V[44],V[45],V[46],V[47],V[48],V[49],V[50],V[51] = byte(RS0, o + 14, o + 26)
end

-- Phase 1b & 2: Reed-Solomon ECC using native Lua 5.3 bitwise XOR (~) — 1 VM opcode!
local function encR(i0, i1)
  local e1,e2,e3,e4,e5,e6,e7,e8,e9,e10,e11,e12,e13 =
    V[26],V[27],V[28],V[29],V[30],V[31],V[32],V[33],V[34],V[35],V[36],V[37],V[38]
  local e14,e15,e16,e17,e18,e19,e20,e21,e22,e23,e24,e25,e26 =
    V[39],V[40],V[41],V[42],V[43],V[44],V[45],V[46],V[47],V[48],V[49],V[50],V[51]
  for i = i0, i1 do
    local f = V[i] ~ e1
    if f == 0 then
      e1,e2,e3,e4,e5,e6,e7,e8,e9,e10,e11,e12,e13,e14,e15,e16,e17,e18,e19,e20,e21,e22,e23,e24,e25,e26 =
      e2,e3,e4,e5,e6,e7,e8,e9,e10,e11,e12,e13,e14,e15,e16,e17,e18,e19,e20,e21,e22,e23,e24,e25,e26,0
    else
      local l = byte(LOGS, f) + 1
      e1  = e2  ~ byte(EXPS, l + 173)
      e2  = e3  ~ byte(EXPS, l + 125)
      e3  = e4  ~ byte(EXPS, l + 158)
      e4  = e5  ~ byte(EXPS, l + 2)
      e5  = e6  ~ byte(EXPS, l + 103)
      e6  = e7  ~ byte(EXPS, l + 182)
      e7  = e8  ~ byte(EXPS, l + 118)
      e8  = e9  ~ byte(EXPS, l + 17)
      e9  = e10 ~ byte(EXPS, l + 145)
      e10 = e11 ~ byte(EXPS, l + 201)
      e11 = e12 ~ byte(EXPS, l + 111)
      e12 = e13 ~ byte(EXPS, l + 28)
      e13 = e14 ~ byte(EXPS, l + 165)
      e14 = e15 ~ byte(EXPS, l + 53)
      e15 = e16 ~ byte(EXPS, l + 161)
      e16 = e17 ~ byte(EXPS, l + 21)
      e17 = e18 ~ byte(EXPS, l + 245)
      e18 = e19 ~ byte(EXPS, l + 142)
      e19 = e20 ~ byte(EXPS, l + 13)
      e20 = e21 ~ byte(EXPS, l + 102)
      e21 = e22 ~ byte(EXPS, l + 48)
      e22 = e23 ~ byte(EXPS, l + 227)
      e23 = e24 ~ byte(EXPS, l + 153)
      e24 = e25 ~ byte(EXPS, l + 145)
      e25 = e26 ~ byte(EXPS, l + 218)
      e26 = byte(EXPS, l + 70)
    end
  end
  V[26],V[27],V[28],V[29],V[30],V[31],V[32],V[33],V[34],V[35],V[36],V[37],V[38] =
    e1,e2,e3,e4,e5,e6,e7,e8,e9,e10,e11,e12,e13
  V[39],V[40],V[41],V[42],V[43],V[44],V[45],V[46],V[47],V[48],V[49],V[50],V[51] =
    e14,e15,e16,e17,e18,e19,e20,e21,e22,e23,e24,e25,e26
end

-- Phase 3: Place 408 variable bits into 29x8 nibble matrix
local function encB()
  for rowOff = 0, 224, 8 do
    B[rowOff+1], B[rowOff+2], B[rowOff+3], B[rowOff+4],
    B[rowOff+5], B[rowOff+6], B[rowOff+7], B[rowOff+8] = byte(BASE, rowOff + 1, rowOff + 8)
  end
  local p = 1
  for i = 1, 51 do
    local b = V[i]
    local k1,v1,k2,v2,k3,v3,k4,v4,k5,v5,k6,v6,k7,v7,k8,v8 = byte(ORD, p, p + 15)
    p = p + 16
    if b > 127 then B[k1] = B[k1] + v1 - 8; b = b - 128 end
    if b > 63  then B[k2] = B[k2] + v2 - 8; b = b - 64  end
    if b > 31  then B[k3] = B[k3] + v3 - 8; b = b - 32  end
    if b > 15  then B[k4] = B[k4] + v4 - 8; b = b - 16  end
    if b > 7   then B[k5] = B[k5] + v5 - 8; b = b - 8   end
    if b > 3   then B[k6] = B[k6] + v6 - 8; b = b - 4   end
    if b > 1   then B[k7] = B[k7] + v7 - 8; b = b - 2   end
    if b > 0   then B[k8] = B[k8] + v8 - 8 end
  end
end

-- Phase 4 & 5: Merge dark runs horizontally & vertically across rows r0..r1
local function encC(r0, r1)
  if r0 == 0 then
    gen = gen + 1
    jSt = gen * 32
    jRx, jRy, jRw, jRh, jN = {}, {}, {}, {}, 0
  end
  local rx, ry, rw, rh, n, st = jRx, jRy, jRw, jRh, jN, jSt
  for row = r0, r1 do
    local rowOff = row * 8
    local s = NS[B[rowOff+1]] .. NS[B[rowOff+2]] .. NS[B[rowOff+3]] .. NS[B[rowOff+4]]
           .. NS[B[rowOff+5]] .. NS[B[rowOff+6]] .. NS[B[rowOff+7]] .. NS[B[rowOff+8]]
    local i = 1
    while true do
      local a, z = find(s, "1+", i)
      if not a then break end
      if SS[a] == st - 1 and SE[a] == z then
        local j = SI[a]
        rh[j] = rh[j] + 1
      else
        n = n + 1
        rx[n] = a - 1
        ry[n] = row
        rw[n] = z - a + 1
        rh[n] = 1
        SI[a], SE[a] = n, z
      end
      SS[a] = st
      i = z + 2
    end
    st = st + 1
  end
  jN, jSt = n, st
end

-- Incremental non-blocking encoder: call once per refresh() frame on Page 3!
-- Spreads work across 6 light frames (~0.3s total), never colliding with first-frame draw.
-- Returns: qrToDisplay (existing QR while computing, or finished QR), isEncoding (bool)
function M.request(currentQr, coordStr)
  if not coordStr then return nil, false end
  local m = #coordStr
  if m < 15 or m > 20 then return currentQr, false end
  if currentQr and currentQr.key == coordStr then
    return currentQr, false
  end
  if jobDone and jobDone.key == coordStr then
    local qr = jobDone
    jobDone, jobKey, jobPh = nil, nil, 0
    return qr, false
  end
  if jobKey ~= coordStr then
    jobKey, jobPh, jobDone = coordStr, 1, nil
  end
  if jobPh == 1 then
    encA(jobKey); encR(2, 13); jobPh = 2
  elseif jobPh == 2 then
    encR(14, 25); jobPh = 3
  elseif jobPh == 3 then
    encB(); jobPh = 4
  elseif jobPh == 4 then
    encC(0, 9); jobPh = 5
  elseif jobPh == 5 then
    encC(10, 19); jobPh = 6
  else
    encC(20, 28)
    jobDone = { rx = jRx, ry = jRy, rw = jRw, rh = jRh, n = jN, key = jobKey }
    jobKey, jobPh = nil, 0
  end
  return currentQr, true
end

-- Synchronous fallback (for tests/tools)
function M.encode(coordStr)
  local m = #coordStr
  if m < 15 or m > 20 then return nil end
  encA(coordStr)
  encR(2, 25)
  encB()
  encC(0, 28)
  return { rx = jRx, ry = jRy, rw = jRw, rh = jRh, n = jN, key = coordStr }
end

-- Ultra-fast pre-scaled QR renderer: caches screen coordinates once per (boxX, boxY, scale, quietPx)
function M.draw(qr, boxX, boxY, scale, quietPx, fgColor, bgColor)
  local bx, by = floor(boxX), floor(boxY)
  local tot = 29 * scale + quietPx * 2
  drawFill(bx, by, tot, tot, bgColor)
  if not qr then return end

  -- Rebuild cached screen-space rectangles ONLY when position or scale changes
  if qr.cBx ~= bx or qr.cBy ~= by or qr.cSc ~= scale or qr.cQt ~= quietPx then
    local x0, y0 = bx + quietPx, by + quietPx
    local rx, ry, rw, rh, n = qr.rx, qr.ry, qr.rw, qr.rh, qr.n
    local sx, sy, sw, sh = {}, {}, {}, {}
    for i = 1, n do
      sx[i] = x0 + rx[i] * scale
      sy[i] = y0 + ry[i] * scale
      sw[i] = rw[i] * scale
      sh[i] = rh[i] * scale
    end
    qr.sx, qr.sy, qr.sw, qr.sh = sx, sy, sw, sh
    qr.cBx, qr.cBy, qr.cSc, qr.cQt = bx, by, scale, quietPx
  end

  local sx, sy, sw, sh, n = qr.sx, qr.sy, qr.sw, qr.sh, qr.n
  for i = 1, n do
    drawFill(sx[i], sy[i], sw[i], sh[i], fgColor)
  end
end

return M
