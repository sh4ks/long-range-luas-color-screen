-- LRLite: Ultra-Light Optimized Monochrome Long-Range Suite for RadioMaster TX15 Max
-- 480x320 RGB (Pure Black & White), EdgeTX 3.0+ (Lua 5.3), Zero-Allocation Hot Loop.
--
-- Optimizations for minimal TX15 Max CPU & RAM load:
--   - Zero per-frame table allocations (pre-allocated ring, polygon & touch buffers)
--   - Precomputed Roll Arc sin/cos tables (zero trig in static arc loop)
--   - Cached formatted strings & cached text widths (sizeText only called on value change)
--   - getDateTime() polled once every 5s (not every frame!)
--   - 5 Hz telemetry sampling (matches ELRS 150Hz @ 1:32) / 1 Hz minimal background loop
--
-- 3 Swipeable Monochrome Screens:
--   1 PREFLT  : Link RF (TX mW, VTX mW, ANT1/ANT2, LQ, SNR), Power (Pack V, A, mAh, TX15), GPS & 30s Ring
--   2 HORIZON : Full-Height PFD (Scrolling Speed & Alt tapes, GS & 3D km/h, ALT m, TX/VTX mW,
--               A/mAh, VSpd chevrons, Curved Roll Arc, 3-Triangle Horizon, P/R Axes, RTH Pop-Up)
--   3 QR / 30s: High-Contrast Google Maps QR Code + 30-Second Rolling GPS History (-0s..-29s)
--               Saved to /LOGS/LR_30S/last30s.csv (fallback: /LOGS/lr_last30s.csv)

local WIDGET_DIR = "/WIDGETS/LRLite/"
local LANG_CODE  = "FR"  -- "FR" = Full Francais | "EN" = Full English
local DIR_FILE   = "/LOGS/LR_30S/last30s.csv"
local FALL_FILE  = "/LOGS/lr_last30s.csv"
local THEME_CFG  = "/LOGS/lr_lite_theme.cfg"
local RTH_SWITCH = nil   -- Optionnel: switch physique ex. "sf" ou "sc" (nil = detection auto via FM)

local SAMPLE_T   = 20    -- Visible telemetry refresh (200 ms = 5 Hz, matched to ELRS 150Hz 1:32)
local BG_T       = 100   -- Background refresh (1.0 s exact for 30s rolling GPS ring)
local RING_SEC   = 30    -- 30-second rolling GPS ring in RAM (written to SD ONLY on radio link loss!)
local HOME_SATS  = 5
local REHOME_M   = 30
local RTH_POP_T  = 400   -- RTH pop-up duration (4 s)

-- Localized standard & LCD functions (minimal VM lookups)
local floor, abs, sin, cos, sqrt = math.floor, math.abs, math.sin, math.cos, math.sqrt
local fmt, byte, sub, match, find, upper =
  string.format, string.byte, string.sub, string.match, string.find, string.upper
local getValue, getTime, getFieldInfo, getDateTime =
  getValue, getTime, getFieldInfo, getDateTime
local drawFill, drawRect, drawLine, drawTri =
  lcd.drawFilledRectangle, lcd.drawRectangle, lcd.drawLine, lcd.drawFilledTriangle
local drawFCir, drawText, sizeText =
  lcd.drawFilledCircle, lcd.drawText, lcd.sizeText

local DEG2RAD = 0.0174532925

local options = {
  { "QuadMode", BOOL, 1 }, -- 1 = Quad (-30 deg cruise line), 0 = Wing (0 deg)
  { "PitchInv", BOOL, 0 }, -- 1 = Invert pitch axis
  { "RollInv",  BOOL, 0 }, -- 1 = Invert roll axis
}

local qrLib = assert(loadScript(WIDGET_DIR .. "lib_qr.lua"))()

-- Base Carbon & White Surfaces + RadioMaster AG02 CNC Gimbal Color Themes (precomputed ONCE at load!)
local K0 = lcd.RGB(0, 0, 0)       -- Pure Black
local K1 = lcd.RGB(14, 14, 14)    -- Deep Matte Carbon
local K2 = lcd.RGB(30, 30, 30)    -- Dark Graphite
local K3 = lcd.RGB(62, 62, 62)    -- Neutral Gray
local K4 = lcd.RGB(118, 118, 118) -- Steel Gray
local K5 = lcd.RGB(188, 188, 188) -- Bright Silver
local KW = lcd.RGB(255, 255, 255) -- Pure White

-- Official RadioMaster AG02 CNC Anodized Gimbal Colors (+ RadioMaster Orange)
local AG02_THEMES = {
  { en = "GOLD", fr = "OR",   a = lcd.RGB(255, 196, 28),  a2 = lcd.RGB(255, 228, 128), dk = lcd.RGB(62, 46, 8),   gnd = lcd.RGB(112, 78, 16), bdr = lcd.RGB(130, 96, 22)  },
  { en = "RED",  fr = "ROUG", a = lcd.RGB(255, 42, 54),   a2 = lcd.RGB(255, 130, 88),  dk = lcd.RGB(72, 12, 18),  gnd = lcd.RGB(116, 24, 30), bdr = lcd.RGB(132, 36, 44)  },
  { en = "BLK",  fr = "NOIR", a = KW,                     a2 = K5,                     dk = K2,                   gnd = K3,                   bdr = K4                      },
  { en = "BLUE", fr = "BLEU", a = lcd.RGB(42, 164, 255),  a2 = lcd.RGB(130, 214, 255), dk = lcd.RGB(12, 44, 76),  gnd = lcd.RGB(24, 68, 116), bdr = lcd.RGB(38, 102, 162) },
  { en = "GRN",  fr = "VERT", a = lcd.RGB(36, 236, 112),  a2 = lcd.RGB(145, 255, 182), dk = lcd.RGB(12, 56, 28),  gnd = lcd.RGB(20, 92, 46),  bdr = lcd.RGB(34, 128, 68)  },
  { en = "PURP", fr = "VIOL", a = lcd.RGB(196, 86, 255),  a2 = lcd.RGB(232, 162, 255), dk = lcd.RGB(52, 18, 76),  gnd = lcd.RGB(82, 32, 116), bdr = lcd.RGB(116, 52, 158) },
  { en = "ORG",  fr = "ORG",  a = lcd.RGB(255, 108, 0),   a2 = lcd.RGB(255, 196, 28),  dk = lcd.RGB(68, 28, 4),   gnd = lcd.RGB(132, 54, 12), bdr = lcd.RGB(142, 68, 18)  },
}
local function themeLabel(idx)
  local th = AG02_THEMES[idx] or AG02_THEMES[1]
  return (LANG_CODE == "EN") and th.en or th.fr
end
local KA, KA2, KAD, KGND, KBDR = AG02_THEMES[1].a, AG02_THEMES[1].a2, AG02_THEMES[1].dk, AG02_THEMES[1].gnd, AG02_THEMES[1].bdr
local function applyTheme(idx)
  local th = AG02_THEMES[idx] or AG02_THEMES[1]
  KA, KA2, KAD, KGND, KBDR = th.a, th.a2, th.dk, th.gnd, th.bdr
end

-- Pre-allocated static geometry buffers (ZERO per-frame allocations!)
local pxBuf, pyBuf = { 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0 }
local rxBuf, ryBuf = { 0, 0, 0, 0 },    { 0, 0, 0, 0 }

-- Precomputed Roll Arc sin/cos tables (computed ONCE at load time!)
local ARC_SIN, ARC_COS = {}, {}
for i = 0, 12 do
  local a = (-60 + i * 10) * DEG2RAD
  ARC_SIN[i + 1], ARC_COS[i + 1] = sin(a), cos(a)
end
local TICK_SIN, TICK_COS, TICK_LEN = {}, {}, {}
local TICK_DEGS = { -60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60 }
for i = 1, #TICK_DEGS do
  local d = TICK_DEGS[i]
  local a = d * DEG2RAD
  TICK_SIN[i], TICK_COS[i] = sin(a), cos(a)
  TICK_LEN[i] = (d == 0 or abs(d) == 30 or abs(d) == 60) and 8 or 5
end

-- Full Native Localization (FR / EN — selected once at load time, zero runtime CPU cost!)
local L = (LANG_CODE == "EN") and {
  tabs      = { "1 PREFLT", "2 HORIZON", "3 QR / 30s" },
  noData    = "NO DATA",
  lost      = "LOST ",
  saved     = "SAVED ",
  rthAct    = "RTH ACTIVE",
  fullHint  = "DOUBLE-TAP or ENTER -> FULL SCREEN",
  touchHint = "Double-tap -> Touch",
  rfHdr     = "RF LINK",
  pwrHdr    = "POWER",
  gpsHdr    = "GPS LOCK",
  vtxPwr    = "VTX PWR",
  dronePack = "DRONE PACK",
  txBat     = "TX15 BAT",
  profQuad  = "MODE: QUAD -30",
  profWing  = "MODE: WING 0",
  satsLbl   = "SATELLITES",
  homeOk    = "HOME LOCKED",
  homeWait  = "WAIT HOME",
  ringP     = "RING 30s: %d/%ds",
  ringP0    = "RING 30s: 0/30s",
  btnQuad   = "QUAD (-30)",
  btnWing   = "WING (0)",
  btnHome   = "SET HOME",
  noAtt     = "NO ATTITUDE",
  pillQuad  = "QUAD",
  pillWing  = "WING",
  gsLbl     = "GS km/h",
  vspdLbl   = "VSPD",
  west      = "W",
  qrUpd     = "UPDATING QR...",
  qrLive    = "GOOGLE MAPS QR (LIVE)",
  qrLast    = "GOOGLE MAPS QR (LAST)",
  qrAgo     = "GOOGLE MAPS QR (-%ds)",
  ringAct   = "30s RING ACTIVE",
  ramInfo   = "30s BUFFER IN RAM",
  sdInfo    = "AUTO SD + QR CODE",
  lossInfo  = "ON RADIO LINK LOSS",
  btnGenQr  = "BUILD QR",
  qrBuild   = "BUILDING QR...",
  noFix     = "NO GPS FIX",
  waitSat   = "Waiting satellites...",
  waitTel   = "Waiting telemetry...",
  lastLive  = "LAST (LIVE)",
  lastZero  = "LAST (-0s)",
  ringEmpty = "RING 30s : 0 / 30",
  distHome  = "HOME DIST",
  altRel    = "REL ALT",
  gpsSpd    = "GPS / SPD",
  lnkPack   = "LINK / PACK",
  btnLast   = "LAST",
  scrubHint = "30s GPS RING BUFFER",
  packLbl   = "PACK",
  homeTag   = "HOME: ",
  rthTitle  = "RETURN TO HOME",
  rthSub    = "RTH / GPS RESCUE ACTIVE",
  rthAlt    = "ALTITUDE",
  rthPack   = "PACK",
  rthOk     = "OK (HIDE)",
} or {
  tabs      = { "1 PREVOL", "2 HORIZON", "3 QR / 30s" },
  noData    = "SANS SIGNAL",
  lost      = "PERDU ",
  saved     = "SAUVE ",
  rthAct    = "RTH ACTIF",
  fullHint  = "DOUBLE-CLIC ou ENTREE -> PLEIN ECRAN",
  touchHint = "Double-clic -> Tactile",
  rfHdr     = "LIEN RF",
  pwrHdr    = "ALIMENTATION",
  gpsHdr    = "SIGNAL GPS",
  vtxPwr    = "PUISS VTX",
  dronePack = "BATT DRONE",
  txBat     = "BAT TX15",
  profQuad  = "PROFIL: QUAD -30",
  profWing  = "PROFIL: AILE 0",
  satsLbl   = "SATELLITES",
  homeOk    = "BASE VERROUILLEE",
  homeWait  = "ATTENTE BASE",
  ringP     = "MEM 30s: %d/%ds",
  ringP0    = "MEM 30s: 0/30s",
  btnQuad   = "QUAD (-30)",
  btnWing   = "AILE (0)",
  btnHome   = "FIXER BASE",
  noAtt     = "ATTENTE ATTITUDE",
  pillQuad  = "QUAD",
  pillWing  = "AILE",
  gsLbl     = "SOL km/h",
  vspdLbl   = "V.VERT",
  west      = "O",
  qrUpd     = "ACTUALISATION QR...",
  qrLive    = "QR GOOGLE MAPS (DIRECT)",
  qrLast    = "QR GOOGLE MAPS (DERN.)",
  qrAgo     = "QR GOOGLE MAPS (-%ds)",
  ringAct   = "MEMOIRE 30s ACTIVE",
  ramInfo   = "STOCKAGE 30s EN RAM",
  sdInfo    = "SAUVE SD + QR AUTO",
  lossInfo  = "SI PERTE LIEN RADIO",
  btnGenQr  = "GENERER QR",
  qrBuild   = "CALCUL QR...",
  noFix     = "AUCUN SIGNAL GPS",
  waitSat   = "Attente satellites...",
  waitTel   = "Attente telemetrie...",
  lastLive  = "ACTUEL (DIRECT)",
  lastZero  = "DERNIER (-0s)",
  ringEmpty = "MEM 30s : 0 / 30",
  distHome  = "DIST BASE",
  altRel    = "ALT REL",
  gpsSpd    = "GPS / VIT",
  lnkPack   = "LIEN / BATT",
  btnLast   = "ACTU",
  scrubHint = "MEMOIRE GPS 30 SEC",
  packLbl   = "BATT",
  homeTag   = "BASE: ",
  rthTitle  = "RETOUR A LA BASE",
  rthSub    = "RETOUR AUTO GPS ENCLENCHE",
  rthAlt    = "ALTITUDE",
  rthPack   = "BATTERIE",
  rthOk     = "OK (MASQUER)",
}

local PAGE_LABELS = L.tabs
local VTX_PRESETS = { "--", "25mW", "100mW", "200mW", "400mW", "600mW", "800mW", "1W", "1.6W", "2.5W" }

-- Memoized 2-level text-width cache (ZERO string concat, eliminates ~40 C++ sizeText() calls/frame!)
local wCache = {}
local wCount = 0
local function cachedWidth(s, fl)
  local t = wCache[fl]
  if not t then t = {}; wCache[fl] = t end
  local w = t[s]
  if w then return w end
  w = sizeText(s, fl)
  if wCount > 180 then wCache = {}; wCount = 0; t = {}; wCache[fl] = t end
  t[s] = w
  wCount = wCount + 1
  return w
end

local function tLeft(x, y, s, fl, col)   drawText(floor(x), floor(y), s, fl + col) end
local function tCenter(cx, y, s, fl, col)
  drawText(floor(cx - cachedWidth(s, fl) * 0.5), floor(y), s, fl + col)
end
local function tRight(rx, y, s, fl, col)
  drawText(floor(rx - cachedWidth(s, fl)), floor(y), s, fl + col)
end

-- ---------------------------------------------------------------------- Formatting & Math Helpers
local function fid(n) local f = getFieldInfo(n) return f and f.id or nil end

local function fcoord(v)
  local sg = ""
  if v < 0 then sg = "-"; v = -v end
  local d = floor(v)
  local f = floor((v - d) * 100000 + 0.5)
  if f > 99999 then d = d + 1; f = 0 end
  return fmt("%s%d.%05d", sg, d, f)
end

local function fdist(d)
  if not d or d < 0 then d = 0 end
  if d < 999.5 then return fmt("%d m", floor(d + 0.5)) end
  if d < 9995 then local k = floor(d / 10 + 0.5); return fmt("%d.%02d km", floor(k / 100), k % 100) end
  if d < 99950 then local k = floor(d / 100 + 0.5); return fmt("%d.%d km", floor(k / 10), k % 10) end
  return fmt("%d km", floor(d / 1000 + 0.5))
end

local function fkmSplit(m)
  local sg = ""
  if m < 0 then sg = "-"; m = -m end
  if m < 999.5 then local v = floor(m + 0.5); return fmt("%s%d", v > 0 and sg or "", v), "m" end
  if m < 9995 then local k = floor(m / 10 + 0.5); return fmt("%s%d.%02d", sg, floor(k / 100), k % 100), "km" end
  local k = floor(m / 100 + 0.5)
  return fmt("%s%d.%d", sg, floor(k / 10), k % 10), "km"
end

local function fage(s)
  s = floor(s)
  if s < 0 then s = 0 end
  if s < 60 then return fmt("%ds", s) end
  local m = floor(s / 60)
  if s < 600 then return fmt("%dm%02ds", m, s % 60) end
  if s < 3600 then return fmt("%dm", m) end
  local h = floor(s / 3600)
  return fmt("%dh%02dm", h, m % 60)
end

local function distMeters(la1, lo1, la2, lo2)
  local dy = (la2 - la1) * 111195
  local dl = lo2 - lo1
  if dl > 180 then dl = dl - 360 elseif dl < -180 then dl = dl + 360 end
  local dx = dl * 111195 * cos(la1 * DEG2RAD)
  return sqrt(dx * dx + dy * dy), dx, dy
end

local function drawThickLine(x1, y1, x2, y2, col)
  x1, y1, x2, y2 = floor(x1 + 0.5), floor(y1 + 0.5), floor(x2 + 0.5), floor(y2 + 0.5)
  drawLine(x1, y1, x2, y2, SOLID, col)
  if abs(x2 - x1) >= abs(y2 - y1) then
    drawLine(x1, y1 + 1, x2, y2 + 1, SOLID, col)
  else
    drawLine(x1 + 1, y1, x2 + 1, y2, SOLID, col)
  end
end

local function drawCorners(x0, y0, x1, y1, len, col)
  drawLine(x0, y0, x0 + len, y0, SOLID, col); drawLine(x0, y0, x0, y0 + len, SOLID, col)
  drawLine(x1 - len, y0, x1, y0, SOLID, col); drawLine(x1, y0, x1, y0 + len, SOLID, col)
  drawLine(x0, y1, x0 + len, y1, SOLID, col); drawLine(x0, y1 - len, x0, y1, SOLID, col)
  drawLine(x1 - len, y1, x1, y1, SOLID, col); drawLine(x1, y1 - len, x1, y1, SOLID, col)
end

local function drawHouse(cx, y, col)
  local x, yy = floor(cx), floor(y)
  drawTri(x, yy, x - 5, yy + 5, x + 5, yy + 5, col)
  drawFill(x - 3, yy + 5, 7, 5, col)
end

-- Zero-allocation Sutherland-Hodgman ground clip
local function clipGround(vx0, vy0, vx1, vy1, cx, cy, sa, ca, v0)
  rxBuf[1], ryBuf[1] = vx0, vy0
  rxBuf[2], ryBuf[2] = vx1, vy0
  rxBuf[3], ryBuf[3] = vx1, vy1
  rxBuf[4], ryBuf[4] = vx0, vy1
  local n, ix1, iy1, ix2, iy2 = 0, nil, nil, nil, nil
  local ax, ay = vx0, vy1
  local fa = (ax - cx) * sa + (ay - cy) * ca - v0
  for i = 1, 4 do
    local bx, by = rxBuf[i], ryBuf[i]
    local fb = (bx - cx) * sa + (by - cy) * ca - v0
    if fa >= 0 then
      n = n + 1; pxBuf[n], pyBuf[n] = ax, ay
    end
    if (fa >= 0 and fb < 0) or (fa < 0 and fb >= 0) then
      local den = fa - fb
      if den ~= 0 then
        local u = fa / den
        local ix, iy = ax + u * (bx - ax), ay + u * (by - ay)
        n = n + 1; pxBuf[n], pyBuf[n] = ix, iy
        if not ix1 then ix1, iy1 = ix, iy else ix2, iy2 = ix, iy end
      end
    end
    ax, ay, fa = bx, by, fb
  end
  return n, ix1, iy1, ix2, iy2
end

-- Fast themed bar (only 2 fills + 1 rect + 3 tick dividers instead of 20 rects!)
local function drawFastBar(x, y, w, h, pct)
  drawFill(x, y, w, h, K2)
  drawRect(x, y, w, h, KBDR)
  local fw = floor((w - 2) * pct + 0.5)
  if fw > 0 then drawFill(x + 1, y + 1, fw, h - 2, KA) end
  local q = floor(w * 0.25)
  drawLine(x + q, y + 1, x + q, y + h - 2, SOLID, K0)
  drawLine(x + q * 2, y + 1, x + q * 2, y + h - 2, SOLID, K0)
  drawLine(x + q * 3, y + 1, x + q * 3, y + h - 2, SOLID, K0)
end

-- ---------------------------------------------------------------------- State & 30s Ring Buffer
local function create(zone, opts)
  local initTheme = 1
  local tf = io.open(THEME_CFG, "r")
  if tf then
    local ts = io.read(tf, 8)
    io.close(tf)
    local ti = tonumber(ts)
    if ti and ti >= 1 and ti <= #AG02_THEMES then initTheme = floor(ti) end
  end
  applyTheme(initTheme)

  local ring = {}
  for i = 1, RING_SEC do
    ring[i] = { lat = 0, lon = 0, alt = 0, spd = 0, sats = 0, lq = 0, vlt = 0, hms = "--:--:--" }
  end

  local S = {
    zone = zone,
    options = opts,
    W = LCD_W or 480,
    H = LCD_H or 320,
    page = 2,
    themeIdx = initTheme,
    themeShort = themeLabel(initTheme),
    themeBtn = "AG02: " .. themeLabel(initTheme),

    quadMode = (opts.QuadMode or 1) ~= 0,
    pitchDir = ((opts.PitchInv or 0) ~= 0) and -1 or 1,
    rollDir  = ((opts.RollInv or 0) ~= 0) and 1 or -1,

    ids = {},
    tRes = -1000, tSample = -1000, tLive = 0, tClk = -1000, sClk = "--:--",
    live = false, seen = false, saved = nil, armed = nil,

    -- Live telemetry
    LQ = nil, SATS = nil, RXBT = nil, AMP = nil, CAP = nil,
    TPWR = nil, VTXP = nil, vtxPresetIdx = 0, R1 = nil, R2 = nil, SNR = nil, FM = nil, sFM = "--",
    PITCH = nil, ROLL = nil, SPD = nil, SPD3D = nil, VSPD = nil,
    prevAlt = nil, prevAltT = nil, spd3dPrimary = false,
    DALT = nil, rawGAlt = nil, LA = nil, LO = nil,
    HLA = nil, HLO = nil, HA = nil, COSH = nil, CLA = nil, CLO = nil,
    distHome = nil, homeBrg = "",
    txVolt = 0, bMin = nil, bMax = nil, bWarn = nil,

    -- Cached formatted strings (zero per-frame string.format garbage!)
    str = {
      lq = L.noData, tpwr = "--", txLbl = "TX --", vtx = "--",
      r1 = "--", r2 = "--", snr = "SNR --",
      vlt = "--", amp = "-- A", cap = "-- mAh", txv = "0.0 V",
      sats = "--", lat = "--", lon = "--",
      pitch = "P --", roll = "R --",
      spd = "--", spd3d = "--", alt = "--", altU = "m", vspd = "--",
      dist = "-- m", ring = "30s:0", ringP = L.ringP0,
    },
    prev = {},

    -- 30-Second Rolling GPS Ring
    ring = ring, rHead = 0, rCount = 0, selOff = 0,
    tRing = -1000, tSave = -100000, dirtyRing = false,
    qrCache = nil, qrManual = false, savePath = DIR_FILE, useFall = false,

    -- RTH Pop-Up
    rthActive = false, rthPopUntil = 0,

    -- Reusable touch areas
    areas = {}, nAreas = 0,
    swiped = false, tapped = false, dragX0 = nil, dragY0 = nil,

    -- Cached Page 3 (QR/30s) formatted strings (zero per-frame recompute!)
    p3Key = nil, p3Lat = "--", p3Lon = "--", p3Dist = "--", p3Alt = "--", p3Gps = "--", p3Lnk = "--",
    p3Ix = 0, p3Iw = 1,
  }

  -- Pre-allocated static callbacks (ZERO per-frame closure allocations!)
  S.cbPage = {
    function() S.page = 1; S.qrManual = false end,
    function() S.page = 2; S.qrManual = false end,
    function() S.page = 3 end,
  }
  S.cbQuad    = function() S.quadMode = not S.quadMode end
  S.cbSwapSpd = function() S.spd3dPrimary = not S.spd3dPrimary end
  S.cbSetHome = function()
    if S.LA and S.LO then S.setHome(S.LA, S.LO, S.rawGAlt or 0); S.save30s() end
  end
  S.cbPrev5   = function() S.selOff = S.selOff + 5; if S.selOff >= S.rCount then S.selOff = S.rCount - 1 end end
  S.cbPrev1   = function() if S.selOff < S.rCount - 1 then S.selOff = S.selOff + 1 end end
  S.cbNext1   = function() if S.selOff > 0 then S.selOff = S.selOff - 1 end end
  S.cbLast    = function() S.selOff = 0; S.qrManual = false end
  S.cbGenQr   = function() S.qrManual = true end
  S.setTheme = function(idx)
    idx = ((floor(idx) - 1) % #AG02_THEMES) + 1
    S.themeIdx = idx
    S.themeShort = themeLabel(idx)
    S.themeBtn = "AG02: " .. S.themeShort
    applyTheme(idx)
    local f = io.open(THEME_CFG, "w")
    if f then io.write(f, tostring(idx)); io.close(f) end
  end
  S.cbTheme   = function() S.setTheme(S.themeIdx + 1) end
  S.cbRthPop  = function() S.rthPopUntil = getTime() + RTH_POP_T end
  S.cbRthOk   = function() S.rthPopUntil = 0 end
  S.cbScrub   = function(tx)
    local rel = (tx - S.p3Ix) / S.p3Iw
    if rel < 0 then rel = 0 elseif rel > 1 then rel = 1 end
    local off = (RING_SEC - 1) - floor(rel * RING_SEC)
    if off < 0 then off = 0 elseif off >= S.rCount then off = S.rCount - 1 end
    S.selOff = off
  end

  local function addArea(x, y, w, h, cb)
    local n = S.nAreas + 1
    S.nAreas = n
    local a = S.areas[n]
    if a then
      a.x1, a.y1, a.x2, a.y2, a.cb = floor(x), floor(y), floor(x + w), floor(y + h), cb
    else
      S.areas[n] = { x1 = floor(x), y1 = floor(y), x2 = floor(x + w), y2 = floor(y + h), cb = cb }
    end
  end
  S.addArea = addArea

  local function addBtn(x, y, w, h, label, inverted, enabled, cb)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local bg  = inverted and KA or (enabled and K2 or K0)
    local bdr = enabled and KA or K3
    local fg  = inverted and K0 or (enabled and KW or K4)
    drawFill(x, y, w, h, bg)
    drawRect(x, y, w, h, bdr)
    tCenter(x + floor(w * 0.5), y + floor((h - 13) * 0.5), label, SMLSIZE, fg)
    if enabled and cb then addArea(x, y, w, h, cb) end
  end
  S.addBtn = addBtn

  local function refreshVtxStr()
    if S.VTXP and S.VTXP > 0 then
      local v = floor(S.VTXP + 0.5)
      if v >= 1000 then
        local w = floor(v / 100 + 0.5)
        S.str.vtx = (w % 10 == 0) and fmt("%dW", floor(w / 10)) or fmt("%d.%dW", floor(w / 10), w % 10)
      else
        S.str.vtx = fmt("%dmW", v)
      end
    else
      S.str.vtx = VTX_PRESETS[(S.vtxPresetIdx % #VTX_PRESETS) + 1]
    end
  end
  S.cycleVtxPreset = function()
    if not (S.VTXP and S.VTXP > 0) then
      S.vtxPresetIdx = (S.vtxPresetIdx + 1) % #VTX_PRESETS
      refreshVtxStr()
    end
  end

  local g = getGeneralSettings and getGeneralSettings()
  if type(g) == "table" and type(g.battMin) == "number" and type(g.battMax) == "number"
     and g.battMax > g.battMin then
    S.bMin, S.bMax = g.battMin, g.battMax
    S.bWarn = type(g.battWarn) == "number" and g.battWarn or nil
  end

  function S.setHome(la, lo, gAlt)
    S.HLA, S.HLO, S.COSH = la, lo, cos(la * DEG2RAD)
    if gAlt ~= nil then S.HA = gAlt end
  end

  function S.getRingSlot(off)
    if S.rCount == 0 then return nil end
    if off < 0 then off = 0 elseif off >= S.rCount then off = S.rCount - 1 end
    return S.ring[((S.rHead - 1 - off) % RING_SEC) + 1]
  end

  local saveBuf = {}
  function S.save30s()
    if S.rCount == 0 then return end
    local f
    if not S.useFall then
      f = io.open(DIR_FILE, "w")
      if f then S.savePath = DIR_FILE else S.useFall = true end
    end
    if not f then
      f = io.open(FALL_FILE, "w")
      if not f then return end
      S.savePath = FALL_FILE
    end
    local d = getDateTime()
    local hm = fmt("%02d:%02d", floor(d.hour or 0), floor(d.min or 0))
    saveBuf[1] = fmt("#HOME,%s,%s,%d,%s\n",
      S.HLA and fcoord(S.HLA) or "0", S.HLO and fcoord(S.HLO) or "0",
      floor((S.HA or 0) + 0.5), hm)
    saveBuf[2] = "sec_ago,time,lat,lon,alt_m,spd_kmh,sats,lq,rxbt\n"
    local n = 2
    for off = 0, S.rCount - 1 do
      local p = S.getRingSlot(off)
      n = n + 1
      saveBuf[n] = fmt("-%ds,%s,%s,%s,%d,%d,%d,%d,%.1f\n",
        off, p.hms, fcoord(p.lat), fcoord(p.lon),
        floor(p.alt + 0.5), floor(p.spd + 0.5),
        floor(p.sats + 0.5), floor(p.lq + 0.5), p.vlt)
    end
    io.write(f, table.concat(saveBuf, "", 1, n))
    io.close(f)
    S.tSave = getTime()
    S.dirtyRing = false
  end

  local function load30s()
    local f = io.open(DIR_FILE, "r")
    if not f then f = io.open(FALL_FILE, "r") end
    if not f then return end
    local chunks = {}
    while true do
      local s = io.read(f, 512)
      if not s or #s == 0 then break end
      chunks[#chunks + 1] = s
    end
    io.close(f)
    local raw = table.concat(chunks)
    if #raw == 0 then return end

    local tmp = {}
    for line in string.gmatch(raw, "[^\r\n]+") do
      if sub(line, 1, 5) == "#HOME" then
        local hla, hlo, ha, hm = match(line, "^#HOME,([^,]+),([^,]+),([^,]+),([^,]+)")
        hla, hlo, ha = tonumber(hla), tonumber(hlo), tonumber(ha)
        if hla and hlo and (hla ~= 0 or hlo ~= 0) and abs(hla) <= 90 and abs(hlo) <= 180 then
          S.setHome(hla, hlo, ha)
        end
        if hm and match(hm, "^%d%d:%d%d$") then S.saved = hm end
      elseif sub(line, 1, 1) == "-" and #tmp < RING_SEC then
        local hms, la, lo, al, sp, sa, lq, vl =
          match(line, "^%-%d+s,([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+)")
        la, lo = tonumber(la), tonumber(lo)
        if la and lo and (la ~= 0 or lo ~= 0) and abs(la) <= 90 and abs(lo) <= 180 then
          tmp[#tmp + 1] = {
            lat = la, lon = lo, alt = tonumber(al) or 0, spd = tonumber(sp) or 0,
            sats = tonumber(sa) or 0, lq = tonumber(lq) or 0, vlt = tonumber(vl) or 0,
            hms = hms or "--:--:--"
          }
        end
      end
    end
    for i = #tmp, 1, -1 do
      S.rHead = (S.rHead % RING_SEC) + 1
      local dst, src = S.ring[S.rHead], tmp[i]
      dst.lat, dst.lon, dst.alt, dst.spd = src.lat, src.lon, src.alt, src.spd
      dst.sats, dst.lq, dst.vlt, dst.hms = src.sats, src.lq, src.vlt, src.hms
      if S.rCount < RING_SEC then S.rCount = S.rCount + 1 end
    end
    if S.rCount > 0 then
      local last = S.getRingSlot(0)
      S.LA, S.LO, S.DALT = last.lat, last.lon, last.alt
      S.str.lat, S.str.lon = fcoord(last.lat), fcoord(last.lon)
      S.str.ring  = fmt("30s:%d", S.rCount)
      S.str.ringP = fmt(L.ringP, S.rCount, RING_SEC)
      if not S.saved then S.saved = "--:--" end
    end
  end
  load30s()

  local function isRthMode(fm)
    if type(fm) == "string" then
      local u = upper(fm)
      if find(u, "RTH", 1, true) or find(u, "RESC", 1, true) or find(u, "HOME", 1, true) then
        return true
      end
    end
    if RTH_SWITCH and S.ids.RTH then
      local sw = getValue(S.ids.RTH)
      if type(sw) == "number" and sw > 500 then return true end
    end
    return false
  end

  local function sample(t, full)
    local ids, st, pv = S.ids, S.str, S.prev
    if not (ids.Q and ids.S and ids.G and ids.B and ids.P and ids.R and ids.V
        and ids.A and ids.E and ids.Z and ids.F and ids.C and ids.M
        and ids.TP and ids.VX and ids.R1 and ids.R2 and ids.SN and ids.TX)
        and (t - S.tRes > 250) then
      S.tRes = t
      ids.Q = ids.Q or fid("RQly"); ids.S = ids.S or fid("Sats"); ids.G = ids.G or fid("GPS")
      ids.B = ids.B or fid("RxBt"); ids.C = ids.C or fid("Curr"); ids.M = ids.M or fid("Capa")
      ids.TP = ids.TP or fid("TPWR"); ids.VX = ids.VX or fid("VtxP") or fid("VTXP") or fid("VTX") or fid("Vtx")
      ids.R1 = ids.R1 or fid("1RSS"); ids.R2 = ids.R2 or fid("2RSS"); ids.SN = ids.SN or fid("RSNR")
      ids.F = ids.F or fid("FM"); ids.P = ids.P or fid("Ptch"); ids.R = ids.R or fid("Roll")
      ids.V = ids.V or fid("GSpd"); ids.A = ids.A or fid("Alt"); ids.E = ids.E or fid("GAlt")
      ids.Z = ids.Z or fid("VSpd"); ids.TX = ids.TX or fid("tx-voltage") or "tx-voltage"
      if RTH_SWITCH then ids.RTH = ids.RTH or fid(RTH_SWITCH) or RTH_SWITCH end
    end

    -- Refresh clock at most once every 5s (zero per-frame getDateTime() table allocations!)
    if full and (t - S.tClk >= 500) then
      S.tClk = t
      local d = getDateTime()
      S.sClk = fmt("%02d:%02d", floor(d.hour or 0), floor(d.min or 0))
    end

    if full then
      local tv = getValue(ids.TX or "tx-voltage")
      if type(tv) == "number" then
        S.txVolt = tv
        local t10 = floor(tv * 10 + 0.5)
        if t10 ~= pv.txv then pv.txv = t10; st.txv = fmt("%.1f V", t10 * 0.1) end
      end
    end

    local q = ids.Q and getValue(ids.Q) or 0
    if type(q) ~= "number" or q <= 0 then
      if S.live then
        S.live = false
        S.save30s()
      end
      return
    end

    if not S.live then
      S.live, S.seen = true, true
      if S.saved or S.armed == false then
        S.HLA, S.HLO, S.HA, S.COSH, S.CLA, S.CLO, S.saved = nil, nil, nil, nil, nil, nil, nil
      end
    end

    S.tLive = t
    local qi = floor(q + 0.5)
    S.LQ = qi
    if qi ~= pv.lq then pv.lq = qi; st.lq = fmt("LQ %d%%", qi) end

    local fm = ids.F and getValue(ids.F) or nil
    if fm ~= S.FM then
      S.FM = fm
      S.sFM = (type(fm) == "string" and fm ~= "") and (#fm > 10 and sub(fm, 1, 10) or fm) or "--"
    end
    local rthNow = isRthMode(fm)
    if rthNow and not S.rthActive then S.rthPopUntil = t + RTH_POP_T
    elseif not rthNow then S.rthPopUntil = 0 end
    S.rthActive = rthNow

    if ids.S then
      local v = getValue(ids.S)
      if type(v) == "number" then
        local si = floor(v + 0.5)
        S.SATS = si
        if si ~= pv.sats then pv.sats = si; st.sats = fmt("%d", si) end
      end
    end
    if ids.E then local v = getValue(ids.E); if type(v) == "number" then S.rawGAlt = v end end
    if ids.B then
      local v = getValue(ids.B)
      if type(v) == "number" then
        S.RXBT = v
        local v10 = floor(v * 10 + 0.5)
        if v10 ~= pv.vlt then pv.vlt = v10; st.vlt = fmt("%.1fV", v10 * 0.1) end
      end
    end
    if ids.V then
      local v = getValue(ids.V)
      if type(v) == "number" then
        S.SPD = v
        local vi = floor(v + 0.5)
        if vi ~= pv.spd then pv.spd = vi; st.spd = fmt("%d", vi) end
      end
    end

    local relAlt = ids.A and getValue(ids.A) or (S.rawGAlt and S.HA and (S.rawGAlt - S.HA))
    if type(relAlt) == "number" and abs(relAlt) <= 5000 then
      S.DALT = relAlt
      local ai = floor(relAlt + 0.5)
      if ai ~= pv.alt then pv.alt = ai; st.alt, st.altU = fkmSplit(ai) end
    end

    -- GPS + Home Lock + 1 Hz 30-Second Rolling Ring Buffer (requires >= 5 sats)
    local gp = ids.G and getValue(ids.G)
    if type(gp) == "table" then
      local la, lo = gp.lat, gp.lon
      if type(la) == "number" and type(lo) == "number"
         and (la ~= 0 or lo ~= 0) and abs(la) <= 90 and abs(lo) <= 180 then
        if la ~= S.LA or lo ~= S.LO then
          S.LA, S.LO = la, lo
          st.lat, st.lon = fcoord(la), fcoord(lo)
        end

        local sCount = S.SATS or 0
        if ids.F then
          local arm = S.armed
          if fm ~= "!FS!" then
            local c = type(fm) == "string" and byte(fm, -1)
            arm = (c and c ~= 42 and c ~= 33 and c ~= 63
                   and fm ~= "OK" and fm ~= "WAIT" and fm ~= "!ERR") or false
          end
          if arm and S.armed == false then
            local cla, clo = S.CLA or la, S.CLO or lo
            if not S.HLA or distMeters(S.HLA, S.HLO, cla, clo) < REHOME_M then
              S.setHome(cla, clo, S.rawGAlt or 0)
            elseif S.rawGAlt then
              S.HA = S.rawGAlt - (S.DALT or 0)
            end
          end
          if not arm and sCount >= HOME_SATS then S.CLA, S.CLO = la, lo end
          S.armed = arm
        elseif not S.HLA and sCount >= HOME_SATS then
          S.setHome(la, lo, S.rawGAlt or 0)
        end

        if sCount >= HOME_SATS and t - S.tRing >= 100 then
          S.tRing = t
          S.rHead = (S.rHead % RING_SEC) + 1
          local slot = S.ring[S.rHead]
          local dt = getDateTime()
          slot.lat, slot.lon = la, lo
          slot.alt, slot.spd = S.DALT or 0, S.SPD or 0
          slot.sats, slot.lq, slot.vlt = sCount, qi, S.RXBT or 0
          slot.hms = fmt("%02d:%02d:%02d", floor(dt.hour or 0), floor(dt.min or 0), floor(dt.sec or 0))
          if S.rCount < RING_SEC then
            S.rCount = S.rCount + 1
            st.ring  = fmt("30s:%d", S.rCount)
            st.ringP = fmt(L.ringP, S.rCount, RING_SEC)
          end
          if S.selOff > 0 and S.selOff < S.rCount - 1 then S.selOff = S.selOff + 1 end
          S.dirtyRing = true
        end
      end
    end

    if not full then return end

    -- Visible-only sensors (cached string formatting!)
    if ids.C then
      local v = getValue(ids.C)
      if type(v) == "number" then
        S.AMP = v
        local a10 = floor(v * 10 + 0.5)
        if a10 ~= pv.amp then pv.amp = a10; st.amp = fmt("%.1f A", a10 * 0.1) end
      end
    end
    if ids.M then
      local v = getValue(ids.M)
      if type(v) == "number" then
        S.CAP = v
        local ci = floor(v + 0.5)
        if ci ~= pv.cap then pv.cap = ci; st.cap = fmt("%d mAh", ci) end
      end
    end
    if ids.TP then
      local v = getValue(ids.TP)
      if type(v) == "number" then
        local ti = floor(v + 0.5)
        S.TPWR = ti
        if ti ~= pv.tpwr then
          pv.tpwr = ti
          st.tpwr  = fmt("%d", ti)
          st.txLbl = fmt("TX %dmW", ti)
        end
      end
    end
    if ids.VX then
      local v = getValue(ids.VX)
      if type(v) == "number" and v > 0 then
        local vi = floor(v + 0.5)
        if vi ~= S.VTXP then S.VTXP = vi; refreshVtxStr() end
      end
    end

    -- Page 1 only: RF antennas & SNR
    if S.page == 1 then
      if ids.R1 then
        local r = getValue(ids.R1)
        S.R1 = (type(r) == "number" and r ~= 0) and floor(r + 0.5) or nil
        if S.R1 ~= pv.r1 then pv.r1 = S.R1; st.r1 = S.R1 and fmt("%d dBm", S.R1) or "--" end
      end
      if ids.R2 then
        local r = getValue(ids.R2)
        S.R2 = (type(r) == "number" and r ~= 0) and floor(r + 0.5) or nil
        if S.R2 ~= pv.r2 then pv.r2 = S.R2; st.r2 = S.R2 and fmt("%d dBm", S.R2) or "--" end
      end
      if ids.SN then
        local v = getValue(ids.SN)
        if type(v) == "number" then
          local si = floor(v + 0.5)
          S.SNR = si
          if si ~= pv.snr then pv.snr = si; st.snr = fmt("SNR %+d", si) end
        end
      end
    end

    -- Page 2 only: Attitude, VSpd, 3D Speed, Home Distance
    if S.page == 2 or S.rthActive then
      if ids.Z then
        local vz = getValue(ids.Z)
        if type(vz) == "number" then S.VSPD = vz end
      elseif S.DALT then
        if S.prevAlt and S.prevAltT and (t - S.prevAltT) >= 40 then
          local rawVz = (S.DALT - S.prevAlt) / ((t - S.prevAltT) / 100)
          S.VSPD = S.VSPD and (S.VSPD * 0.6 + rawVz * 0.4) or rawVz
          S.prevAlt, S.prevAltT = S.DALT, t
        elseif not S.prevAlt then S.prevAlt, S.prevAltT = S.DALT, t end
      end
      if S.VSPD then
        local vz10 = floor(S.VSPD * 10 + 0.5)
        if vz10 ~= pv.vspd then pv.vspd = vz10; st.vspd = fmt("%+.1f", vz10 * 0.1) end
      end
      if S.SPD then
        local vzK = (S.VSPD or 0) * 3.6
        S.SPD3D = sqrt(S.SPD * S.SPD + vzK * vzK)
      elseif S.VSPD then
        S.SPD3D = abs(S.VSPD * 3.6)
      end
      if S.SPD3D then
        local s3i = floor(S.SPD3D + 0.5)
        if s3i ~= pv.s3 then pv.s3 = s3i; st.spd3d = fmt("%d", s3i) end
      end

      if ids.P and ids.R then
        local p, r = getValue(ids.P), getValue(ids.R)
        if type(p) == "number" then
          S.PITCH = p * -57.29578 * S.pitchDir
          local pi = floor(S.PITCH + 0.5)
          if pi ~= pv.pi then pv.pi = pi; st.pitch = fmt("P %+d", pi) end
        end
        if type(r) == "number" then
          S.ROLL = r * 57.29578 * S.rollDir
          local ri = floor(S.ROLL + 0.5)
          if ri ~= pv.ri then pv.ri = ri; st.roll = fmt("R %+d", ri) end
        end
      end

      if S.LA and S.HLA then
        local d, dx, dy = distMeters(S.LA, S.LO, S.HLA, S.HLO)
        S.distHome = d
        local di = floor(d + 0.5)
        if di ~= pv.dist then
          pv.dist = di
          if d >= 10 then
            local ax, ay = abs(dx), abs(dy)
            local ns = (-dy) >= 0 and "N" or "S"
            local ew = (-dx) >= 0 and "E" or L.west
            S.homeBrg = ax < 0.4142 * ay and ns or (ay < 0.4142 * ax and ew or ns .. ew)
            st.dist = fdist(d) .. " " .. S.homeBrg
          else
            S.homeBrg = ""
            st.dist = fdist(d)
          end
        end
      end
    end
  end
  S.sample = sample

  return S
end

-- ---------------------------------------------------------------------- PAGE 1: PREFLT
local function drawPreflt(S, topY, bottomY)
  local W, st = S.W, S.str
  local pad = 8
  local colW = floor((W - pad * 2) / 3)
  local x1, x2, x3 = pad, pad + colW, pad + colW * 2
  local hdrY = topY + 6
  local btnH = 28
  local btnY = bottomY - btnH - 5
  local bodyBot = btnY - 8

  drawLine(x2 - 3, hdrY, x2 - 3, bodyBot, SOLID, KBDR)
  drawLine(x3 - 3, hdrY, x3 - 3, bodyBot, SOLID, KBDR)

  -- Column 1: LINK RF (TX mW, ANT1/ANT2, VTX PWR, LQ/SNR)
  local c1x = x1 + floor((colW - 6) * 0.5)
  drawFill(x1, hdrY, colW - 8, 20, KA)
  tCenter(c1x, hdrY + 3, L.rfHdr, SMLSIZE, K0)

  tCenter(c1x, hdrY + 26, st.tpwr, DBLSIZE, KW)
  tCenter(c1x, hdrY + 65, "mW TX", SMLSIZE, KA2)

  local yA1 = hdrY + 84
  tLeft(x1 + 2, yA1, "ANT 1", SMLSIZE, K5)
  tRight(x1 + colW - 10, yA1, st.r1, SMLSIZE, KW)
  local p1 = S.R1 and ((S.R1 + 110) / 80) or 0
  if p1 < 0 then p1 = 0 elseif p1 > 1 then p1 = 1 end
  drawFastBar(x1 + 2, yA1 + 15, colW - 12, 9, p1)

  local yA2 = yA1 + 31
  tLeft(x1 + 2, yA2, "ANT 2", SMLSIZE, K5)
  tRight(x1 + colW - 10, yA2, st.r2, SMLSIZE, KW)
  local p2 = S.R2 and ((S.R2 + 110) / 80) or 0
  if p2 < 0 then p2 = 0 elseif p2 > 1 then p2 = 1 end
  drawFastBar(x1 + 2, yA2 + 15, colW - 12, 9, p2)

  local yVtx = yA2 + 29
  tLeft(x1 + 2, yVtx, L.vtxPwr, SMLSIZE, K5)
  tRight(x1 + colW - 10, yVtx, st.vtx, SMLSIZE, KA)
  S.addArea(x1, yVtx - 2, colW - 8, 18, S.cycleVtxPreset)

  local yF = bodyBot - 16
  drawLine(x1, yF - 5, x1 + colW - 8, yF - 5, DOTTED, KBDR)
  tLeft(x1 + 2, yF, S.live and st.lq or "LQ --", SMLSIZE, KA)
  tRight(x1 + colW - 10, yF, st.snr, SMLSIZE, K5)

  -- Column 2: POWER (Pack V, Amps, mAh consumed, TX15 Bat)
  local c2x = x2 + 2 + floor((colW - 6) * 0.5)
  drawFill(x2 + 2, hdrY, colW - 8, 20, KA)
  tCenter(c2x, hdrY + 3, L.pwrHdr, SMLSIZE, K0)

  tCenter(c2x, hdrY + 26, st.vlt, DBLSIZE, KW)
  tCenter(c2x, hdrY + 65, L.dronePack, SMLSIZE, KA2)

  tLeft(x2 + 4, hdrY + 86, st.amp, SMLSIZE, KW)
  tRight(x2 + colW - 8, hdrY + 86, st.cap, SMLSIZE, KA)

  local yTx = hdrY + 114
  drawLine(x2 + 2, yTx - 8, x2 + colW - 6, yTx - 8, DOTTED, KBDR)
  tLeft(x2 + 4, yTx, L.txBat, SMLSIZE, K5)
  tRight(x2 + colW - 8, yTx - 2, st.txv, BOLD, KW)

  local bx, by, bw, bh = x2 + 4, yTx + 24, colW - 12, 11
  local txPct = (S.bMin and S.bMax and S.bMax > S.bMin) and ((S.txVolt - S.bMin) / (S.bMax - S.bMin)) or 0
  if txPct < 0 then txPct = 0 elseif txPct > 1 then txPct = 1 end
  drawFastBar(bx, by, bw, bh, txPct)
  if S.bWarn and S.bMin and S.bMax and S.bWarn > S.bMin and S.bWarn < S.bMax then
    local wx = bx + floor(bw * (S.bWarn - S.bMin) / (S.bMax - S.bMin) + 0.5)
    drawLine(wx, by - 3, wx, by + bh + 2, SOLID, KW)
  end

  drawLine(x2 + 2, yF - 5, x2 + colW - 6, yF - 5, DOTTED, KBDR)
  tCenter(c2x, yF, S.quadMode and L.profQuad or L.profWing, SMLSIZE, K5)

  -- Column 3: GPS & 30s RING
  local c3x = x3 + 2 + floor((colW - 6) * 0.5)
  drawFill(x3 + 2, hdrY, colW - 6, 20, KA)
  tCenter(c3x, hdrY + 3, L.gpsHdr, SMLSIZE, K0)

  tCenter(c3x, hdrY + 26, st.sats, DBLSIZE, KW)
  tCenter(c3x, hdrY + 65, L.satsLbl, SMLSIZE, KA2)

  tLeft(x3 + 4, hdrY + 86, "LAT", SMLSIZE, K5)
  tRight(x3 + colW - 6, hdrY + 86, st.lat, SMLSIZE, KW)
  tLeft(x3 + 4, hdrY + 106, "LON", SMLSIZE, K5)
  tRight(x3 + colW - 6, hdrY + 106, st.lon, SMLSIZE, KW)

  local yHm = hdrY + 130
  if S.HLA then
    drawFill(x3 + 4, yHm, colW - 10, 20, KA)
    tCenter(c3x, yHm + 3, L.homeOk, SMLSIZE, K0)
  else
    drawRect(x3 + 4, yHm, colW - 10, 20, KBDR)
    tCenter(c3x, yHm + 3, L.homeWait, SMLSIZE, K5)
  end

  drawLine(x3 + 2, yF - 5, x3 + colW - 4, yF - 5, DOTTED, KBDR)
  tCenter(c3x, yF, st.ringP, SMLSIZE, KA)

  -- Bottom 3 tactile switches: PROFIL | AG02 COLOR | SET HOME
  local bGap = 6
  local sw = floor((W - pad * 2 - bGap * 2) / 3)
  S.addBtn(pad, btnY, sw, btnH,
    S.quadMode and L.btnQuad or L.btnWing, false, true, S.cbQuad)
  S.addBtn(pad + sw + bGap, btnY, sw, btnH,
    S.themeBtn, true, true, S.cbTheme)
  S.addBtn(pad + (sw + bGap) * 2, btnY, W - pad - (pad + (sw + bGap) * 2), btnH,
    L.btnHome, false, (S.LA ~= nil and S.LO ~= nil), S.cbSetHome)
end

-- ---------------------------------------------------------------------- PAGE 2: HORIZON (Full-Height Monochrome PFD)
local function drawHorizon(S, topY, bottomY)
  local W, st = S.W, S.str
  local sideW = 88
  local vx0, vy0 = sideW, topY + 3
  local vw, vh = W - sideW * 2, (bottomY - 3) - vy0
  local vx1, vy1 = vx0 + vw - 1, vy0 + vh - 1
  local cx, cy = vx0 + floor(vw * 0.5), vy0 + floor(vh * 0.5)
  local PX_DEG = 2.8

  -- 1. CENTRAL HORIZON (3-triangle Sutherland-Hodgman fill)
  drawFill(vx0, vy0, vw, vh, K1)
  local pitch, roll = S.PITCH, S.ROLL

  if pitch ~= nil and roll ~= nil then
    local a = roll * DEG2RAD
    local ca, sa = cos(a), sin(a)
    local v0 = pitch * PX_DEG

    local n, ix1, iy1, ix2, iy2 = clipGround(vx0, vy0, vx1, vy1, cx, cy, sa, ca, v0)
    if n >= 3 then
      local gx0, gy0 = floor(pxBuf[1] + 0.5), floor(pyBuf[1] + 0.5)
      for i = 2, n - 1 do
        drawTri(gx0, gy0,
          floor(pxBuf[i] + 0.5), floor(pyBuf[i] + 0.5),
          floor(pxBuf[i + 1] + 0.5), floor(pyBuf[i + 1] + 0.5), KGND)
      end
    end

    if ix1 and ix2 then drawThickLine(ix1, iy1, ix2, iy2, KW) end

    -- Pitch Ladder (every 15 deg + Quad -30 cruise line — half the calls, cleaner look!)
    local sx0, sx1, sy0, sy1 = vx0 + 18, vx1 - 18, vy0 + 28, vy1 - 26
    for th = -75, 75, 15 do
      if th ~= 0 then
        local v = (pitch - th) * PX_DEG
        if abs(v) <= vh * 0.50 then
          local px, py = cx + v * sa, cy + v * ca
          local isCruise = (S.quadMode and th == -30)
          local isMaj = (th % 30 == 0)
          local hw = isCruise and 58 or (isMaj and 38 or 18)
          local x1, y1 = px - hw * ca, py + hw * sa
          local x2, y2 = px + hw * ca, py - hw * sa
          if x1 >= sx0 and x1 <= sx1 and x2 >= sx0 and x2 <= sx1
             and y1 >= sy0 and y1 <= sy1 and y2 >= sy0 and y2 <= sy1 then
            local ix1, iy1, ix2, iy2 = floor(x1 + 0.5), floor(y1 + 0.5), floor(x2 + 0.5), floor(y2 + 0.5)
            if isCruise then
              drawLine(ix1, iy1, ix2, iy2, DOTTED, KA)
              drawLine(ix1, iy1 + 1, ix2, iy2 + 1, DOTTED, KA)
            elseif th > 0 then
              drawLine(ix1, iy1, ix2, iy2, SOLID, KW)
              local hx, hy = floor(5 * sa + 0.5), floor(5 * ca + 0.5)
              drawLine(ix1, iy1, ix1 + hx, iy1 + hy, SOLID, KW)
              drawLine(ix2, iy2, ix2 + hx, iy2 + hy, SOLID, KW)
            else
              local gx, gy = 10 * ca, 10 * sa
              drawLine(ix1, iy1, floor(px - gx + 0.5), floor(py + gy + 0.5), SOLID, K5)
              drawLine(floor(px + gx + 0.5), floor(py - gy + 0.5), ix2, iy2, SOLID, K5)
            end
            if isMaj then
              local lbl = th == -60 and "-60" or (th == -30 and "-30" or (th == 30 and "30" or "60"))
              local lc = isCruise and KA or KW
              local ox = hw + 14
              local rx, ry = floor(px + ox * ca - 8), floor(py - ox * sa - 7)
              if rx >= vx0 + 4 and rx <= vx1 - 24 and ry >= sy0 - 4 and ry <= sy1 - 6 then tLeft(rx, ry, lbl, SMLSIZE, lc) end
              local lx, ly = floor(px - ox * ca - 8), floor(py + ox * sa - 7)
              if lx >= vx0 + 4 and lx <= vx1 - 24 and ly >= sy0 - 4 and ly <= sy1 - 6 then tLeft(lx, ly, lbl, SMLSIZE, lc) end
            end
          end
        end
      end
    end

    -- Precomputed Curved Roll Arc (ZERO sin/cos calls inside loop!)
    local arcR = floor(vh * 0.43)
    if arcR > 100 then arcR = 100 end
    local pax = floor(cx + arcR * ARC_SIN[1] + 0.5)
    local pay = floor(cy - arcR * ARC_COS[1] + 0.5)
    for i = 2, 13 do
      local ax = floor(cx + arcR * ARC_SIN[i] + 0.5)
      local ay = floor(cy - arcR * ARC_COS[i] + 0.5)
      if ay >= vy0 + 2 and pay >= vy0 + 2 then drawLine(pax, pay, ax, ay, SOLID, KBDR) end
      pax, pay = ax, ay
    end
    for i = 1, 11 do
      local r2 = arcR + TICK_LEN[i]
      local ty2 = floor(cy - r2 * TICK_COS[i] + 0.5)
      if ty2 >= vy0 + 2 then
        drawLine(floor(cx + arcR * TICK_SIN[i] + 0.5), floor(cy - arcR * TICK_COS[i] + 0.5),
          floor(cx + r2 * TICK_SIN[i] + 0.5), ty2, SOLID, i == 6 and KA or KW)
      end
    end
    local topY0 = cy - arcR - 2
    if topY0 >= vy0 + 6 then drawTri(cx, topY0, cx - 5, topY0 - 6, cx + 5, topY0 - 6, KW) end
    local clR = roll > 60 and 60 or (roll < -60 and -60 or roll)
    local rra = -clR * DEG2RAD
    drawTri(
      floor(cx + (arcR - 1) * sin(rra) + 0.5), floor(cy - (arcR - 1) * cos(rra) + 0.5),
      floor(cx + (arcR - 11) * sin(rra - 0.08) + 0.5), floor(cy - (arcR - 11) * cos(rra - 0.08) + 0.5),
      floor(cx + (arcR - 11) * sin(rra + 0.08) + 0.5), floor(cy - (arcR - 11) * cos(rra + 0.08) + 0.5),
      KA)
  else
    drawFill(vx0, cy, vw, vy1 - cy + 1, KGND)
    drawThickLine(vx0, cy, vx1, cy, KW)
    tCenter(cx, cy - 32, L.noAtt, SMLSIZE, K5)
  end

  -- Fighter-HUD Aircraft Boresight (AG02 accent highlight!)
  drawFill(cx - 56, cy - 3, 40, 7, K0); drawFill(cx - 23, cy - 3, 7, 13, K0)
  drawFill(cx - 55, cy - 2, 38, 5, KA2); drawFill(cx - 22, cy + 2, 5, 7, KA2)
  drawFill(cx + 16, cy - 3, 40, 7, K0); drawFill(cx + 16, cy - 3, 7, 13, K0)
  drawFill(cx + 17, cy - 2, 38, 5, KA2); drawFill(cx + 17, cy + 2, 5, 7, KA2)
  drawFill(cx - 4, cy - 4, 9, 9, K0);   drawFill(cx - 2, cy - 2, 5, 5, KA)

  drawRect(vx0, vy0, vw, vh, KBDR)
  drawCorners(vx0, vy0, vx1, vy1, 14, KA)

  -- Inverted Axis Badges (PITCH & ROLL)
  drawFill(vx0 + 5, vy0 + 5, 74, 22, KA)
  tCenter(vx0 + 42, vy0 + 6, st.pitch, BOLD, K0)
  drawFill(vx1 - 79, vy0 + 5, 74, 22, KA)
  tCenter(vx1 - 42, vy0 + 6, st.roll, BOLD, K0)

  -- QUAD/WING Pill
  S.addBtn(vx1 - 58, vy1 - 24, 53, 20, S.quadMode and L.pillQuad or L.pillWing, false, true, S.cbQuad)

  -- Home Distance + Bearing Pill
  local hBoxW = 128
  local hBoxX, hBoxY = cx - floor(hBoxW * 0.5), vy1 - 26
  drawFill(hBoxX, hBoxY, hBoxW, 23, K0)
  drawRect(hBoxX, hBoxY, hBoxW, 23, S.HLA and KA or K4)
  tCenter(cx, hBoxY + 3, st.dist, BOLD, S.HLA and KW or K4)

  -- 2. LEFT PANEL: PACK, SCROLLING SPEED TAPE + GS/3D km/h, AMPS & mAh
  drawFill(0, vy0, vx0, vh, K0)
  local mainVal = S.spd3dPrimary and S.SPD3D or S.SPD
  local tapeSpd = mainVal or 0
  local baseTick = floor(tapeSpd / 10) * 10
  local spY, spH = cy - 48, 52
  local spTipY = spY + floor(spH * 0.5)
  for tv = baseTick - 40, baseTick + 40, 10 do
    if tv >= 0 then
      local ty = floor(spTipY - (tv - tapeSpd) * 2.0 + 0.5)
      if ty >= vy0 + 44 and ty <= vy1 - 46 then
        drawLine(sideW - 8, ty, sideW - 1, ty, SOLID, (tv % 20 == 0) and KA2 or K3)
      end
    end
  end

  drawFill(3, vy0 + 2, sideW - 7, 38, K1)
  drawLine(3, vy0 + 40, sideW - 5, vy0 + 40, SOLID, KBDR)
  tCenter(floor(sideW * 0.5), vy0 + 3, L.packLbl, SMLSIZE, K5)
  tCenter(floor(sideW * 0.5), vy0 + 18, st.vlt, BOLD, KW)

  -- Inverted Speed Chevron (tap to swap GS <-> 3D!)
  drawFill(2, spY, sideW - 12, spH, KA)
  drawTri(sideW - 10, spY + 12, sideW - 10, spY + spH - 12, sideW, spTipY, KA)
  tCenter(floor((sideW - 10) * 0.5) + 1, spY + 4, S.spd3dPrimary and st.spd3d or st.spd, MIDSIZE, K0)
  tCenter(floor((sideW - 10) * 0.5) + 1, spY + 34, S.spd3dPrimary and "3D km/h" or L.gsLbl, SMLSIZE, K0)

  local s3Y, s3H = spY + spH + 7, 42
  drawFill(3, s3Y, sideW - 13, s3H, K1)
  drawRect(3, s3Y, sideW - 13, s3H, KA)
  tCenter(floor((sideW - 10) * 0.5) + 1, s3Y + 3, S.spd3dPrimary and st.spd or st.spd3d, BOLD, KW)
  tCenter(floor((sideW - 10) * 0.5) + 1, s3Y + 23, S.spd3dPrimary and L.gsLbl or "3D km/h", SMLSIZE, KA2)
  S.addArea(2, spY, sideW - 4, spH + s3H + 7, S.cbSwapSpd)

  -- Current & Consumed mAh (bottom left)
  local bLY = vy1 - 40
  drawLine(3, bLY - 4, sideW - 5, bLY - 4, SOLID, KBDR)
  tCenter(floor(sideW * 0.5), bLY, st.amp, SMLSIZE, KW)
  tCenter(floor(sideW * 0.5), bLY + 18, st.cap, SMLSIZE, KA2)

  -- 3. RIGHT PANEL: SATS, SCROLLING ALT TAPE + ALT m, TX/VTX mW, VSPD CHEVRONS
  local rx0 = vx1 + 1
  local rPanelW = W - rx0 - 12
  local rCx = rx0 + floor(rPanelW * 0.5) + 2
  drawFill(rx0, vy0, W - rx0, vh, K0)

  local altY, altH = spY, spH
  local altTipY = altY + floor(altH * 0.5)
  local curAlt = S.DALT or 0
  local baseAlt = floor(curAlt / 20) * 20
  for av = baseAlt - 80, baseAlt + 80, 20 do
    local ay = floor(altTipY - (av - curAlt) * 1.2 + 0.5)
    if ay >= vy0 + 44 and ay <= vy1 - 46 then
      drawLine(rx0, ay, rx0 + 7, ay, SOLID, (av % 40 == 0) and KA2 or K3)
    end
  end

  drawFill(rx0 + 4, vy0 + 2, rPanelW - 5, 38, K1)
  drawLine(rx0 + 4, vy0 + 40, rx0 + rPanelW - 1, vy0 + 40, SOLID, KBDR)
  tCenter(rCx, vy0 + 3, "SATS", SMLSIZE, K5)
  tCenter(rCx, vy0 + 18, st.sats, BOLD, KW)

  -- Inverted Altitude Chevron ("ALT m" / "ALT km")
  drawFill(rx0 + 10, altY, rPanelW - 11, altH, KA)
  drawTri(rx0 + 10, altY + 12, rx0 + 10, altY + altH - 12, rx0, altTipY, KA)
  tCenter(rCx + 3, altY + 4, st.alt, MIDSIZE, K0)
  tCenter(rCx + 3, altY + 34, st.altU == "km" and "ALT km" or "ALT m", SMLSIZE, K0)

  -- Symmetrical TX / VTX Power Card right below ALT (tap to cycle VTX preset if no sensor)
  drawFill(rx0 + 4, s3Y, rPanelW - 5, s3H, K1)
  drawRect(rx0 + 4, s3Y, rPanelW - 5, s3H, KBDR)
  tCenter(rCx + 1, s3Y + 4, st.txLbl, SMLSIZE, KW)
  tCenter(rCx + 1, s3Y + 22, "VTX " .. st.vtx, SMLSIZE, KA2)
  S.addArea(rx0 + 4, s3Y, rPanelW - 5, s3H, S.cycleVtxPreset)

  local bRY = vy1 - 40
  drawLine(rx0 + 4, bRY - 4, rx0 + rPanelW - 1, bRY - 4, SOLID, KBDR)
  tCenter(rCx, bRY, L.vspdLbl, SMLSIZE, K5)
  tCenter(rCx, bRY + 16, st.vspd, BOLD, KW)

  -- VSpd Chevrons
  local vx, vMid = W - 6, cy
  drawLine(W - 11, vMid, W - 1, vMid, SOLID, KA)
  if S.VSPD and abs(S.VSPD) >= 0.2 then
    local mag = abs(S.VSPD)
    local len = floor((mag >= 10 and 1 or sqrt(mag / 10)) * floor(vh * 0.44) + 0.5)
    local sg = S.VSPD > 0 and -1 or 1
    local k = 8
    while k <= len do
      local y = vMid + sg * k
      if sg < 0 then
        drawTri(vx, y - 3, vx - 4, y + 2, vx + 4, y + 2, KA)
      else
        drawLine(vx - 4, y - 2, vx, y + 2, SOLID, KA2)
        drawLine(vx + 4, y - 2, vx, y + 2, SOLID, KA2)
      end
      k = k + 10
    end
  end
end

-- ---------------------------------------------------------------------- PAGE 3: QR / 30s
local function drawRecovr(S, topY, bottomY)
  local W = S.W
  local contentH = bottomY - topY
  local scale = contentH >= 242 and 7 or 6
  local quiet = contentH >= 242 and 11 or 8
  local qrTotal = 29 * scale + quiet * 2
  local qrX, qrY = W - qrTotal - 8, topY + 6
  local leftX, leftW = 8, qrX - 16

  if S.rCount > 0 then
    if S.selOff < 0 then S.selOff = 0 elseif S.selOff >= S.rCount then S.selOff = S.rCount - 1 end
  else S.selOff = 0 end
  local pt = S.getRingSlot(S.selOff)

  -- Recompute selected-point display strings ONLY when slot/fix changes (zero per-frame format!)
  -- ZERO QR CPU while flying LIVE on slot 0: auto-builds on link loss, history browse, or tap [GENERER QR]!
  local wantQr = pt ~= nil and (not S.live or S.selOff > 0 or S.qrManual)
  local qrBusy = false
  if pt then
    local sig = S.selOff .. ":" .. pt.hms .. ":" .. (S.HLA and 1 or 0)
    if S.p3Key ~= sig then
      S.p3Key = sig
      S.p3Lat = fcoord(pt.lat)
      S.p3Lon = fcoord(pt.lon)
      S.p3CoordKey = S.p3Lat .. "," .. S.p3Lon
      if S.HLA then
        local d, dx, dy = distMeters(S.HLA, S.HLO, pt.lat, pt.lon)
        local brg = ""
        if d >= 10 then
          local ax, ay = abs(dx), abs(dy)
          local ns = dy >= 0 and "N" or "S"
          local ew = dx >= 0 and "E" or L.west
          brg = " " .. (ax < 0.4142 * ay and ns or (ay < 0.4142 * ax and ew or ns .. ew))
        end
        S.p3Dist = fdist(d) .. brg
      else
        S.p3Dist = "--"
      end
      S.p3Alt = fmt("%+dm", floor(pt.alt + 0.5))
      S.p3Gps = fmt("%dsat %dkm/h", floor(pt.sats + 0.5), floor(pt.spd + 0.5))
      S.p3Lnk = fmt("LQ%d %.1fV", floor(pt.lq + 0.5), pt.vlt)
    end
    if wantQr then
      S.qrCache, qrBusy = qrLib.request(S.qrCache, S.p3CoordKey)
    end
  else
    S.p3Key = nil
  end

  if wantQr and S.qrCache then
    qrLib.draw(S.qrCache, qrX, qrY, scale, quiet, K0, KW)
    drawCorners(qrX - 3, qrY - 3, qrX + qrTotal + 2, qrY + qrTotal + 2, 12, KA)
    local capY = qrY + qrTotal + 5
    if capY + 13 <= bottomY then
      tCenter(qrX + floor(qrTotal * 0.5), capY,
        qrBusy and L.qrUpd or
        (S.selOff == 0 and (S.live and L.qrLive or L.qrLast)
          or fmt(L.qrAgo, S.selOff)), SMLSIZE, KA)
    end
  elseif pt and not wantQr then
    -- LIVE mode: save CPU! Quietly record 30s rolling GPS ring & offer on-demand QR button
    drawFill(qrX, qrY, qrTotal, qrTotal, K1)
    drawCorners(qrX, qrY, qrX + qrTotal - 1, qrY + qrTotal - 1, 14, KA)
    local qCx = qrX + floor(qrTotal * 0.5)
    drawFill(qrX + 12, qrY + 14, qrTotal - 24, 22, KA)
    tCenter(qCx, qrY + 18, L.ringAct, SMLSIZE, K0)
    tCenter(qCx, qrY + 54, fmt("%d / %ds", S.rCount, RING_SEC), DBLSIZE, KW)
    tCenter(qCx, qrY + 96, L.ramInfo, SMLSIZE, KA2)
    tCenter(qCx, qrY + 118, L.sdInfo, SMLSIZE, KW)
    tCenter(qCx, qrY + 136, L.lossInfo, SMLSIZE, K4)
    S.addBtn(qrX + 24, qrY + qrTotal - 48, qrTotal - 48, 32, L.btnGenQr, true, true, S.cbGenQr)
  else
    drawFill(qrX, qrY, qrTotal, qrTotal, K1)
    drawCorners(qrX, qrY, qrX + qrTotal - 1, qrY + qrTotal - 1, 14, KBDR)
    local qCx, qCy = qrX + floor(qrTotal * 0.5), qrY + floor(qrTotal * 0.5)
    if qrBusy then
      tCenter(qCx, qCy - 10, L.qrBuild, BOLD, KA)
    else
      tCenter(qCx, qCy - 18, L.noFix, BOLD, KA)
      tCenter(qCx, qCy + 10, S.live and L.waitSat or L.waitTel, SMLSIZE, K5)
    end
  end

  local hdrY, hdrH = topY + 6, 26
  if pt then
    local isLast = (S.selOff == 0)
    drawFill(leftX, hdrY, leftW, hdrH, isLast and KA or K2)
    if not isLast then drawRect(leftX, hdrY, leftW, hdrH, KA) end
    local fg = isLast and K0 or KW
    local lbl = isLast and (S.live and L.lastLive or L.lastZero) or fmt("-%ds (#%d/%d)", S.selOff, S.selOff + 1, S.rCount)
    tLeft(leftX + 6, hdrY + 5, lbl, SMLSIZE, fg)
    tRight(leftX + leftW - 6, hdrY + 5, pt.hms, SMLSIZE, fg)
  else
    drawRect(leftX, hdrY, leftW, hdrH, KBDR)
    tCenter(leftX + floor(leftW * 0.5), hdrY + 5, L.ringEmpty, SMLSIZE, K5)
  end

  local cY = hdrY + hdrH + 8
  tLeft(leftX + 2, cY + 3, "LAT", SMLSIZE, K5)
  tRight(leftX + leftW - 2, cY, pt and S.p3Lat or "--", BOLD, KW)
  drawLine(leftX, cY + 25, leftX + leftW, cY + 25, DOTTED, K3)
  tLeft(leftX + 2, cY + 31, "LON", SMLSIZE, K5)
  tRight(leftX + leftW - 2, cY + 28, pt and S.p3Lon or "--", BOLD, KW)
  drawLine(leftX, cY + 54, leftX + leftW, cY + 54, SOLID, K3)

  local gY, halfW = cY + 60, floor(leftW * 0.5)
  tLeft(leftX + 2, gY, L.distHome, SMLSIZE, K5)
  tLeft(leftX + 2, gY + 14, pt and S.p3Dist or "--", SMLSIZE, KW)
  tLeft(leftX + halfW + 4, gY, L.altRel, SMLSIZE, K5)
  tLeft(leftX + halfW + 4, gY + 14, pt and S.p3Alt or "--", SMLSIZE, KW)

  tLeft(leftX + 2, gY + 36, L.gpsSpd, SMLSIZE, K5)
  tLeft(leftX + 2, gY + 50, pt and S.p3Gps or "--", SMLSIZE, KW)
  tLeft(leftX + halfW + 4, gY + 36, L.lnkPack, SMLSIZE, K5)
  tLeft(leftX + halfW + 4, gY + 50, pt and S.p3Lnk or "--", SMLSIZE, KW)

  local scrubH, btnH = 22, 28
  local scrubY = bottomY - scrubH - 5
  local btnY = scrubY - btnH - 6
  local bGap = 4
  local bw = floor((leftW - bGap * 3) / 4)
  local canOld = S.rCount > 1 and S.selOff < S.rCount - 1
  local canNew = S.rCount > 1 and S.selOff > 0

  S.addBtn(leftX, btnY, bw, btnH, "-5s", false, canOld, S.cbPrev5)
  S.addBtn(leftX + (bw + bGap), btnY, bw, btnH, "-1s", false, canOld, S.cbPrev1)
  S.addBtn(leftX + (bw + bGap) * 2, btnY, bw, btnH, "+1s", false, canNew, S.cbNext1)
  S.addBtn(leftX + (bw + bGap) * 3, btnY, leftW - (bw + bGap) * 3, btnH, L.btnLast, canNew, canNew, S.cbLast)

  drawFill(leftX, scrubY, leftW, scrubH, K1)
  drawRect(leftX, scrubY, leftW, scrubH, K4)
  if S.rCount > 0 then
    local ix, iw = leftX + 4, leftW - 8
    S.p3Ix, S.p3Iw = ix, iw
    local step = iw / RING_SEC
    local sw = floor(step) - 1
    if sw < 2 then sw = 2 end
    for off = 0, S.rCount - 1 do
      local slotX = floor(ix + (RING_SEC - 1 - off) * step)
      local isSel = (off == S.selOff)
      local sh = isSel and (scrubH - 4) or (off % 5 == 0 and (scrubH - 8) or (scrubH - 12))
      drawFill(slotX, scrubY + floor((scrubH - sh) * 0.5), sw, sh, isSel and KA or KBDR)
    end
    S.addArea(leftX, scrubY, leftW, scrubH, S.cbScrub)
  else
    tCenter(leftX + floor(leftW * 0.5), scrubY + 4, L.scrubHint, SMLSIZE, K4)
  end
end

-- ---------------------------------------------------------------------- Chrome & RTH Pop-Up
local function drawTopBar(S, t)
  local W, st = S.W, S.str
  local barH = 28
  drawFill(0, 0, W, barH, K0)
  drawLine(0, barH - 1, W, barH - 1, SOLID, KBDR)

  local inv, stTxt
  if S.live then inv, stTxt = false, st.lq
  elseif S.seen then inv, stTxt = true, L.lost .. fage((t - S.tLive) / 100)
  elseif S.saved then inv, stTxt = true, L.saved .. S.saved
  else inv, stTxt = false, L.noData end

  drawFill(6, 3, 132, 21, inv and KA or K1)
  drawRect(6, 3, 132, 21, KA)
  if S.live then drawFCir(16, 13, 3, KA) end
  tCenter(75, 6, stTxt, SMLSIZE, inv and K0 or KW)

  tLeft(146, 6, st.ring, SMLSIZE, K5)

  -- Tappable AG02 Gimbal Color Pill (GOLD / RED / BLK / BLUE / GRN / PURP / ORG)
  local thX, thW = 224, 52
  drawFill(thX, 3, thW, 21, KAD)
  drawRect(thX, 3, thW, 21, KA)
  tCenter(thX + floor(thW * 0.5), 6, S.themeShort, SMLSIZE, KA)
  S.addArea(thX, 0, thW, barH, S.cbTheme)

  tCenter(314, 6, S.sClk, SMLSIZE, KW)

  local fmW, fmX = 114, W - 120
  local fmTxt = S.sFM or "--"
  local fmInv = false
  if S.rthActive then fmInv = (floor(t / 35) % 2) == 0; fmTxt = L.rthAct
  elseif S.sFM == "!FS!" then fmInv = true end
  drawFill(fmX, 3, fmW, 21, fmInv and KA or K1)
  drawRect(fmX, 3, fmW, 21, KA)
  tCenter(fmX + floor(fmW * 0.5), 6, fmTxt, SMLSIZE, fmInv and K0 or KW)
  if S.rthActive then S.addArea(fmX, 0, fmW, barH, S.cbRthPop) end
end

local function drawBottomTabs(S, isFull)
  local W, H = S.W, S.H
  local tabH, tabY = 32, H - 32
  drawFill(0, tabY, W, tabH, K0)
  drawLine(0, tabY, W, tabY, SOLID, KBDR)
  if not isFull then
    drawFill(6, tabY + 4, W - 12, tabH - 8, KAD)
    drawRect(6, tabY + 4, W - 12, tabH - 8, KA)
    tCenter(floor(W * 0.5), tabY + 9, L.fullHint, SMLSIZE, KA2)
    return
  end
  local tabW = floor(W / 3)
  for i = 1, 3 do
    local tx = (i - 1) * tabW
    local tw = (i == 3) and (W - tx) or tabW
    local act = (S.page == i)
    if act then drawFill(tx + 2, tabY + 3, tw - 4, tabH - 6, KA)
    elseif i > 1 then drawLine(tx, tabY + 6, tx, H - 6, SOLID, K3) end
    tCenter(tx + floor(tw * 0.5), tabY + 9, PAGE_LABELS[i], SMLSIZE, act and K0 or K5)
    S.addArea(tx, tabY, tw, tabH, S.cbPage[i])
  end
end

local function drawRthPopup(S, t)
  if not S.rthActive or t >= S.rthPopUntil then return end
  local W, H, st = S.W, S.H, S.str
  local pw, ph = 344, 146
  local px, py = floor((W - pw) * 0.5), floor((H - ph) * 0.5) - 6

  drawFill(px - 4, py - 4, pw + 8, ph + 8, K0)
  drawFill(px, py, pw, ph, K1)
  drawRect(px, py, pw, ph, KA)
  drawRect(px + 1, py + 1, pw - 2, ph - 2, KA2)

  drawFill(px + 2, py + 2, pw - 4, 36, KA)
  drawHouse(px + 24, py + 13, K0)
  tCenter(px + floor(pw * 0.5) + 8, py + 10, L.rthTitle, BOLD, K0)
  tCenter(px + floor(pw * 0.5), py + 44, L.rthSub, SMLSIZE, KA2)

  local mY, mW = py + 64, floor((pw - 24) / 3)
  local c1x, c2x, c3x = px + 8, px + 12 + mW, px + 16 + mW * 2
  drawRect(c1x, mY, mW, 40, KBDR)
  tCenter(c1x + floor(mW * 0.5), mY + 2, L.distHome, SMLSIZE, K5)
  tCenter(c1x + floor(mW * 0.5), mY + 18, st.dist, BOLD, KW)

  drawRect(c2x, mY, mW, 40, KBDR)
  tCenter(c2x + floor(mW * 0.5), mY + 2, L.rthAlt, SMLSIZE, K5)
  tCenter(c2x + floor(mW * 0.5), mY + 18, st.alt .. st.altU, BOLD, KW)

  drawRect(c3x, mY, mW, 40, KBDR)
  tCenter(c3x + floor(mW * 0.5), mY + 2, L.rthPack, SMLSIZE, K5)
  tCenter(c3x + floor(mW * 0.5), mY + 18, st.vlt, BOLD, KW)

  local rem = (S.rthPopUntil - t) / RTH_POP_T
  if rem < 0 then rem = 0 elseif rem > 1 then rem = 1 end
  local barX, barY, barW = px + 10, py + ph - 26, pw - 128
  drawRect(barX, barY + 6, barW, 8, KBDR)
  local fw = floor((barW - 2) * rem + 0.5)
  if fw > 0 then drawFill(barX + 1, barY + 7, fw, 6, KA) end

  S.addBtn(px + pw - 110, barY - 2, 100, 24, L.rthOk, true, true, S.cbRthOk)
end

local function drawCompactZone(S, t)
  local z, st = S.zone, S.str
  local x, y, w, h = floor(z.x), floor(z.y), floor(z.w), floor(z.h)
  drawFill(x, y, w, h, K0)
  drawRect(x, y, w, h, KA)
  drawFill(x + 1, y + 1, w - 2, 20, KA)
  tLeft(x + 6, y + 3, "LRLite " .. S.themeShort, SMLSIZE, K0)
  local lbl = S.live and st.lq or (S.seen and (L.lost .. fage((t - S.tLive) / 100)) or (S.saved and (L.saved .. S.saved) or L.noData))
  tRight(x + w - 6, y + 3, lbl, SMLSIZE, K0)
  if h >= 68 then
    tLeft(x + 8, y + 26, st.vlt .. " | " .. st.sats .. " SAT", BOLD, KW)
    if h >= 98 then tLeft(x + 8, y + 54, L.homeTag .. st.dist .. " | " .. st.ring, SMLSIZE, K5) end
    if h >= 126 then tCenter(x + floor(w * 0.5), y + h - 20, L.touchHint, SMLSIZE, K4) end
  end
end

-- ---------------------------------------------------------------------- Input & Lifecycle
local function nextPage(S) S.page = (S.page % 3) + 1 end
local function prevPage(S) S.page = ((S.page - 2) % 3) + 1 end

local function fireTap(S, tx, ty)
  if S.tapped or S.swiped or not tx or not ty then return end
  S.tapped = true
  for i = S.nAreas, 1, -1 do
    local a = S.areas[i]
    if tx >= a.x1 and tx <= a.x2 and ty >= a.y1 and ty <= a.y2 then
      if a.cb then a.cb(tx, ty) end
      break
    end
  end
end

local function handleInput(S, event, touchState)
  if not event or event == 0 then return end
  if touchState then
    if event == EVT_TOUCH_FIRST then
      S.swiped, S.tapped, S.dragX0, S.dragY0 = false, false, touchState.x, touchState.y
    elseif event == EVT_TOUCH_SLIDE and not S.swiped then
      if touchState.swipeLeft then nextPage(S); S.swiped = true
      elseif touchState.swipeRight then prevPage(S); S.swiped = true
      elseif touchState.x and (touchState.startX or S.dragX0) then
        local dx = touchState.x - (touchState.startX or S.dragX0)
        local dy = (touchState.y or 0) - (touchState.startY or S.dragY0 or 0)
        if abs(dx) >= 55 and abs(dx) > abs(dy) * 1.3 then
          if dx < 0 then nextPage(S) else prevPage(S) end
          S.swiped = true
        end
      end
    elseif event == EVT_TOUCH_TAP then
      fireTap(S, touchState.x or S.dragX0, touchState.y or S.dragY0)
    elseif event == EVT_TOUCH_BREAK then
      -- Fallback for slower thumb presses (>250ms) where EdgeTX 3.0 skips EVT_TOUCH_TAP
      if not S.swiped and not S.tapped then
        local bx = touchState.x or S.dragX0
        local by = touchState.y or S.dragY0
        if bx and by and S.dragX0 and S.dragY0
           and abs(bx - S.dragX0) < 30 and abs(by - S.dragY0) < 30 then
          fireTap(S, bx, by)
        end
      end
      S.swiped, S.dragX0, S.dragY0 = false, nil, nil
    end
  else
    if event == EVT_VIRTUAL_NEXT_PAGE then nextPage(S)
    elseif event == EVT_VIRTUAL_PREV_PAGE then prevPage(S)
    elseif event == EVT_VIRTUAL_NEXT then
      if S.page == 3 then
        if S.rCount > 0 and S.selOff < S.rCount - 1 then S.selOff = S.selOff + 1 end
      else nextPage(S) end
    elseif event == EVT_VIRTUAL_PREV then
      if S.page == 3 then
        if S.selOff > 0 then S.selOff = S.selOff - 1 end
      else prevPage(S) end
    elseif event == EVT_VIRTUAL_ENTER then
      if S.page == 2 then S.quadMode = not S.quadMode
      elseif S.page == 3 then S.selOff = 0 end
    end
  end
end

local function update(S, opts)
  S.options = opts
  S.quadMode = (opts.QuadMode or 1) ~= 0
  S.pitchDir = ((opts.PitchInv or 0) ~= 0) and -1 or 1
  S.rollDir  = ((opts.RollInv or 0) ~= 0) and 1 or -1
end

local function refresh(S, event, touchState)
  local t = getTime()
  if t - S.tSample >= SAMPLE_T then
    S.tSample = t
    S.sample(t, true)
  end

  local isFull = (event ~= nil)
  if not isFull and (S.zone.w < 400 or S.zone.h < 220) then
    drawCompactZone(S, t)
    return
  end

  S.W = isFull and (LCD_W or 480) or S.zone.w
  S.H = isFull and (LCD_H or 320) or S.zone.h
  if isFull then handleInput(S, event, touchState) end

  drawFill(0, 0, S.W, S.H, K0)
  S.nAreas = 0

  drawTopBar(S, t)
  local topY, bottomY = 28, S.H - 32
  if S.page == 1 then drawPreflt(S, topY, bottomY)
  elseif S.page == 2 then drawHorizon(S, topY, bottomY)
  else drawRecovr(S, topY, bottomY) end
  drawBottomTabs(S, isFull)
  drawRthPopup(S, t)
end

local function background(S)
  local t = getTime()
  if t - S.tSample >= BG_T then
    S.tSample = t
    S.sample(t, false)
  end
end

return {
  name       = "LRLite",
  options    = options,
  create     = create,
  update     = update,
  refresh    = refresh,
  background = background,
}
