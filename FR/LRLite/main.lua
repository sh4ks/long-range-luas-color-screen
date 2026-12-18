-- LRLite: Universal Ultra-Light Long-Range Suite for EdgeTX Color Touch Radios
-- Auto-adapts natively to:
--   - 480x320 : RadioMaster TX15 / TX15 Max / GX15, Jumper T15 / T15 Pro / T15 H7 / T22, Flysky PL18 / ST16
--   - 480x272 : RadioMaster TX16S / MKII, HelloRadioSky V15 / V16, Jumper T16 / T18, FrSky Horus X10 / X12S
--   - 800x480 : RadioMaster TX16S MK3 (Native HD cockpit layout & oversized QR)
-- EdgeTX 2.11+ / 3.0 (Lua 5.3), Zero-Allocation Hot Loop, 7 RadioMaster AG02 Gimbal Color Themes.
--
-- Optimizations for minimal CPU & RAM load (STM32F4 & STM32H7 safe):
--   - Zero per-frame table allocations (pre-allocated ring, polygon, layout profiles & touch buffers)
--   - Precomputed Roll Arc sin/cos tables (zero trig in static arc loop)
--   - Cached formatted strings & cached text widths (sizeText only called on value change)
--   - getDateTime() polled once every 5s (not every frame!)
--   - 5 Hz telemetry sampling (matches ELRS 150Hz @ 1:32) / 1 Hz minimal background loop
--
-- 3 Swipeable Color Screens:
--   1 PREFLT  : Link RF (TX mW, VTX mW, ANT1/ANT2, LQ, SNR), Power (Pack V, A, mAh, TX Batt), GPS & 30s Ring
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
local atan2 = math.atan2 or math.atan
local fmt, byte, sub, match, find, upper =
  string.format, string.byte, string.sub, string.match, string.find, string.upper
local getValue, getTime, getFieldInfo, getDateTime =
  getValue, getTime, getFieldInfo, getDateTime
local drawFill, drawRect, drawLine, drawTri =
  lcd.drawFilledRectangle, lcd.drawRectangle, lcd.drawLine, lcd.drawFilledTriangle
local drawFCir, drawText, sizeText =
  lcd.drawFilledCircle, lcd.drawText, lcd.sizeText

local DEG2RAD = 0.0174532925
local STD     = 0 -- EdgeTX standard 16px font flag

-- Precomputed zero-allocation screen layout profiles (480x272 | 480x320 | 800x480)
local PROF_272 = {
  id = "272",
  -- Fonts
  fSml = SMLSIZE, fBld = BOLD, fMid = MIDSIZE, fDbl = DBLSIZE, fBig = DBLSIZE,
  fBtn = SMLSIZE, fBtnH = 13, fTop = SMLSIZE, fTab = SMLSIZE,
  -- Chrome
  topH = 24, pillY = 2, pillH = 19, topTxtY = 5,
  lqW = 132, ringX = 146, thX = 224, thW = 52, clkX = 314, fmW = 114,
  tabH = 26, tabTxtY = 6,
  -- Page 1: PREFLT (contentH = 222)
  p1Pad = 8, p1HdrOff = 3, p1HdrH = 17, p1HdrTxt = 2, p1BtnH = 24, p1BtnGap = 3,
  p1BigOff = 19, p1SubOff = 50,
  p1A1Off = 69, p1BarOff = 14, p1BarH = 7, p1A2Step = 26, p1VtxStep = 26,
  p1AmpOff = 70, p1TxOff = 96, p1TxBarOff = 20, p1TxBarH = 9,
  p1LatOff = 70, p1LonOff = 87, p1HmOff = 109, p1HmH = 18, p1HmTxt = 2,
  p1FootOff = 15, p1FootLine = 4,
  -- Page 2: HORIZON (vh = 218)
  sideW = 88, vPad = 2, pxDeg = 2.3, arcMax = 84, magH = 20,
  borW = 40, borH = 7, borDrop = 13, borGap = 16, borDot = 9,
  axisW = 74, axisH = 21, axisTxt = 3, axisPad = 5,
  qPillW = 53, qPillH = 19,
  hBoxW = 128, hBoxH = 21, hBoxTxt = 2,
  topCardH = 34, topLblY = 2, topValY = 15,
  spH = 44, spOff = 41, spValY = 2, spLblY = 28, spTriM = 10,
  s3Gap = 4, s3H = 36, s3ValY = 2, s3LblY = 19,
  botYOff = 35, botSubY = 15, vspdOff = 12, vspdStep = 9,
  -- Page 3: QR / 30s (contentH = 222)
  qrScale = 6, qrQuiet = 8, qrPad = 8, qrTop = 4, qrCapOff = 4,
  p3HdrH = 22, p3HdrTxt = 4, p3CoordGap = 5, p3LonOff = 25, p3Div1 = 21, p3Div2 = 45,
  p3GridGap = 50, p3ValOff = 13, p3Row2 = 31,
  p3ScrubH = 19, p3BtnH = 24, p3BtnGap = 5, p3ScrubPad = 4,
  ramHdrPad = 10, ramHdrTop = 10, ramHdrH = 20, ramHdrTxt = 3,
  ramCntY = 40, ramCntF = MIDSIZE, ramL1Y = 72, ramL2Y = 92, ramL3Y = 108,
  ramBtnPad = 18, ramBtnBot = 38, ramBtnH = 28,
  -- RTH Pop-Up
  rthW = 344, rthH = 136, rthTitleH = 32, rthSubY = 38, rthMetY = 56, rthMetH = 38,
  rthOkW = 100, rthOkH = 22, rthBarBot = 24, cornerLen = 12,
}

local PROF_320 = {
  id = "320",
  -- Fonts (exact TX15 Max baseline!)
  fSml = SMLSIZE, fBld = BOLD, fMid = MIDSIZE, fDbl = DBLSIZE, fBig = DBLSIZE,
  fBtn = SMLSIZE, fBtnH = 13, fTop = SMLSIZE, fTab = SMLSIZE,
  -- Chrome
  topH = 28, pillY = 3, pillH = 21, topTxtY = 6,
  lqW = 132, ringX = 146, thX = 224, thW = 52, clkX = 314, fmW = 114,
  tabH = 32, tabTxtY = 9,
  -- Page 1: PREFLT (contentH = 260)
  p1Pad = 8, p1HdrOff = 6, p1HdrH = 20, p1HdrTxt = 3, p1BtnH = 28, p1BtnGap = 5,
  p1BigOff = 26, p1SubOff = 65,
  p1A1Off = 84, p1BarOff = 15, p1BarH = 9, p1A2Step = 31, p1VtxStep = 29,
  p1AmpOff = 86, p1TxOff = 114, p1TxBarOff = 24, p1TxBarH = 11,
  p1LatOff = 86, p1LonOff = 106, p1HmOff = 130, p1HmH = 20, p1HmTxt = 3,
  p1FootOff = 16, p1FootLine = 5,
  -- Page 2: HORIZON (vh = 254)
  sideW = 88, vPad = 3, pxDeg = 2.8, arcMax = 100, magH = 22,
  borW = 40, borH = 7, borDrop = 13, borGap = 16, borDot = 9,
  axisW = 74, axisH = 22, axisTxt = 6, axisPad = 5,
  qPillW = 53, qPillH = 20,
  hBoxW = 128, hBoxH = 23, hBoxTxt = 3,
  topCardH = 38, topLblY = 3, topValY = 18,
  spH = 52, spOff = 48, spValY = 4, spLblY = 34, spTriM = 12,
  s3Gap = 7, s3H = 42, s3ValY = 3, s3LblY = 23,
  botYOff = 40, botSubY = 16, vspdOff = 12, vspdStep = 10,
  -- Page 3: QR / 30s (contentH = 260)
  qrScale = 7, qrQuiet = 11, qrPad = 8, qrTop = 6, qrCapOff = 5,
  p3HdrH = 26, p3HdrTxt = 5, p3CoordGap = 8, p3LonOff = 31, p3Div1 = 25, p3Div2 = 54,
  p3GridGap = 60, p3ValOff = 14, p3Row2 = 36,
  p3ScrubH = 22, p3BtnH = 28, p3BtnGap = 6, p3ScrubPad = 5,
  ramHdrPad = 12, ramHdrTop = 14, ramHdrH = 22, ramHdrTxt = 4,
  ramCntY = 54, ramCntF = DBLSIZE, ramL1Y = 96, ramL2Y = 118, ramL3Y = 136,
  ramBtnPad = 24, ramBtnBot = 48, ramBtnH = 32,
  -- RTH Pop-Up
  rthW = 344, rthH = 146, rthTitleH = 36, rthSubY = 44, rthMetY = 64, rthMetH = 40,
  rthOkW = 100, rthOkH = 24, rthBarBot = 26, cornerLen = 14,
}

local PROF_800 = {
  id = "800",
  -- Fonts (EXTRA-LARGE native HD cockpit typography for 5" 800x480 TX16S MK3!)
  fSml = BOLD, fBld = DBLSIZE, fMid = XXLSIZE, fDbl = XXLSIZE, fBig = XXLSIZE,
  fBtn = MIDSIZE, fBtnH = 22, fTop = MIDSIZE, fTab = MIDSIZE,
  -- Chrome (topH = 44, tabH = 48 -> contentH = 388)
  topH = 44, pillY = 4, pillH = 35, topTxtY = 10,
  lqW = 228, ringX = 248, thX = 368, thW = 102, clkX = 532, fmW = 198,
  tabH = 48, tabTxtY = 12,
  -- Page 1: PREFLT (contentH = 388)
  p1Pad = 12, p1HdrOff = 8, p1HdrH = 34, p1HdrTxt = 5, p1BtnH = 44, p1BtnGap = 6,
  p1BigOff = 38, p1SubOff = 88,
  p1A1Off = 114, p1BarOff = 24, p1BarH = 14, p1A2Step = 50, p1VtxStep = 48,
  p1AmpOff = 116, p1TxOff = 160, p1TxBarOff = 38, p1TxBarH = 16,
  p1LatOff = 116, p1LonOff = 152, p1HmOff = 194, p1HmH = 34, p1HmTxt = 6,
  p1FootOff = 26, p1FootLine = 7,
  -- Page 2: HORIZON (vh = 380, vw = 476)
  sideW = 162, vPad = 4, pxDeg = 4.3, arcMax = 150, magH = 34,
  borW = 62, borH = 10, borDrop = 20, borGap = 24, borDot = 13,
  axisW = 134, axisH = 40, axisTxt = 6, axisPad = 7,
  qPillW = 94, qPillH = 34,
  hBoxW = 236, hBoxH = 40, hBoxTxt = 5,
  topCardH = 60, topLblY = 3, topValY = 23,
  spH = 88, spOff = 78, spValY = 5, spLblY = 58, spTriM = 18,
  s3Gap = 8, s3H = 66, s3ValY = 4, s3LblY = 39,
  botYOff = 58, botSubY = 23, vspdOff = 18, vspdStep = 14,
  -- Page 3: QR / 30s (contentH = 388 -> 345x345 giant QR!)
  qrScale = 11, qrQuiet = 13, qrPad = 12, qrTop = 8, qrCapOff = 6,
  p3HdrH = 38, p3HdrTxt = 7, p3CoordGap = 10, p3LonOff = 48, p3Div1 = 38, p3Div2 = 84,
  p3GridGap = 92, p3ValOff = 21, p3Row2 = 58,
  p3ScrubH = 32, p3BtnH = 44, p3BtnGap = 8, p3ScrubPad = 6,
  ramHdrPad = 16, ramHdrTop = 18, ramHdrH = 36, ramHdrTxt = 6,
  ramCntY = 82, ramCntF = XXLSIZE, ramL1Y = 148, ramL2Y = 182, ramL3Y = 210,
  ramBtnPad = 34, ramBtnBot = 66, ramBtnH = 48,
  -- RTH Pop-Up
  rthW = 600, rthH = 246, rthTitleH = 56, rthSubY = 66, rthMetY = 100, rthMetH = 72,
  rthOkW = 190, rthOkH = 40, rthBarBot = 46, cornerLen = 20,
}

local function pickProfile(W, H)
  if W >= 700 then return PROF_800 end
  if H <= 284 then return PROF_272 end
  return PROF_320
end

local options = {
  { "QuadMode", BOOL, 1 }, -- 1 = Quad (-30 deg cruise line), 0 = Wing (0 deg)
  { "HasMag",   BOOL, 0 }, -- 1 = Show Compass Heading Tape (0 = OFF by default)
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
  txBat     = "TX BATT",
  profQuad  = "MODE: QUAD -30",
  profWing  = "MODE: WING 0",
  satsLbl   = "SATELLITES",
  homeOk    = "HOME LOCKED",
  homeWait  = "WAIT HOME",
  ringP     = "RING 30s: %d/%ds",
  ringP0    = "RING 30s: 0/30s",
  btnQuad   = "QUAD (-30)",
  btnWing   = "WING (0)",
  btnMagOn  = "COMPASS ON",
  btnMagOff = "COMPASS OFF",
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
  txBat     = "BAT RADIO",
  profQuad  = "PROFIL: QUAD -30",
  profWing  = "PROFIL: AILE 0",
  satsLbl   = "SATELLITES",
  homeOk    = "BASE VERROUILLEE",
  homeWait  = "ATTENTE BASE",
  ringP     = "MEM 30s: %d/%ds",
  ringP0    = "MEM 30s: 0/30s",
  btnQuad   = "QUAD (-30)",
  btnWing   = "AILE (0)",
  btnMagOn  = "BOUSSOLE ON",
  btnMagOff = "BOUSSOLE OFF",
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
local CMP_LBL     = { [0]="N", [30]="3", [60]="6", [90]="E", [120]="12", [150]="15", [180]="S", [210]="21", [240]="24", [270]=L.west, [300]="30", [330]="33" }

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
  local initMag = (opts.HasMag or 0) ~= 0
  local tf = io.open(THEME_CFG, "r")
  if tf then
    local ts = io.read(tf, 16)
    io.close(tf)
    if ts then
      local ti, tm = match(ts, "^(%d+),?(%d*)")
      ti = tonumber(ti)
      if ti and ti >= 1 and ti <= #AG02_THEMES then initTheme = floor(ti) end
      if tm == "1" then initMag = true elseif tm == "0" then initMag = false end
    end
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
    U = pickProfile(LCD_W or 480, LCD_H or 320),
    page = 2,
    themeIdx = initTheme,
    themeShort = themeLabel(initTheme),
    themeBtn = "AG02: " .. themeLabel(initTheme),

    quadMode = (opts.QuadMode or 1) ~= 0,
    hasMag   = initMag,
    pitchDir = ((opts.PitchInv or 0) ~= 0) and 1 or -1,
    rollDir  = ((opts.RollInv or 0) ~= 0) and 1 or -1,

    ids = {},
    tRes = -1000, tSample = -1000, tLive = 0, tClk = -1000, sClk = "--:--",
    live = false, seen = false, saved = nil, armed = nil,

    -- Live telemetry
    LQ = nil, SATS = nil, RXBT = nil, AMP = nil, CAP = nil,
    TPWR = nil, VTXP = nil, vtxPresetIdx = 0, R1 = nil, R2 = nil, SNR = nil, FM = nil, sFM = "--",
    PITCH = nil, ROLL = nil, HDG = nil, homeDeg = nil, SPD = nil, SPD3D = nil, VSPD = nil,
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
      pitch = "P --", roll = "R --", hdg = "---",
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
  local function saveCfg()
    local f = io.open(THEME_CFG, "w")
    if f then io.write(f, tostring(S.themeIdx) .. "," .. (S.hasMag and "1" or "0")); io.close(f) end
  end
  S.setTheme = function(idx)
    idx = ((floor(idx) - 1) % #AG02_THEMES) + 1
    S.themeIdx = idx
    S.themeShort = themeLabel(idx)
    S.themeBtn = "AG02: " .. S.themeShort
    applyTheme(idx)
    saveCfg()
  end
  S.cbTheme   = function() S.setTheme(S.themeIdx + 1) end
  S.cbMag     = function() S.hasMag = not S.hasMag; saveCfg() end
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
    local U   = S.U
    local bg  = inverted and KA or (enabled and K2 or K0)
    local bdr = enabled and KA or K3
    local fg  = inverted and K0 or (enabled and KW or K4)
    drawFill(x, y, w, h, bg)
    drawRect(x, y, w, h, bdr)
    tCenter(x + floor(w * 0.5), y + floor((h - U.fBtnH) * 0.5), label, U.fBtn, fg)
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
      ids.H = ids.H or fid("Hdg"); ids.Y = ids.Y or fid("Yaw")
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

      if S.hasMag then
        local h = ids.H and getValue(ids.H)
        if type(h) ~= "number" or (h == 0 and ids.Y) then
          local yv = ids.Y and getValue(ids.Y)
          if type(yv) == "number" then h = yv * 57.29578 end
        end
        if type(h) == "number" then
          h = h % 360
          S.HDG = h
          local hi = floor(h + 0.5) % 360
          if hi ~= pv.hdg then pv.hdg = hi; st.hdg = fmt("%03d", hi) end
        end
      end

      if S.LA and S.HLA then
        local d, dx, dy = distMeters(S.LA, S.LO, S.HLA, S.HLO)
        S.distHome = d
        if S.hasMag and d >= 5 then
          S.homeDeg = (atan2(-dx, -dy) * 57.29578) % 360
        else
          S.homeDeg = nil
        end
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
  local W, st, U = S.W, S.str, S.U
  local pad = U.p1Pad
  local colW = floor((W - pad * 2) / 3)
  local x1, x2, x3 = pad, pad + colW, pad + colW * 2
  local hdrY = topY + U.p1HdrOff
  local btnH = U.p1BtnH
  local btnY = bottomY - btnH - U.p1BtnGap
  local bodyBot = btnY - (U.id == "800" and 12 or (U.id == "272" and 5 or 8))
  local fS, fB, fBig = U.fSml, U.fBld, U.fBig
  local fHdr = U.id == "800" and MIDSIZE or SMLSIZE
  local fVal = U.id == "800" and MIDSIZE or SMLSIZE

  drawLine(x2 - 3, hdrY, x2 - 3, bodyBot, SOLID, KBDR)
  drawLine(x3 - 3, hdrY, x3 - 3, bodyBot, SOLID, KBDR)

  -- Column 1: LINK RF (TX mW, ANT1/ANT2, VTX PWR, LQ/SNR)
  local c1x = x1 + floor((colW - 6) * 0.5)
  drawFill(x1, hdrY, colW - 8, U.p1HdrH, KA)
  tCenter(c1x, hdrY + U.p1HdrTxt, L.rfHdr, fHdr, K0)

  tCenter(c1x, hdrY + U.p1BigOff, st.tpwr, fBig, KW)
  tCenter(c1x, hdrY + U.p1SubOff, "mW TX", fS, KA2)

  local yA1 = hdrY + U.p1A1Off
  tLeft(x1 + 2, yA1, "ANT 1", fS, K5)
  tRight(x1 + colW - 10, yA1 - (U.id == "800" and 3 or 0), st.r1, fVal, KW)
  local p1 = S.R1 and ((S.R1 + 110) / 80) or 0
  if p1 < 0 then p1 = 0 elseif p1 > 1 then p1 = 1 end
  drawFastBar(x1 + 2, yA1 + U.p1BarOff, colW - 12, U.p1BarH, p1)

  local yA2 = yA1 + U.p1A2Step
  tLeft(x1 + 2, yA2, "ANT 2", fS, K5)
  tRight(x1 + colW - 10, yA2 - (U.id == "800" and 3 or 0), st.r2, fVal, KW)
  local p2 = S.R2 and ((S.R2 + 110) / 80) or 0
  if p2 < 0 then p2 = 0 elseif p2 > 1 then p2 = 1 end
  drawFastBar(x1 + 2, yA2 + U.p1BarOff, colW - 12, U.p1BarH, p2)

  local yVtx = yA2 + U.p1VtxStep
  tLeft(x1 + 2, yVtx, L.vtxPwr, fS, K5)
  tRight(x1 + colW - 10, yVtx - (U.id == "800" and 3 or 0), st.vtx, fVal, KA)
  S.addArea(x1, yVtx - 2, colW - 8, U.id == "800" and 28 or 18, S.cycleVtxPreset)

  local yF = bodyBot - U.p1FootOff
  drawLine(x1, yF - U.p1FootLine, x1 + colW - 8, yF - U.p1FootLine, DOTTED, KBDR)
  tLeft(x1 + 2, yF, S.live and st.lq or "LQ --", fVal, KA)
  tRight(x1 + colW - 10, yF, st.snr, fVal, K5)

  -- Column 2: POWER (Pack V, Amps, mAh consumed, TX Batt)
  local c2x = x2 + 2 + floor((colW - 6) * 0.5)
  drawFill(x2 + 2, hdrY, colW - 8, U.p1HdrH, KA)
  tCenter(c2x, hdrY + U.p1HdrTxt, L.pwrHdr, fHdr, K0)

  tCenter(c2x, hdrY + U.p1BigOff, st.vlt, fBig, KW)
  tCenter(c2x, hdrY + U.p1SubOff, L.dronePack, fS, KA2)

  tLeft(x2 + 4, hdrY + U.p1AmpOff, st.amp, fVal, KW)
  tRight(x2 + colW - 8, hdrY + U.p1AmpOff, st.cap, fVal, KA)

  local yTx = hdrY + U.p1TxOff
  drawLine(x2 + 2, yTx - (U.id == "800" and 10 or 7), x2 + colW - 6, yTx - (U.id == "800" and 10 or 7), DOTTED, KBDR)
  tLeft(x2 + 4, yTx + (U.id == "800" and 4 or 0), L.txBat, fS, K5)
  tRight(x2 + colW - 8, yTx - (U.id == "800" and 4 or 2), st.txv, fB, KW)

  local bx, by, bw, bh = x2 + 4, yTx + U.p1TxBarOff, colW - 12, U.p1TxBarH
  local txPct = (S.bMin and S.bMax and S.bMax > S.bMin) and ((S.txVolt - S.bMin) / (S.bMax - S.bMin)) or 0
  if txPct < 0 then txPct = 0 elseif txPct > 1 then txPct = 1 end
  drawFastBar(bx, by, bw, bh, txPct)
  if S.bWarn and S.bMin and S.bMax and S.bWarn > S.bMin and S.bWarn < S.bMax then
    local wx = bx + floor(bw * (S.bWarn - S.bMin) / (S.bMax - S.bMin) + 0.5)
    drawLine(wx, by - 3, wx, by + bh + 2, SOLID, KW)
  end

  drawLine(x2 + 2, yF - U.p1FootLine, x2 + colW - 6, yF - U.p1FootLine, DOTTED, KBDR)
  tCenter(c2x, yF, S.quadMode and L.profQuad or L.profWing, fS, K5)

  -- Column 3: GPS & 30s RING
  local c3x = x3 + 2 + floor((colW - 6) * 0.5)
  drawFill(x3 + 2, hdrY, colW - 6, U.p1HdrH, KA)
  tCenter(c3x, hdrY + U.p1HdrTxt, L.gpsHdr, fHdr, K0)

  tCenter(c3x, hdrY + U.p1BigOff, st.sats, fBig, KW)
  tCenter(c3x, hdrY + U.p1SubOff, L.satsLbl, fS, KA2)

  tLeft(x3 + 4, hdrY + U.p1LatOff + (U.id == "800" and 3 or 0), "LAT", fS, K5)
  tRight(x3 + colW - 6, hdrY + U.p1LatOff, st.lat, fVal, KW)
  tLeft(x3 + 4, hdrY + U.p1LonOff + (U.id == "800" and 3 or 0), "LON", fS, K5)
  tRight(x3 + colW - 6, hdrY + U.p1LonOff, st.lon, fVal, KW)

  local yHm = hdrY + U.p1HmOff
  if S.HLA then
    drawFill(x3 + 4, yHm, colW - 10, U.p1HmH, KA)
    tCenter(c3x, yHm + U.p1HmTxt, L.homeOk, fHdr, K0)
  else
    drawRect(x3 + 4, yHm, colW - 10, U.p1HmH, KBDR)
    tCenter(c3x, yHm + U.p1HmTxt, L.homeWait, fHdr, K5)
  end

  drawLine(x3 + 2, yF - U.p1FootLine, x3 + colW - 4, yF - U.p1FootLine, DOTTED, KBDR)
  tCenter(c3x, yF, st.ringP, fVal, KA)

  -- Bottom 4 tactile switches: PROFIL | BOUSSOLE | AG02 COLOR | SET HOME
  local bGap = U.id == "800" and 8 or 5
  local sw = floor((W - pad * 2 - bGap * 3) / 4)
  S.addBtn(pad, btnY, sw, btnH,
    S.quadMode and L.btnQuad or L.btnWing, false, true, S.cbQuad)
  S.addBtn(pad + (sw + bGap), btnY, sw, btnH,
    S.hasMag and L.btnMagOn or L.btnMagOff, S.hasMag, true, S.cbMag)
  S.addBtn(pad + (sw + bGap) * 2, btnY, sw, btnH,
    S.themeBtn, true, true, S.cbTheme)
  S.addBtn(pad + (sw + bGap) * 3, btnY, W - pad - (pad + (sw + bGap) * 3), btnH,
    L.btnHome, false, (S.LA ~= nil and S.LO ~= nil), S.cbSetHome)
end

-- ---------------------------------------------------------------------- PAGE 2: HORIZON (Full-Height PFD)
local function drawHorizon(S, topY, bottomY)
  local W, st, U = S.W, S.str, S.U
  local sideW = U.sideW
  local isHD = (U.id == "800")
  local fS, fB, fM = U.fSml, U.fBld, U.fMid
  local fPill = isHD and MIDSIZE or SMLSIZE

  local panelY0 = topY + U.vPad
  local panelY1 = bottomY - U.vPad - 1
  local panelH  = panelY1 - panelY0 + 1
  local magH    = S.hasMag and U.magH or 0
  local vx0, vy0 = sideW, panelY0 + magH
  local vw, vh = W - sideW * 2, panelY1 - vy0 + 1
  local vx1, vy1 = vx0 + vw - 1, panelY1
  local cx, cy = vx0 + floor(vw * 0.5), vy0 + floor(vh * 0.5)
  local PX_DEG = U.pxDeg

  -- 0. OPTIONAL COMPASS HEADING TAPE (only when HasMag = 1!)
  if S.hasMag then
    local ty0 = panelY0
    drawFill(vx0, ty0, vw, magH, K0)
    drawRect(vx0, ty0, vw, magH, KBDR)
    local hdg = S.HDG or 0
    local pxD = isHD and 3.0 or 2.0
    local halfDeg = floor((vw * 0.5) / pxD)
    local startD = floor((hdg - halfDeg) / 15) * 15
    local endD = hdg + halfDeg + 15
    local fCmp = isHD and BOLD or SMLSIZE
    local lblY = ty0 + (isHD and 4 or 2)
    local tkBot = ty0 + magH - 1
    local boxW = isHD and 68 or 42
    local boxX0, boxX1 = cx - floor(boxW * 0.5), cx + floor(boxW * 0.5)
    for d = startD, endD, 15 do
      local x = floor(cx + (d - hdg) * pxD + 0.5)
      if x >= vx0 + 6 and x <= vx1 - 6 then
        local d360 = d % 360
        local isMaj = (d360 % 30 == 0)
        drawLine(x, tkBot - (isMaj and (isHD and 8 or 5) or (isHD and 5 or 3)), x, tkBot, SOLID, isMaj and KW or K4)
        if isMaj and (x < boxX0 - 8 or x > boxX1 + 8) then
          local lb = CMP_LBL[d360]
          if lb then tCenter(x, lblY, lb, fCmp, (d360 % 90 == 0) and KA or K5) end
        end
      end
    end
    -- Home bearing marker on compass tape
    if S.homeDeg then
      local diff = ((S.homeDeg - hdg + 540) % 360) - 180
      local hx = floor(cx + diff * pxD + 0.5)
      if hx < vx0 + 7 then hx = vx0 + 7 elseif hx > vx1 - 7 then hx = vx1 - 7 end
      local hs = isHD and 6 or 4
      drawTri(hx, tkBot - hs - 1, hx - hs, tkBot - 1, hx + hs, tkBot - 1, KA)
    end
    -- Centered live heading readout box
    drawFill(boxX0, ty0 + 1, boxW, magH - 2, K1)
    drawRect(boxX0, ty0 + 1, boxW, magH - 2, KA)
    tCenter(cx, ty0 + (isHD and 5 or 3), st.hdg, isHD and MIDSIZE or SMLSIZE, KW)
  end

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
    local mX = isHD and 28 or 18
    local mTop = isHD and 42 or 26
    local mBot = isHD and 40 or 24
    local sx0, sx1, sy0, sy1 = vx0 + mX, vx1 - mX, vy0 + mTop, vy1 - mBot
    for th = -75, 75, 15 do
      if th ~= 0 then
        local v = (pitch - th) * PX_DEG
        if abs(v) <= vh * 0.50 then
          local px, py = cx + v * sa, cy + v * ca
          local isCruise = (S.quadMode and th == -30)
          local isMaj = (th % 30 == 0)
          local hw = isCruise and (isHD and 92 or 58) or (isMaj and (isHD and 60 or 38) or (isHD and 28 or 18))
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
              local hLen = isHD and 8 or 5
              local hx, hy = floor(hLen * sa + 0.5), floor(hLen * ca + 0.5)
              drawLine(ix1, iy1, ix1 + hx, iy1 + hy, SOLID, KW)
              drawLine(ix2, iy2, ix2 + hx, iy2 + hy, SOLID, KW)
            else
              local gLen = isHD and 16 or 10
              local gx, gy = gLen * ca, gLen * sa
              drawLine(ix1, iy1, floor(px - gx + 0.5), floor(py + gy + 0.5), SOLID, K5)
              drawLine(floor(px + gx + 0.5), floor(py - gy + 0.5), ix2, iy2, SOLID, K5)
            end
            if isMaj then
              local lbl = th == -60 and "-60" or (th == -30 and "-30" or (th == 30 and "30" or "60"))
              local lc = isCruise and KA or KW
              local ox = hw + (isHD and 22 or 14)
              local rx, ry = floor(px + ox * ca - 8), floor(py - ox * sa - 7)
              if rx >= vx0 + 4 and rx <= vx1 - 28 and ry >= sy0 - 4 and ry <= sy1 - 6 then tLeft(rx, ry, lbl, fS, lc) end
              local lx, ly = floor(px - ox * ca - 8), floor(py + ox * sa - 7)
              if lx >= vx0 + 4 and lx <= vx1 - 28 and ly >= sy0 - 4 and ly <= sy1 - 6 then tLeft(lx, ly, lbl, fS, lc) end
            end
          end
        end
      end
    end

    -- Precomputed Curved Roll Arc (ZERO sin/cos calls inside loop!)
    local arcR = floor(vh * 0.43)
    if arcR > U.arcMax then arcR = U.arcMax end
    local pax = floor(cx + arcR * ARC_SIN[1] + 0.5)
    local pay = floor(cy - arcR * ARC_COS[1] + 0.5)
    for i = 2, 13 do
      local ax = floor(cx + arcR * ARC_SIN[i] + 0.5)
      local ay = floor(cy - arcR * ARC_COS[i] + 0.5)
      if ay >= vy0 + 2 and pay >= vy0 + 2 then drawLine(pax, pay, ax, ay, SOLID, KBDR) end
      pax, pay = ax, ay
    end
    local tkMul = isHD and 1.4 or 1.0
    for i = 1, 11 do
      local r2 = arcR + floor(TICK_LEN[i] * tkMul + 0.5)
      local ty2 = floor(cy - r2 * TICK_COS[i] + 0.5)
      if ty2 >= vy0 + 2 then
        drawLine(floor(cx + arcR * TICK_SIN[i] + 0.5), floor(cy - arcR * TICK_COS[i] + 0.5),
          floor(cx + r2 * TICK_SIN[i] + 0.5), ty2, SOLID, i == 6 and KA or KW)
      end
    end
    local topY0 = cy - arcR - 2
    local triS = isHD and 8 or 5
    if topY0 >= vy0 + triS + 2 then drawTri(cx, topY0, cx - triS, topY0 - triS - 1, cx + triS, topY0 - triS - 1, KW) end
    local clR = roll > 60 and 60 or (roll < -60 and -60 or roll)
    local rra = -clR * DEG2RAD
    local ptrIn = isHD and 16 or 11
    drawTri(
      floor(cx + (arcR - 1) * sin(rra) + 0.5), floor(cy - (arcR - 1) * cos(rra) + 0.5),
      floor(cx + (arcR - ptrIn) * sin(rra - 0.08) + 0.5), floor(cy - (arcR - ptrIn) * cos(rra - 0.08) + 0.5),
      floor(cx + (arcR - ptrIn) * sin(rra + 0.08) + 0.5), floor(cy - (arcR - ptrIn) * cos(rra + 0.08) + 0.5),
      KA)
  else
    drawFill(vx0, cy, vw, vy1 - cy + 1, KGND)
    drawThickLine(vx0, cy, vx1, cy, KW)
    tCenter(cx, cy - (isHD and 44 or 32), L.noAtt, fS, K5)
  end

  -- Fighter-HUD Aircraft Boresight (scaled cleanly across 480 & 800!)
  local bw, bh, bd, bg, bdot = U.borW, U.borH, U.borDrop, U.borGap, U.borDot
  local bh2 = floor(bh * 0.5)
  local bdot2 = floor(bdot * 0.5)
  drawFill(cx - bg - bw, cy - bh2, bw, bh, K0); drawFill(cx - bg - bh, cy - bh2, bh, bd, K0)
  drawFill(cx - bg - bw + 1, cy - bh2 + 1, bw - 2, bh - 2, KA2); drawFill(cx - bg - bh + 1, cy + bh2 - 1, bh - 2, bd - bh + 1, KA2)
  drawFill(cx + bg, cy - bh2, bw, bh, K0); drawFill(cx + bg, cy - bh2, bh, bd, K0)
  drawFill(cx + bg + 1, cy - bh2 + 1, bw - 2, bh - 2, KA2); drawFill(cx + bg + 1, cy + bh2 - 1, bh - 2, bd - bh + 1, KA2)
  drawFill(cx - bdot2, cy - bdot2, bdot, bdot, K0); drawFill(cx - bdot2 + 2, cy - bdot2 + 2, bdot - 4, bdot - 4, KA)

  drawRect(vx0, vy0, vw, vh, KBDR)
  drawCorners(vx0, vy0, vx1, vy1, U.cornerLen, KA)

  -- Inverted Axis Badges (PITCH & ROLL)
  local aw, ah, ap = U.axisW, U.axisH, U.axisPad
  drawFill(vx0 + ap, vy0 + ap, aw, ah, KA)
  tCenter(vx0 + ap + floor(aw * 0.5), vy0 + U.axisTxt, st.pitch, fB, K0)
  drawFill(vx1 - ap - aw, vy0 + ap, aw, ah, KA)
  tCenter(vx1 - ap - floor(aw * 0.5), vy0 + U.axisTxt, st.roll, fB, K0)

  -- QUAD/WING Pill
  S.addBtn(vx1 - U.qPillW - ap, vy1 - U.qPillH - 4, U.qPillW, U.qPillH, S.quadMode and L.pillQuad or L.pillWing, false, true, S.cbQuad)

  -- Home Distance + Bearing Pill
  local hBoxW, hBoxH = U.hBoxW, U.hBoxH
  local hBoxX, hBoxY = cx - floor(hBoxW * 0.5), vy1 - hBoxH - 3
  drawFill(hBoxX, hBoxY, hBoxW, hBoxH, K0)
  drawRect(hBoxX, hBoxY, hBoxW, hBoxH, S.HLA and KA or K4)
  tCenter(cx, hBoxY + U.hBoxTxt, st.dist, fB, S.HLA and KW or K4)

  -- 2. LEFT PANEL: PACK, SCROLLING SPEED TAPE + GS/3D km/h, AMPS & mAh
  local pCy = panelY0 + floor(panelH * 0.5)
  drawFill(0, panelY0, vx0, panelH, K0)
  local mainVal = S.spd3dPrimary and S.SPD3D or S.SPD
  local tapeSpd = mainVal or 0
  local baseTick = floor(tapeSpd / 10) * 10
  local spY, spH = pCy - U.spOff, U.spH
  local spTipY = spY + floor(spH * 0.5)
  local spScale = isHD and 3.0 or 2.0
  local tLen = isHD and 12 or 8
  local tMinY, tMaxY = panelY0 + U.topCardH + 6, panelY1 - U.botYOff - 6
  for tv = baseTick - 40, baseTick + 40, 10 do
    if tv >= 0 then
      local ty = floor(spTipY - (tv - tapeSpd) * spScale + 0.5)
      if ty >= tMinY and ty <= tMaxY then
        drawLine(sideW - tLen, ty, sideW - 1, ty, SOLID, (tv % 20 == 0) and KA2 or K3)
      end
    end
  end

  local tcH = U.topCardH
  drawFill(3, panelY0 + 2, sideW - 7, tcH, K1)
  drawLine(3, panelY0 + tcH + 2, sideW - 5, panelY0 + tcH + 2, SOLID, KBDR)
  tCenter(floor(sideW * 0.5), panelY0 + U.topLblY, L.packLbl, fS, K5)
  tCenter(floor(sideW * 0.5), panelY0 + U.topValY, st.vlt, fB, KW)

  -- Inverted Speed Chevron (tap to swap GS <-> 3D!)
  local triW = isHD and 14 or 10
  drawFill(2, spY, sideW - triW - 2, spH, KA)
  drawTri(sideW - triW, spY + U.spTriM, sideW - triW, spY + spH - U.spTriM, sideW, spTipY, KA)
  local spCx = floor((sideW - triW) * 0.5) + 1
  tCenter(spCx, spY + U.spValY, S.spd3dPrimary and st.spd3d or st.spd, fM, K0)
  tCenter(spCx, spY + U.spLblY, S.spd3dPrimary and "3D km/h" or L.gsLbl, fPill, K0)

  local s3Y, s3H = spY + spH + U.s3Gap, U.s3H
  drawFill(3, s3Y, sideW - triW - 3, s3H, K1)
  drawRect(3, s3Y, sideW - triW - 3, s3H, KA)
  tCenter(spCx, s3Y + U.s3ValY, S.spd3dPrimary and st.spd or st.spd3d, fB, KW)
  tCenter(spCx, s3Y + U.s3LblY, S.spd3dPrimary and L.gsLbl or "3D km/h", fS, KA2)
  S.addArea(2, spY, sideW - 4, spH + s3H + U.s3Gap, S.cbSwapSpd)

  -- Current & Consumed mAh (bottom left)
  local bLY = vy1 - U.botYOff
  drawLine(3, bLY - 4, sideW - 5, bLY - 4, SOLID, KBDR)
  tCenter(floor(sideW * 0.5), bLY, st.amp, fPill, KW)
  tCenter(floor(sideW * 0.5), bLY + U.botSubY + 1, st.cap, fPill, KA2)

  -- 3. RIGHT PANEL: SATS, SCROLLING ALT TAPE + ALT m, TX/VTX mW, VSPD CHEVRONS
  local rx0 = vx1 + 1
  local rPanelW = W - rx0 - U.vspdOff
  local rCx = rx0 + floor(rPanelW * 0.5) + 2
  drawFill(rx0, panelY0, W - rx0, panelH, K0)

  local altY, altH = spY, spH
  local altTipY = altY + floor(altH * 0.5)
  local curAlt = S.DALT or 0
  local baseAlt = floor(curAlt / 20) * 20
  local altScale = isHD and 1.8 or 1.2
  for av = baseAlt - 80, baseAlt + 80, 20 do
    local ay = floor(altTipY - (av - curAlt) * altScale + 0.5)
    if ay >= tMinY and ay <= tMaxY then
      drawLine(rx0, ay, rx0 + tLen - 1, ay, SOLID, (av % 40 == 0) and KA2 or K3)
    end
  end

  drawFill(rx0 + 4, panelY0 + 2, rPanelW - 5, tcH, K1)
  drawLine(rx0 + 4, panelY0 + tcH + 2, rx0 + rPanelW - 1, panelY0 + tcH + 2, SOLID, KBDR)
  tCenter(rCx, panelY0 + U.topLblY, "SATS", fS, K5)
  tCenter(rCx, panelY0 + U.topValY, st.sats, fB, KW)

  -- Inverted Altitude Chevron ("ALT m" / "ALT km")
  drawFill(rx0 + triW, altY, rPanelW - triW - 1, altH, KA)
  drawTri(rx0 + triW, altY + U.spTriM, rx0 + triW, altY + altH - U.spTriM, rx0, altTipY, KA)
  local altCx = rx0 + triW + floor((rPanelW - triW - 1) * 0.5)
  tCenter(altCx, altY + U.spValY, st.alt, fM, K0)
  tCenter(altCx, altY + U.spLblY, st.altU == "km" and "ALT km" or "ALT m", fPill, K0)

  -- Symmetrical TX / VTX Power Card right below ALT (tap to cycle VTX preset if no sensor)
  drawFill(rx0 + 4, s3Y, rPanelW - 5, s3H, K1)
  drawRect(rx0 + 4, s3Y, rPanelW - 5, s3H, KBDR)
  tCenter(rCx + 1, s3Y + U.s3ValY + (isHD and 3 or 1), st.txLbl, fPill, KW)
  tCenter(rCx + 1, s3Y + U.s3LblY + (isHD and -3 or -1), "VTX " .. st.vtx, fPill, KA2)
  S.addArea(rx0 + 4, s3Y, rPanelW - 5, s3H, S.cycleVtxPreset)

  local bRY = vy1 - U.botYOff
  drawLine(rx0 + 4, bRY - 4, rx0 + rPanelW - 1, bRY - 4, SOLID, KBDR)
  tCenter(rCx, bRY, L.vspdLbl, fS, K5)
  tCenter(rCx, bRY + U.botSubY, st.vspd, fB, KW)

  -- VSpd Chevrons
  local vx, vMid = W - floor(U.vspdOff * 0.5), pCy
  local cw = isHD and 6 or 4
  drawLine(W - U.vspdOff + 1, vMid, W - 1, vMid, SOLID, KA)
  if S.VSPD and abs(S.VSPD) >= 0.2 then
    local mag = abs(S.VSPD)
    local len = floor((mag >= 10 and 1 or sqrt(mag / 10)) * floor(panelH * 0.44) + 0.5)
    local sg = S.VSPD > 0 and -1 or 1
    local k = U.vspdStep - 2
    while k <= len do
      local y = vMid + sg * k
      if sg < 0 then
        drawTri(vx, y - 3, vx - cw, y + 2, vx + cw, y + 2, KA)
      else
        drawLine(vx - cw, y - 2, vx, y + 2, SOLID, KA2)
        drawLine(vx + cw, y - 2, vx, y + 2, SOLID, KA2)
      end
      k = k + U.vspdStep
    end
  end
end

-- ---------------------------------------------------------------------- PAGE 3: QR / 30s
local function drawRecovr(S, topY, bottomY)
  local W, U = S.W, S.U
  local scale = U.qrScale
  local quiet = U.qrQuiet
  local qrTotal = 29 * scale + quiet * 2
  local qrX, qrY = W - qrTotal - U.qrPad, topY + U.qrTop
  local leftX, leftW = U.qrPad, qrX - U.qrPad * 2
  local isHD = (U.id == "800")
  local fS, fB = U.fSml, U.fBld
  local fHdr = isHD and MIDSIZE or SMLSIZE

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
    drawCorners(qrX - 3, qrY - 3, qrX + qrTotal + 2, qrY + qrTotal + 2, U.cornerLen, KA)
    local capY = qrY + qrTotal + U.qrCapOff
    if capY + (isHD and 16 or 12) <= bottomY then
      tCenter(qrX + floor(qrTotal * 0.5), capY,
        qrBusy and L.qrUpd or
        (S.selOff == 0 and (S.live and L.qrLive or L.qrLast)
          or fmt(L.qrAgo, S.selOff)), fHdr, KA)
    end
  elseif pt and not wantQr then
    -- LIVE mode: save CPU! Quietly record 30s rolling GPS ring & offer on-demand QR button
    drawFill(qrX, qrY, qrTotal, qrTotal, K1)
    drawCorners(qrX, qrY, qrX + qrTotal - 1, qrY + qrTotal - 1, U.cornerLen, KA)
    local qCx = qrX + floor(qrTotal * 0.5)
    drawFill(qrX + U.ramHdrPad, qrY + U.ramHdrTop, qrTotal - U.ramHdrPad * 2, U.ramHdrH, KA)
    tCenter(qCx, qrY + U.ramHdrTop + U.ramHdrTxt, L.ringAct, fHdr, K0)
    tCenter(qCx, qrY + U.ramCntY, fmt("%d / %ds", S.rCount, RING_SEC), U.ramCntF, KW)
    tCenter(qCx, qrY + U.ramL1Y, L.ramInfo, fHdr, KA2)
    tCenter(qCx, qrY + U.ramL2Y, L.sdInfo, fS, KW)
    tCenter(qCx, qrY + U.ramL3Y, L.lossInfo, fS, K4)
    S.addBtn(qrX + U.ramBtnPad, qrY + qrTotal - U.ramBtnBot, qrTotal - U.ramBtnPad * 2, U.ramBtnH, L.btnGenQr, true, true, S.cbGenQr)
  else
    drawFill(qrX, qrY, qrTotal, qrTotal, K1)
    drawCorners(qrX, qrY, qrX + qrTotal - 1, qrY + qrTotal - 1, U.cornerLen, KBDR)
    local qCx, qCy = qrX + floor(qrTotal * 0.5), qrY + floor(qrTotal * 0.5)
    if qrBusy then
      tCenter(qCx, qCy - 10, L.qrBuild, fB, KA)
    else
      tCenter(qCx, qCy - (isHD and 24 or 18), L.noFix, fB, KA)
      tCenter(qCx, qCy + (isHD and 14 or 10), S.live and L.waitSat or L.waitTel, fS, K5)
    end
  end

  local hdrY, hdrH = topY + U.qrTop, U.p3HdrH
  if pt then
    local isLast = (S.selOff == 0)
    drawFill(leftX, hdrY, leftW, hdrH, isLast and KA or K2)
    if not isLast then drawRect(leftX, hdrY, leftW, hdrH, KA) end
    local fg = isLast and K0 or KW
    local lbl = isLast and (S.live and L.lastLive or L.lastZero) or fmt("-%ds (#%d/%d)", S.selOff, S.selOff + 1, S.rCount)
    tLeft(leftX + (isHD and 10 or 6), hdrY + U.p3HdrTxt, lbl, fHdr, fg)
    tRight(leftX + leftW - (isHD and 10 or 6), hdrY + U.p3HdrTxt, pt.hms, fHdr, fg)
  else
    drawRect(leftX, hdrY, leftW, hdrH, KBDR)
    tCenter(leftX + floor(leftW * 0.5), hdrY + U.p3HdrTxt, L.ringEmpty, fHdr, K5)
  end

  local cY = hdrY + hdrH + U.p3CoordGap
  tLeft(leftX + 2, cY + (isHD and 5 or 3), "LAT", fS, K5)
  tRight(leftX + leftW - 2, cY, pt and S.p3Lat or "--", fB, KW)
  drawLine(leftX, cY + U.p3Div1, leftX + leftW, cY + U.p3Div1, DOTTED, K3)
  tLeft(leftX + 2, cY + U.p3LonOff, "LON", fS, K5)
  tRight(leftX + leftW - 2, cY + U.p3LonOff - (isHD and 5 or 3), pt and S.p3Lon or "--", fB, KW)
  drawLine(leftX, cY + U.p3Div2, leftX + leftW, cY + U.p3Div2, SOLID, K3)

  local gY, halfW = cY + U.p3GridGap, floor(leftW * 0.5)
  tLeft(leftX + 2, gY, L.distHome, fS, K5)
  tLeft(leftX + 2, gY + U.p3ValOff, pt and S.p3Dist or "--", fHdr, KW)
  tLeft(leftX + halfW + 4, gY, L.altRel, fS, K5)
  tLeft(leftX + halfW + 4, gY + U.p3ValOff, pt and S.p3Alt or "--", fHdr, KW)

  tLeft(leftX + 2, gY + U.p3Row2, L.gpsSpd, fS, K5)
  tLeft(leftX + 2, gY + U.p3Row2 + U.p3ValOff, pt and S.p3Gps or "--", fHdr, KW)
  tLeft(leftX + halfW + 4, gY + U.p3Row2, L.lnkPack, fS, K5)
  tLeft(leftX + halfW + 4, gY + U.p3Row2 + U.p3ValOff, pt and S.p3Lnk or "--", fHdr, KW)

  local scrubH, btnH = U.p3ScrubH, U.p3BtnH
  local scrubY = bottomY - scrubH - U.p3ScrubPad
  local btnY = scrubY - btnH - U.p3BtnGap
  local bGap = isHD and 8 or 4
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
    local ix, iw = leftX + (isHD and 6 or 4), leftW - (isHD and 12 or 8)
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
    tCenter(leftX + floor(leftW * 0.5), scrubY + floor((scrubH - (isHD and 16 or 13)) * 0.5), L.scrubHint, fS, K4)
  end
end

-- ---------------------------------------------------------------------- Chrome & RTH Pop-Up
local function drawTopBar(S, t)
  local W, st, U = S.W, S.str, S.U
  local barH = U.topH
  local isHD = (U.id == "800")
  local fTop = U.fTop
  drawFill(0, 0, W, barH, K0)
  drawLine(0, barH - 1, W, barH - 1, SOLID, KBDR)

  local inv, stTxt
  if S.live then inv, stTxt = false, st.lq
  elseif S.seen then inv, stTxt = true, L.lost .. fage((t - S.tLive) / 100)
  elseif S.saved then inv, stTxt = true, L.saved .. S.saved
  else inv, stTxt = false, L.noData end

  local lqX = isHD and 10 or 6
  drawFill(lqX, U.pillY, U.lqW, U.pillH, inv and KA or K1)
  drawRect(lqX, U.pillY, U.lqW, U.pillH, KA)
  if S.live then drawFCir(lqX + (isHD and 16 or 10), floor(barH * 0.5) - 1, isHD and 5 or 3, KA) end
  tCenter(lqX + floor(U.lqW * 0.5) + (isHD and 6 or 3), U.topTxtY, stTxt, fTop, inv and K0 or KW)

  tLeft(U.ringX, U.topTxtY, st.ring, fTop, K5)

  -- Tappable AG02 Gimbal Color Pill (GOLD / RED / BLK / BLUE / GRN / PURP / ORG)
  local thX, thW = U.thX, U.thW
  drawFill(thX, U.pillY, thW, U.pillH, KAD)
  drawRect(thX, U.pillY, thW, U.pillH, KA)
  tCenter(thX + floor(thW * 0.5), U.topTxtY, S.themeShort, fTop, KA)
  S.addArea(thX, 0, thW, barH, S.cbTheme)

  tCenter(U.clkX, U.topTxtY, S.sClk, fTop, KW)

  local fmW = U.fmW
  local fmX = W - fmW - (isHD and 10 or 6)
  local fmTxt = S.sFM or "--"
  local fmInv = false
  if S.rthActive then fmInv = (floor(t / 35) % 2) == 0; fmTxt = L.rthAct
  elseif S.sFM == "!FS!" then fmInv = true end
  drawFill(fmX, U.pillY, fmW, U.pillH, fmInv and KA or K1)
  drawRect(fmX, U.pillY, fmW, U.pillH, KA)
  tCenter(fmX + floor(fmW * 0.5), U.topTxtY, fmTxt, fTop, fmInv and K0 or KW)
  if S.rthActive then S.addArea(fmX, 0, fmW, barH, S.cbRthPop) end
end

local function drawBottomTabs(S, isFull)
  local W, H, U = S.W, S.H, S.U
  local tabH = U.tabH
  local tabY = H - tabH
  drawFill(0, tabY, W, tabH, K0)
  drawLine(0, tabY, W, tabY, SOLID, KBDR)
  if not isFull then
    drawFill(6, tabY + 4, W - 12, tabH - 8, KAD)
    drawRect(6, tabY + 4, W - 12, tabH - 8, KA)
    tCenter(floor(W * 0.5), tabY + U.tabTxtY, L.fullHint, U.fTab, KA2)
    return
  end
  local tabW = floor(W / 3)
  for i = 1, 3 do
    local tx = (i - 1) * tabW
    local tw = (i == 3) and (W - tx) or tabW
    local act = (S.page == i)
    if act then drawFill(tx + 2, tabY + 3, tw - 4, tabH - 6, KA)
    elseif i > 1 then drawLine(tx, tabY + 6, tx, H - 6, SOLID, K3) end
    tCenter(tx + floor(tw * 0.5), tabY + U.tabTxtY, PAGE_LABELS[i], U.fTab, act and K0 or K5)
    S.addArea(tx, tabY, tw, tabH, S.cbPage[i])
  end
end

local function drawRthPopup(S, t)
  if not S.rthActive or t >= S.rthPopUntil then return end
  local W, H, st, U = S.W, S.H, S.str, S.U
  local isHD = (U.id == "800")
  local pw, ph = U.rthW, U.rthH
  local px, py = floor((W - pw) * 0.5), floor((H - ph) * 0.5) - (isHD and 8 or 4)
  local fS, fB = U.fSml, U.fBld

  drawFill(px - 4, py - 4, pw + 8, ph + 8, K0)
  drawFill(px, py, pw, ph, K1)
  drawRect(px, py, pw, ph, KA)
  drawRect(px + 1, py + 1, pw - 2, ph - 2, KA2)

  drawFill(px + 2, py + 2, pw - 4, U.rthTitleH, KA)
  drawHouse(px + (isHD and 36 or 24), py + floor(U.rthTitleH * 0.5) - 5, K0)
  tCenter(px + floor(pw * 0.5) + 8, py + floor((U.rthTitleH - (isHD and 30 or 16)) * 0.5), L.rthTitle, fB, K0)
  tCenter(px + floor(pw * 0.5), py + U.rthSubY, L.rthSub, isHD and MIDSIZE or SMLSIZE, KA2)

  local padM = isHD and 14 or 8
  local gapM = isHD and 8 or 4
  local mY, mW, mH = py + U.rthMetY, floor((pw - padM * 2 - gapM * 2) / 3), U.rthMetH
  local c1x, c2x, c3x = px + padM, px + padM + mW + gapM, px + padM + (mW + gapM) * 2
  local vOff = isHD and 30 or 17
  drawRect(c1x, mY, mW, mH, KBDR)
  tCenter(c1x + floor(mW * 0.5), mY + (isHD and 5 or 2), L.distHome, fS, K5)
  tCenter(c1x + floor(mW * 0.5), mY + vOff, st.dist, fB, KW)

  drawRect(c2x, mY, mW, mH, KBDR)
  tCenter(c2x + floor(mW * 0.5), mY + (isHD and 5 or 2), L.rthAlt, fS, K5)
  tCenter(c2x + floor(mW * 0.5), mY + vOff, st.alt .. st.altU, fB, KW)

  drawRect(c3x, mY, mW, mH, KBDR)
  tCenter(c3x + floor(mW * 0.5), mY + (isHD and 5 or 2), L.rthPack, fS, K5)
  tCenter(c3x + floor(mW * 0.5), mY + vOff, st.vlt, fB, KW)

  local rem = (S.rthPopUntil - t) / RTH_POP_T
  if rem < 0 then rem = 0 elseif rem > 1 then rem = 1 end
  local okW, okH = U.rthOkW, U.rthOkH
  local barX, barY = px + padM, py + ph - U.rthBarBot
  local barW = pw - okW - padM * 3
  local barH = isHD and 12 or 8
  drawRect(barX, barY + floor((okH - barH) * 0.5), barW, barH, KBDR)
  local fw = floor((barW - 2) * rem + 0.5)
  if fw > 0 then drawFill(barX + 1, barY + floor((okH - barH) * 0.5) + 1, fw, barH - 2, KA) end

  S.addBtn(px + pw - okW - padM, barY - 2, okW, okH, L.rthOk, true, true, S.cbRthOk)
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
        local swMin = floor(S.W * 0.115)
        if abs(dx) >= swMin and abs(dx) > abs(dy) * 1.3 then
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
  S.hasMag   = (opts.HasMag or 0) ~= 0
  S.pitchDir = ((opts.PitchInv or 0) ~= 0) and 1 or -1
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
  S.U = pickProfile(S.W, S.H)
  if isFull then handleInput(S, event, touchState) end

  drawFill(0, 0, S.W, S.H, K0)
  S.nAreas = 0

  drawTopBar(S, t)
  local topY, bottomY = S.U.topH, S.H - S.U.tabH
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
