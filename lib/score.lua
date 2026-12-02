-- score: how a gong kebyar turns a few tones into a whole texture.
--
-- The pokok, the core melody, is a tone a beat on the calung. Everything
-- else is worked out from it, as Balinese musicians do: the jegogan takes
-- every other tone, the ugal leads with a passing note between them, the
-- gangsa and the reyong spin kotekan, figures split between two players
-- (polos and sangsih) that each play only half the notes, and the gongs
-- mark the cycle. A tone sounds at the END of its beat: the gong falls on
-- the last beat of a gongan, which is also the first of the next.
--
-- The kotekan follow the classic shapes: norot (the tone and the key above
-- it, in turn, landing early on each new tone), kotekan telu (three keys,
-- the middle one shared), kotekan empat (four keys, polos below and sangsih
-- above, the outer pair struck together) and nyog cag (one running line,
-- the players taking every other note). Positions are counted 1..n inside
-- a unit; the last one is the goal, struck on the beat.

local P = include("lib/pelog")

local S = {}

-- numbers that repeat: the same seed plays the same figure every time round
function S.rng(seed)
  local x = math.floor(seed) % 2147483647
  if x <= 0 then x = x + 2147483646 end
  return function(n)
    x = (x * 16807) % 2147483647
    local r = (x - 1) / 2147483646
    if n then return 1 + math.floor(r * n) end
    return r
  end
end

local function choose(r, w)
  local sum = 0
  for i = 1, #w do sum = sum + w[i] end
  local x = r() * sum
  for i = 1, #w do
    x = x - w[i]
    if x < 0 then return i end
  end
  return #w
end
S.choose = choose

-- the way from one tone to another round the circle of five: -2..2
local function circ(a, b)
  local d = (b - a) % 5
  if d > 2 then d = d - 5 end
  return d
end
S.circ = circ

-- melodies --------------------------------------------------------------

local STEP = { -2, -1, 0, 1, 2 }
local STEP_W = { 1, 6, 2, 6, 1 }

-- n tones after `from`, the last one `to`: mostly steps, no tone three
-- times running, and a step (not a leap) onto the goal when it can
local function walk(r, from, to, n)
  local best
  for _ = 1, 80 do
    local out, cur = {}, from
    for i = 1, n - 1 do
      cur = (cur + STEP[choose(r, STEP_W)]) % 5
      out[i] = cur
    end
    out[n] = to
    local d = circ(cur, to)
    local score = (d == 0 and 2) or (math.abs(d) == 2 and 1) or 0
    local seq = { from }
    for i = 1, n do seq[i + 1] = out[i] end
    for i = 3, #seq do
      if seq[i] == seq[i - 1] and seq[i - 1] == seq[i - 2] then score = score + 5 end
    end
    if not best or score < best.s then best = { s = score, out = out } end
    if score == 0 then break end
  end
  return best.out
end

-- the gong tone: dong and dang most often
local GONG_W = { 2, 4, 2, 1, 4 }

-- a pokok of len beats (8 or 16): phrases of four beats, each landing on a
-- goal tone; the last goal, on the gong, is where the cycle turns round
function S.melody(len, seed)
  local r = S.rng(seed)
  local q = len // 4
  local goals = {}
  goals[q] = choose(r, GONG_W) - 1
  for i = q - 1, 1, -1 do
    local d = ({ -2, -1, 1, 2, 3, -3 })[choose(r, { 2, 4, 4, 2, 1, 1 })]
    goals[i] = (goals[i + 1] + d) % 5
  end
  local tones, prev = {}, goals[q]
  for i = 1, q do
    local ph = walk(r, prev, goals[i], 4)
    for k = 1, 4 do tones[(i - 1) * 4 + k] = ph[k] end
    prev = goals[i]
  end
  -- a long gongan often states its opening twice and answers it otherwise
  if q == 4 and r() < 0.5 and math.abs(circ(tones[3], goals[3])) <= 1 then
    for k = 1, 3 do tones[8 + k] = tones[k] end
  end
  return tones
end

-- the same melody with one tone changed (never a phrase's goal), still
-- moving by steps
function S.vary(tones, seed)
  local r = S.rng(seed)
  local out = {}
  for i = 1, #tones do out[i] = tones[i] end
  local n = #tones
  for _ = 1, 30 do
    local i = r(n)
    if i % 4 ~= 0 then
      local a, b = out[(i - 2) % n + 1], out[i % n + 1]
      local c = (out[i] + ({ -1, 1, 2, -2 })[r(4)]) % 5
      if math.abs(circ(a, c)) <= 2 and math.abs(circ(c, b)) <= 2 and c ~= out[i] then
        out[i] = c
        return out, i
      end
    end
  end
  return out
end

-- the gongs ---------------------------------------------------------------

-- what marks beat b of a gongan of len beats (the kempli marks them all).
-- sparse: the gong and a klentong halfway, no kempur, for the long
-- melodies of the slow song and the gangsa's section
function S.colotomy(len, b, sparse)
  local g = { kempli = true }
  if b == len then g.gong = true end
  if sparse then
    if b == len // 2 then g.klentong = true end
  elseif len == 16 then
    if b == 4 or b == 8 or b == 12 then g.kempur = true end
    if b % 4 == 2 then g.klentong = true end
  elseif len == 8 then
    if b == 4 then g.kempur = true end
    if b == 2 or b == 6 then g.klentong = true end
  else
    if b == len // 2 then g.kempur = true end
  end
  return g
end

-- kotekan -----------------------------------------------------------------

-- the gangsa's degree for tone t: the nearest to the last one, mid-range
function S.goal(t, prev)
  return P.near(t, prev, 7, 13)
end

-- figures over eight positions ending on the goal (0), as steps from it;
-- false is a rest. Down onto the goal from the three keys above it, up
-- onto it from the three below, or round it when it stays.
local DESC = { 1, 0, 2, 1, 0, 2, 1, 0 }
local ASC = { -1, 0, -2, -1, 0, -2, -1, 0 }
local STAY = {
  { 1, 0, 0, false, 0, 2, 1, 0 },
  { false, 0, 0, false, 0, 2, 1, 0 },
}

-- kotekan telu ("telu") or empat ("empat"): polos and sangsih, each a
-- table of degrees by position (nil: that player rests)
function S.kotekan(style, pg, g, alt)
  local pat, low
  if g > pg then
    pat, low = ASC, g - 2
  elseif g == pg then
    pat, low = STAY[alt and 2 or 1], g
  else
    pat, low = DESC, g
  end
  -- keep the four keys on the instrument
  if pat ~= ASC and low + 3 > 15 then pat, low = ASC, g - 2 end
  if pat == ASC and low < 6 then pat, low = DESC, g end
  local polos, sangsih = {}, {}
  for i = 1, 8 do
    local v = pat[i]
    if v then
      local c = g + v
      local r = c - low
      if style == "empat" then
        -- polos the lower two, sangsih the upper two; the lowest key and the
        -- fourth (a kempyung) struck together
        if r == 0 then
          polos[i], sangsih[i] = c, c + 3
        elseif r == 1 then
          polos[i] = c
        else
          sangsih[i] = c
        end
      else
        -- polos the lower two, sangsih the upper two, the middle one shared
        if r == 0 then
          polos[i] = c
        elseif r == 1 then
          polos[i], sangsih[i] = c, c
        else
          sangsih[i] = c
        end
      end
    end
  end
  return polos, sangsih
end

-- nyog cag: one line of eight notes running from near pg to g, polos on
-- the even positions, sangsih on the odd ones
function S.nyogcag(pg, g, seed)
  local r = S.rng(seed)
  local line
  for try = 1, 160 do
    local l, cur = {}, pg
    local dir = (g > pg and 1) or (g < pg and -1) or (r() < 0.5 and 1 or -1)
    for i = 1, 7 do
      if r() < 0.18 then dir = -dir end
      local n = cur + ((r() < 0.05) and 2 * dir or dir)
      if n < 6 or n > 15 then
        dir = -dir
        n = cur + dir
      end
      cur = n
      l[i] = cur
    end
    local d = math.abs(g - cur)
    if d == 1 or (d == 2 and try > 80) then
      l[8] = g
      line = l
      break
    end
  end
  if not line then
    line = {}
    for i = 1, 8 do line[i] = math.floor(pg + (g - pg) * i / 8 + 0.5) end
  end
  local polos, sangsih = {}, {}
  for i = 1, 8 do
    if i % 2 == 0 then polos[i] = line[i] else sangsih[i] = line[i] end
  end
  return polos, sangsih
end

-- norot: four positions ending on g after pg. On a held tone, the key
-- above and the tone in turn; on a new one, the new tone at once, twice,
-- the key above, the tone.
function S.norot(pg, g, top)
  local up = (g + 1 <= (top or 15)) and 1 or -1
  local polos, sangsih = {}, {}
  if g == pg then
    sangsih[1], polos[2], sangsih[3], polos[4] = g + up, g, g + up, g
  else
    polos[1], polos[2], sangsih[3], polos[4] = g, g, g + up, g
  end
  return polos, sangsih
end

-- norot over an eight-position unit: the old tone held, then the move
function S.norot8(pg, g)
  local p1, s1 = S.norot(pg, pg)
  local p2, s2 = S.norot(pg, g)
  local polos, sangsih = {}, {}
  for i = 1, 4 do
    polos[i], sangsih[i] = p1[i], s1[i]
    polos[i + 4], sangsih[i + 4] = p2[i], s2[i]
  end
  return polos, sangsih
end

-- the reyong ---------------------------------------------------------------

function S.reyong_goal(t, prev)
  return P.near(t, prev, 8, 12)
end

-- reyong norot: the four players in two pairs an octave apart
function S.reyong_norot(pg, g)
  local p, s = S.norot(pg, g, 17)
  local out = {}
  for i = 1, 4 do
    local o = {}
    if p[i] then o[#o + 1], o[#o + 1] = p[i], p[i] + 5 end
    if s[i] then o[#o + 1], o[#o + 1] = s[i], s[i] + 5 end
    out[i] = o
  end
  return out
end

-- byong: all four players strike open, a kempyung in two octaves
function S.byong(t)
  local r = P.near(t, nil, 7, 10)
  return { r, r + 3, r + 5, r + 8 }
end

-- ocak-ocakan: open chords (B) and muted clashes (c), two beats long
S.OCAK = {
  { "B", false, "c", "c", false, "c", false, "c" },
  { "B", "c", false, "c", "c", false, "c", "c" },
}

-- the kendang -------------------------------------------------------------

-- two beats at four strokes a beat, the wadon (lower drum) and the lanang:
-- D dag, d de, k pek (the wadon); T tut, P pak, U dug (the lanang)
S.KENDANG = {
  slow = { w = "D-----k-", l = "----P---" },
  medium = { w = "D--d-D--", l = "--P-T--P" },
  fast = { w = "D-d-Dd-d", l = "-T-P--P-" },
  fill = { w = "D-D-DD-D", l = "-P-P--P-" },
  signal = { w = "-D-DD--D", l = "P-P--PP-" },
  ending = { w = "D---D-D-", l = "--P----P" },
}
S.STROKE = { D = 1, d = 2, k = 3, T = 4, P = 5, U = 6 }

-- the rincik, two beats: c closed, o open
S.CENG = {
  soft = "c--c--c-",
  medium = "c-cc-cc-",
  loud = "cc-cc-cc",
}

-- the ugal ----------------------------------------------------------------

-- the leader plays two notes a beat: a passing or neighbour tone, then the
-- pokok tone, in its own register
function S.ugal(t, prev, parity)
  local g = P.near(t, prev, 2, 9)
  local a
  if not prev or g == prev then
    a = g + (parity and 1 or -1)
  elseif g > prev then
    a = g - 1
  else
    a = g + 1
  end
  return a, g
end

-- angsel ------------------------------------------------------------------

-- the break: on the beat it lands, everyone strikes together (steps from
-- the goal, the last one the accent), then the music stops a beat or two
S.ANGSEL = {
  { 1, false, 1, 0 },
  { false, 1, 1, 0 },
  { 2, 1, false, 0 },
  { 1, 1, false, 0 },
}

-- kebyar ------------------------------------------------------------------

-- a free-rhythm flourish played by everyone in unison: n notes from near
-- degree a to degree b, quickening then broadening. Returns {dt, degree}.
function S.flourish(a, b, n, seed)
  local r = S.rng(seed)
  local line, cur = {}, a
  local dir = (b >= a) and 1 or -1
  for i = 1, n - 1 do
    if r() < 0.2 then dir = -dir end
    local nx = cur + dir
    if nx < 7 or nx > 14 then dir = -dir; nx = cur + dir end
    -- head for the goal in time
    local left = n - i
    if math.abs(b - nx) > left then nx = cur + ((b > cur) and 1 or -1) end
    cur = nx
    line[i] = cur
  end
  line[n] = b
  local out = {}
  for i = 1, n do
    local x = (i - 1) / math.max(1, n - 1)
    -- slow, fast in the middle, broadening at the end
    local dt = 0.07 + 0.11 * ((2 * x - 0.65) ^ 2)
    if r() < 0.15 and i > 2 and i < n - 1 then dt = dt * 0.55 end
    out[i] = { dt, line[i] }
  end
  return out
end

return S
