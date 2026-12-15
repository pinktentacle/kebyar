-- the opening: a gangsa's bronze keys wait in the dark; everyone strikes
-- at once, the kebyar flares up from the keys and throws the title up,
-- where it shimmers as the paired keys beat; two players spin a kotekan up
-- the keys, each stroke nodding a letter, and an angsel stops it all dead.
-- Silent; any key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "kebyar"
local SC = 3
local TY = 3                    -- the title's ascender line
local KY = 42                   -- the keys' top edge
local BYAR = 0.35               -- everyone strikes at once
local FLY = 0.38
local K0, KSTEP = 1.35, 0.1     -- the kotekan
local ANGSEL = 2.05
local SUB0 = 2.3
-- the kotekan's strokes: the key, and who plays it (1 polos, 2 sangsih),
-- interlocking as they climb, one stroke for each letter of the title
local KOT = { { 4, 1 }, { 6, 2 }, { 5, 1 }, { 7, 2 }, { 6, 1 }, { 8, 2 } }

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

-- the same burst every time
local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

local cells, x0, keys, hands
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  x0 = math.floor(64 - Title.cells(WORD) * SC / 2)
  -- ten keys, shorter as they go up
  keys = {}
  local x = 11
  for i = 1, 10 do
    local w = 10 - (i - 1) // 3
    keys[i] = { x = x, w = w, cx = x + w / 2 }
    x = x + w + 2
  end
  -- each cell is thrown up from a key by the burst
  for n, c in ipairs(cells) do
    local k = keys[1 + math.floor(hash(n, 1) * 10)]
    c.sx = k.x + hash(n, 2) * k.w
    c.t = BYAR + hash(n, 3) * 0.12
  end
  -- each player's strokes, and the angsel on the last key they struck
  hands = { {}, {} }
  for j, s in ipairs(KOT) do
    local h = hands[s[2]]
    h[#h + 1] = { t = K0 + (j - 1) * KSTEP, k = s[1] }
  end
  for _, h in ipairs(hands) do h[#h + 1] = { t = ANGSEL, k = h[#h].k } end
end

-- how lit a key is (0-1): the burst and its shimmer, the kotekan's
-- strokes, then the angsel, damped dead
local function key_light(i, t)
  if t >= ANGSEL then return math.exp(-(t - ANGSEL) / 0.07) end
  local l = 0
  local a = t - BYAR
  if a >= 0 then
    l = math.exp(-a / 0.12) + 0.45 * math.exp(-a / 0.7) * (0.5 + 0.5 * math.cos(a * 25 + i * 1.3))
  end
  for j, s in ipairs(KOT) do
    local b = t - (K0 + (j - 1) * KSTEP)
    if s[1] == i and b >= 0 then l = math.max(l, math.exp(-b / 0.12)) end
  end
  return math.min(1, l)
end

-- a letter nods when its kotekan stroke falls, and all jolt on the angsel
local function nod(i, t)
  local a = t - (K0 + (i - 1) * KSTEP)
  local dy = 0
  if a >= 0 and a < 0.06 then dy = -2 elseif a >= 0.06 and a < 0.12 then dy = -1 end
  if t >= ANGSEL and t < ANGSEL + 0.06 then dy = 1 end
  return dy
end

-- a player's mallet: over the key it strikes next, raised between strokes,
-- left down on the key after the angsel to damp it
local function mallet(h, t, l)
  local u0 = (t - h[1].t + 0.3) / 0.3
  if u0 < 0 then return end
  local x, lift = keys[h[#h].k].cx, 0
  if t < h[1].t then
    -- coming down onto its first key
    x, lift = keys[h[1].k].cx, 5 * (1 - u0 * u0)
  elseif t < h[#h].t then
    for j = 1, #h - 1 do
      if t < h[j + 1].t then
        local u = (t - h[j].t) / (h[j + 1].t - h[j].t)
        x = keys[h[j].k].cx + (keys[h[j + 1].k].cx - keys[h[j].k].cx) * ease(u)
        lift = 5 * math.sin(math.pi * u)
        break
      end
    end
  end
  local mx, my = math.floor(x + 0.5), KY - 2 - math.floor(lift + 0.5)
  screen.level(lv(l * math.min(1, u0 * 3)))
  screen.rect(mx - 2, my, 4, 2)
  screen.fill()
  screen.move(mx + 1, my)
  screen.line(mx + 4, my - 4)
  screen.stroke()
end

function S.draw(t)
  layout()
  screen.clear()
  screen.aa(0)
  screen.line_width(1)
  local fade = 1
  if t > S.DUR - 0.4 then fade = util.clamp((S.DUR - t) / 0.4, 0, 1) end
  local open = util.clamp(t / 0.25, 0, 1) * fade
  -- the frame: end posts, the rail the keys lie on, the carved case
  screen.level(lv(3 * open))
  screen.rect(8, KY - 2, 2, 11)
  screen.rect(118, KY - 2, 2, 11)
  screen.rect(10, KY + 3, 108, 1)
  screen.rect(10, KY + 9, 108, 1)
  screen.fill()
  screen.level(lv(2 * open))
  for x = 12, 115, 4 do
    screen.rect(x, KY + 5, 1, 1)
    screen.rect(x + 2, KY + 7, 1, 1)
  end
  screen.fill()
  -- the keys
  for i, k in ipairs(keys) do
    local l = key_light(i, t)
    screen.level(lv((4 + 11 * l) * open))
    screen.rect(k.x, KY, k.w, 3)
    screen.fill()
    screen.level(lv((7 + 8 * l) * open))
    screen.rect(k.x + 1, KY, k.w - 2, 1)
    screen.fill()
  end
  -- the kebyar flaring up from every key
  local a = t - BYAR
  if a >= 0 and a < 0.22 then
    screen.level(lv(9 * (1 - a / 0.22) * fade))
    for _, k in ipairs(keys) do
      screen.move(k.cx, KY - 2 - a * 40)
      screen.line(k.cx, KY - 2 - a * 140)
    end
    screen.stroke()
  end
  -- the two players' mallets
  for _, h in ipairs(hands) do mallet(h, t, 11 * fade) end
  -- the title: thrown up by the burst, then shimmering until the angsel
  for n, c in ipairs(cells) do
    local b = t - c.t
    if b >= 0 then
      local tx, ty = x0 + c[1], TY + c[2] + nod(c[3], t)
      if b < FLY then
        local e = ease(b / FLY)
        local x = c.sx + (tx - c.sx) * e
        local y = (KY - 1) + (ty - KY + 1) * e - math.sin(e * math.pi) * 8
        local sz = math.max(1, math.floor(SC * e + 0.5))
        screen.level(lv(15 * fade))
        screen.rect(math.floor(x + 0.5), math.floor(y + 0.5), sz, sz)
      else
        local l = 15
        if t < ANGSEL then
          l = 11 + 4 * math.exp(-(b - FLY) / 0.9) * math.cos((t - BYAR) * 19 - c[1] * 0.15)
        end
        screen.level(lv(l * fade))
        screen.rect(tx, ty, SC, SC)
      end
      screen.fill()
    end
  end
  -- the line under it
  if t > SUB0 then
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(util.clamp((t - SUB0) / 0.35, 0, 1) * 10 * fade))
    screen.move(64, 63)
    screen.text_center("everyone strikes at once")
  end
end

-- the grid: the keys as columns over the melody's rows, lit as they are
-- struck, dim again after the angsel
function S.grid(g, t, cols, rows)
  local fade = util.clamp(S.DUR - t, 0, 1)
  for x = 1, cols do
    -- ten keys in the middle of sixteen columns, eight of them on eight
    local i = cols < 16 and x + 1 or x - 3
    if i >= 1 and i <= 10 then
      local l = lv((1 + 7 * key_light(i, t)) * fade)
      for y = 1, 5 * (rows // 8) do g:led(x, y, l) end
    end
  end
end

return S
