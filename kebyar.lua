-- kebyar
-- a Balinese gong kebyar
-- in a village pavilion
--
-- K3 kebyar! the piece begins
--   (playing: a burst)
-- K2 angsel (a break)
-- E1 section E2 tempo
-- E3 soft / loud
-- K1+K2 new melody
-- K1+K3 begin softly / end
-- K1+E1 page
--
-- the melody page: E2 beat,
-- E3 tone, K2 new, K3 vary,
-- K1+K3 angsel here
-- K1+E2 eight or sixteen beats
--
-- grid: the melody, angsels,
-- sections, styles, play
-- midi: lead the melody

engine.name = "Kebyar"

local P = include("lib/pelog")
local S = include("lib/score")
local L = include("lib/layout")
local Splash = include("lib/splash")
local splash_t0 = nil      -- the opening plays until splash_t0 + Splash.DUR, or a key
local splash_grid = true   -- the grid shows the opening, and redraws once as it ends

local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil; return true end
  return false
end

local g = grid.connect()
-- the grid's keys across and down: 8 x 8, 16 x 8 or 16 x 16
local function grid_size()
  local c, r = g.cols or 0, g.rows or 0
  return c > 0 and math.min(c, 16) or 16, r > 0 and math.min(r, 16) or 8
end
local m_in, m_out

-- ------------------------------------------------------------------------
-- the sections of a piece. Their tempos are a Balinese gamelan's, measured
-- from a recording (a beat is a tone of the melody, four gangsa notes)

local SECTIONS = {
  { name = "gilak", len = 8, tempo = 180, dyn = 0.88, feel = "fast",
    about = "eight beats, bold" },
  { name = "pengawak", len = 16, tempo = 45, dyn = 0.4, feel = "slow",
    about = "sixteen beats, stately", suling = true, sparse = true },
  { name = "pengecet", len = 16, tempo = 112, dyn = 0.74, feel = "medium",
    about = "sixteen beats, lively" },
  { name = "gegenderan", len = 16, tempo = 103, dyn = 0.66, feel = "medium",
    about = "sixteen beats, the gangsa's", sparse = true, ceng = 0.5, kendang = 0.6 },
}

-- the piece kebyar plays unless someone else leads: the form of a kebyar
-- piece as one Balinese gamelan plays it (a long kebyar opening, a gangsa
-- section, a slow interlude, a fast bold ostinato, a slow song, a long
-- lively close), with the script's own melodies. Each part: the section,
-- how many gongs, how it comes in, the gongs that bring an angsel, and how
-- the kendang moves the tempo along.
local PIECE = {
  { sec = 4, gongan = 7, into = "opening", angsels = { 3, 6 } },
  { sec = 2, gongan = 1, into = "kebyar" },
  { sec = 1, gongan = 28, into = "kebyar", angsels = { 5, 11, 17, 23, 27 } },
  { sec = 2, gongan = 3, into = "kebyar" },
  { sec = 3, gongan = 17, into = "kebyar", angsels = { 4, 9, 13, 16 }, accel = 0.4, swell = true },
}
local LEADS = { "the piece", "autopilot", "you" }

local GANGSA = { "auto", "norot", "telu", "empat", "nyog" }
local GANGSA_NAME = { auto = "auto", norot = "norot", telu = "kotekan telu", empat = "kotekan empat", nyog = "nyog cag" }
local REYONG = { "auto", "norot", "kotekan", "ocak", "rest" }
local SULING = { "auto", "on", "off" }

-- each family's loudness at full strength, and where it sits
local AMP = {
  ugal = 0.05, pemade = 0.05, kantilan = 0.058, penyacah = 0.017, calung = 0.12,
  jegogan = 0.24, reyong = 0.09, gong = 0.42, lanang = 0.3, kempur = 0.38,
  klentong = 0.2, kempli = 0.12, kendang = 0.27, ceng = 1.05, suling = 0.042,
}
local FAM = { ugal = 1, pemade = 2, kantilan = 3, penyacah = 4, calung = 5, jegogan = 6 }

local function pan_x(x) return util.clamp((x - 64) / 64 * 0.85, -0.9, 0.9) end
local PAN = {
  pemade = { pan_x(31), pan_x(42) },
  kantilan = { pan_x(80), pan_x(90) },
  ugal = pan_x(61),
  calung = -0.35, penyacah = 0.3, jegogan = -0.2,
}

-- ------------------------------------------------------------------------
-- state

local sec = {}       -- the sections as played: their melodies and angsels
local cur = 1        -- the section playing
local want_sec       -- the one asked for, from the next gong
local want_melody    -- a new melody for the section, from the next gong

local mode = "rest"  -- rest, play
local tempo, dyn = 112, 0.7          -- as played now
local tempo_t, dyn_t = 112, 0.7      -- where the kendang is leading
local want_kebyar = false
local want_opening = false
local ending                          -- the beat count of the last gong
local autopilot_state = { cycles = 0, sections = 0, rest_until = nil }
local piece = { i = nil, g = 0 }      -- the part of the piece playing, its gongs so far

local function leader() return LEADS[params:get("leads")] end

local cond = {
  b = 1,          -- the beat to send next, in the gongan
  n = 1,          -- its count since the start
  T = 0,          -- when its window starts (the stroke is a beat later)
  per = 4,        -- gangsa notes a beat
  ang = {},       -- angsels by beat count: 1 short, 2 long
  win = nil,      -- the kotekan window being played
  gprev = nil,    -- the gangsa's last goal (a degree)
  rprev = nil,    -- the reyong's
  uprev = nil,    -- the ugal's
  sprev = nil,    -- the suling's
  pickup = false, -- the beat before the gong, after a kebyar
  solo = false,   -- the ugal alone (a soft beginning) until the gong
  lead = {},      -- tones a player gave by MIDI, by beat count
}
local conductor_clock

local LOOK = 0.15 -- a beat is sent this far ahead of its first note

local page = 1
local PAGES = { "gamelan", "tabuh", "kotekan" }
local k1 = false
local mel_cur = 1  -- the melody page's cursor
local kot_sel = 1  -- the kotekan page's row
local msg, msg_until
local dirty = true

local function say(s, dur)
  msg = s
  msg_until = util.time() + (dur or 1.6)
  dirty = true
end

-- ------------------------------------------------------------------------
-- what the screen shows of the music: strokes to light, at their times

local pending = {}  -- { t, kind, a, b }
local lit = {}      -- lit[kind][index] = time struck
local arms = {}     -- arms[kind][player] = { t, x, y } where the stroke fell

local function vis(t, kind, a, b)
  pending[#pending + 1] = { t, kind, a, b }
end

-- the strokes waiting for their moment, in time order. The conductor works
-- a beat ahead; the dispatcher sends each stroke when its time comes, on
-- the script's clock (it runs on the audio clock, so it keeps time even
-- when the page is in the background).
local queue = {}

local function sched(t, f)
  local i = #queue
  while i > 0 and queue[i].t > t do i = i - 1 end
  table.insert(queue, i + 1, { t = t, f = f })
end

local function dispatcher()
  while true do
    local e = queue[1]
    if not e then
      clock.sleep(0.004)
    else
      local w = e.t - util.time()
      if w > 0.0012 then
        clock.sleep(math.min(w - 0.0008, 0.02))
      else
        table.remove(queue, 1)
        e.f()
      end
    end
  end
end

local function base_hz()
  return params:get("pitch")
end

local function gain(d) return 0.22 + 0.78 * d ^ 1.2 end
local function gain_gong(d) return 0.5 + 0.5 * d end
local function gain_drum(d) return 0.4 + 0.6 * d end
local function gain_ceng(d) return 0.18 + 0.82 * d end

local function human(a)
  return a * (0.94 + 0.12 * math.random())
end

-- the instruments, each stroke placed in time and shown -------------------

local function bar(fam, d, amp, dur, pan, t)
  local fi, hz = FAM[fam], P.hz(d, base_hz())
  sched(t, function() engine.bar(fi, hz, amp, dur, pan, 0) end)
end

local function pemade(part, d, amp, dur, t)
  if d < 6 or d > 15 then return end
  bar("pemade", d, amp * AMP.pemade, dur, PAN.pemade[part], t)
  vis(t, "pemade", d - 5, part)
  bar("kantilan", d + 5, amp * AMP.kantilan, dur * 0.9, PAN.kantilan[part], t)
  vis(t, "kantilan", d - 5, part)
end

local function ugal(d, amp, dur, t)
  d = util.clamp(d, 1, 10)
  bar("ugal", d, amp * AMP.ugal, dur, PAN.ugal, t)
  vis(t, "ugal", d, 1)
end

local function calung(tone, amp, dur, t)
  bar("calung", 5 + tone, amp * AMP.calung, dur, PAN.calung, t)
  vis(t, "calung", tone + 1, 1)
end

local function penyacah(tone, amp, dur, t)
  bar("penyacah", 10 + tone, amp * AMP.penyacah, dur, PAN.penyacah, t)
end

local function jegogan(tone, amp, dur, t)
  bar("jegogan", tone, amp * AMP.jegogan, dur, PAN.jegogan, t)
  vis(t, "jegogan", tone + 1, 1)
end

local function pot(d, amp, dur, mute, t)
  if d < 7 or d > 18 then return end
  local p = L.reyong[d - 6]
  local hz, a, mu, pn = P.hz(d, base_hz()), amp * AMP.reyong, mute and 1 or 0, pan_x(p.x) * 0.8
  sched(t, function() engine.pot(hz, a, dur, mu, pn, 0) end)
  vis(t, "reyong", d - 6, mu)
end

local GONG_KIND = { gong = 1, lanang = 2, kempur = 3, klentong = 4, kempli = 5 }
local GONG_VIS = { gong = "wadon", lanang = "lanang", kempur = "kempur", klentong = "klentong" }

local function gong(kind, amp, t)
  local k, a = GONG_KIND[kind], amp * AMP[kind]
  sched(t, function() engine.gong(k, a, 0) end)
  vis(t, "gong", kind)
end

local function drum(ch, amp, t)
  local s = S.STROKE[ch]
  if not s then return end
  local a = amp * AMP.kendang
  sched(t, function() engine.drum(s, a, 0) end)
  vis(t, "kendang", s <= 3 and "wadon" or "lanang", s)
end

local function ceng(open, amp, t)
  local k, a = open and 2 or 1, amp * AMP.ceng
  sched(t, function() engine.ceng(k, a, 0) end)
  vis(t, "ceng", k)
end

local function suling(d, amp, t)
  if amp > 0 then
    local hz, a = P.hz(d, base_hz()), amp * AMP.suling
    sched(t, function() engine.suling(hz, a, 0) end)
  else
    sched(t, function() engine.suling(0, 0, 0) end)
  end
  vis(t, "suling", amp > 0 and d or nil)
end

-- MIDI out: the pokok, and the gong
local MIDI_TONE = { 60, 61, 63, 67, 68 }
local function midi_note(note, vel, t, dur)
  if not m_out or params:get("midi_out") < 2 then return end
  local ch = params:get("midi_ch")
  clock.run(function()
    local w = t - util.time()
    if w > 0 then clock.sleep(w) end
    m_out:note_on(note, vel, ch)
    clock.sleep(dur)
    m_out:note_off(note, 0, ch)
  end)
end

-- ------------------------------------------------------------------------
-- who plays how

local function auto_gangsa(per)
  if per == 8 then return tempo < 50 and "norot" or "telu" end
  if tempo < 94 then return "norot" end
  if tempo < 110 then return "telu" end
  if tempo < 160 then return "empat" end
  return "nyog"
end

local function gangsa_style(per)
  local s = GANGSA[params:get("gangsa")]
  if s == "auto" then return auto_gangsa(per) end
  return s
end

local function reyong_style(per)
  local s = REYONG[params:get("reyong")]
  if s ~= "auto" then return s end
  if dyn < 0.3 then return per == 8 and "norot" or "rest" end
  if dyn > 0.72 and tempo >= 100 then return "ocak" end
  if gangsa_style(per) == "norot" then return "kotekan" end
  return "norot"
end

local function suling_on(s)
  local v = SULING[params:get("suling")]
  if v == "auto" then return s.suling or tempo < 80 end
  return v == "on"
end

-- the angsels, by beat count
local function angsel_role(n)
  local A = cond.ang
  if A[n + 1] then return "signal" end
  if A[n] then return "hit", A[n] end
  if A[n - 1] then return "rest", A[n - 1] end
  if A[n - 2] == 2 then return "rest" end
  return nil
end

local function angsel_free(n)
  for k = n - 2, n + 3 do
    if cond.ang[k] then return false end
  end
  return true
end

-- ------------------------------------------------------------------------
-- a beat

-- the times of positions in this beat: k = 1..per, the last one the stroke
local function pos_time(T0, D, per, k)
  return T0 + k * D / per
end

-- the kotekan window this beat belongs to: two beats at four notes a beat,
-- one at eight
local function window(s, b, per)
  local len, pok = s.len, s.pokok
  local first = (per == 8) or (b % 2 == 1)
  if first or not cond.win then
    local gb = (per == 8) and b or math.min(b + 1, len)
    local tone = pok[gb]
    local pg = cond.gprev or S.goal(pok[len], nil)
    local gd = S.goal(tone, pg)
    local style = gangsa_style(per)
    local seed = s.seed + gb * 31
    local polos, sangsih
    if style == "norot" then
      polos, sangsih = S.norot8(pg, gd)
    elseif style == "nyog" then
      polos, sangsih = S.nyogcag(pg, gd, seed)
    else
      polos, sangsih = S.kotekan(style, pg, gd, gb % 4 == 0)
    end
    -- the reyong's register and figure for the same window
    local rpg = cond.rprev or S.reyong_goal(pok[len], nil)
    local rg = S.reyong_goal(tone, rpg)
    cond.win = { polos = polos, sangsih = sangsih, g = gd, pg = pg, style = style, rg = rg, rpg = rpg,
      tone = tone, seed = seed }
    cond.gprev, cond.rprev = gd, rg
  end
  local off = (per == 4 and b % 2 == 0) and 4 or 0
  return cond.win, off
end

-- how long each note of a part rings: until that player's next note
local function part_durs(part, sub)
  local d = {}
  for i = 1, 8 do
    if part[i] then
      local j = i + 1
      while j <= 8 and not part[j] do j = j + 1 end
      d[i] = (j - i) * sub * 1.05
    end
  end
  return d
end

local function play_beat(s, b, T0, D)
  local len, pok = s.len, s.pokok
  local n = cond.n
  local per = cond.per
  local sub = D / per
  local Tb = T0 + D
  local tone = pok[b]
  if cond.lead[n] then
    tone = cond.lead[n]
    pok[b] = tone
    cond.lead[n] = nil
  end
  local role, atype = angsel_role(n)
  local dy = dyn
  local ga, gg, gc = gain(dy), gain_gong(dy), gain_ceng(dy) * (s.ceng or 1)
  local gd = gain_drum(dy) * (s.kendang or 1)
  local final = ending and n >= ending
  local col = S.colotomy(len, b, s.sparse)
  -- after the ugal alone, everyone comes in on the gong
  if cond.solo and b == len then cond.pickup = true end
  local quiet = role == "rest" or cond.pickup or cond.solo

  -- the gongs and the kempli -------------------------------------------
  if not cond.solo or b == len then
    if col.gong then
      -- a long melody's gong is struck softly
      gong("gong", s.sparse and gg * 0.3 or gg, Tb)
      midi_note(36, 100, Tb, 1)
    end
    if col.kempur then gong("kempur", gg, Tb) end
    if col.klentong then gong("klentong", gg, Tb) end
    if not final then gong("kempli", gg * (b == len and 1 or 0.8), Tb) end
  end

  -- the pokok: calung, penyacah, jegogan -------------------------------
  if not cond.solo or b == len then
    if not (role == "rest" and atype == 2) then
      local ring = final and 5 or D * 0.95
      calung(tone, human(ga), ring, Tb)
      midi_note(MIDI_TONE[tone + 1], 90, Tb, D * 0.9)
      if not quiet then penyacah(tone, human(ga * 0.9), D * 0.48, T0 + D / 2) end
      penyacah(tone, human(ga), final and 5 or D * 0.5, Tb)
      local every = (per == 8) and 4 or 2
      if b % every == 0 or final then
        jegogan(tone, human(ga), final and 6 or D * every * 0.95, Tb)
      end
    end
  end

  -- the ugal leads ------------------------------------------------------
  if not quiet or cond.solo then
    local a, gu = S.ugal(tone, cond.uprev, b % 2 == 0)
    cond.uprev = gu
    if role == "hit" then
      -- (the angsel figure below plays it)
    else
      local amp = cond.solo and 1.1 or 1
      ugal(a, human(ga * 0.8 * amp), D * 0.6, T0 + D / 2)
      ugal(gu, human(ga * amp), final and 5 or D * 0.6, Tb)
      if per == 8 and b % 2 == 1 and math.random() < 0.4 then
        -- a grace note sliding up into the tone
        ugal(gu - 1, human(ga * 0.5), D * 0.1, Tb - D / 16)
      end
    end
  elseif cond.pickup then
    local gu = S.ugal(tone, cond.uprev, true)
    cond.uprev = gu
  end

  -- the gangsa ---------------------------------------------------------
  local w, off = window(s, b, per)
  if off == 0 then vis(T0, "win", w, per) end
  if role == "hit" then
    -- the angsel: all together, the last note the accent
    local fig = S.ANGSEL[(n % #S.ANGSEL) + 1]
    for k = 1, 4 do
      local v = fig[k]
      if v then
        local kk = (per == 8) and k * 2 or k
        local t = pos_time(T0, D, per, kk)
        local d = w.g + v
        local last = k == 4
        local a = human(ga * (last and 1.25 or 1))
        local dur = last and D * 0.7 or sub
        pemade(1, d, a, dur, t)
        pemade(2, last and math.min(d + 3, 15) or d, a, dur, t)
        ugal(d - 5, a, dur, t)
        if last then
          for _, pd in ipairs(S.byong(w.tone)) do pot(pd, human(ga), dur, false, t) end
          ceng(true, gc * 1.2, t)
          drum("D", gd * 1.2, t)
          drum("U", gd, t)
          vis(t, "dance", "angsel", (atype or 1) == 2 and 2.5 * D or 1.5 * D)
        else
          pot(S.reyong_goal(w.tone, nil) + v, human(ga * 0.8), sub, true, t)
          ceng(false, gc, t)
          drum("P", gd, t)
        end
      end
    end
  elseif cond.pickup then
    -- after a kebyar: only the stroke, everyone on the gong tone
    pemade(1, w.g, human(ga * 1.2), D, Tb)
    pemade(2, math.min(w.g + 3, 15), human(ga * 1.2), D, Tb)
    for _, pd in ipairs(S.byong(tone)) do pot(pd, human(ga), D * 0.8, false, Tb) end
    ceng(true, gc, Tb)
  elseif not quiet then
    local pd, sd = part_durs(w.polos, sub), part_durs(w.sangsih, sub)
    for k = 1, per do
      local i = off + k
      local t = pos_time(T0, D, per, k)
      local acc = (i == 8 and 1.15) or (i == 4 and 1.05) or 1
      local lastone = final and i == 8
      if w.polos[i] then pemade(1, w.polos[i], human(ga * acc), lastone and 5 or pd[i], t) end
      if w.sangsih[i] then pemade(2, w.sangsih[i], human(ga * acc), lastone and 5 or sd[i], t) end
    end
  end

  -- the reyong ---------------------------------------------------------
  if not quiet and role ~= "hit" then
    local rs = reyong_style(per)
    if rs == "norot" then
      -- the old tone held, then the move onto the new one
      local figs
      if per == 8 then
        figs = {}
        local a1 = S.reyong_norot(w.rpg, w.rpg)
        local a2 = S.reyong_norot(w.rpg, w.rg)
        for k = 1, 4 do figs[k], figs[k + 4] = a1[k], a2[k] end
      else
        figs = (off == 0) and S.reyong_norot(w.rpg, w.rpg) or S.reyong_norot(w.rpg, w.rg)
      end
      for k = 1, per do
        local fk = figs[k]
        if fk then
          local t = pos_time(T0, D, per, k)
          for _, pd in ipairs(fk) do pot(pd, human(ga * 0.8), sub * 1.9, false, t) end
        end
      end
    elseif rs == "kotekan" then
      for k = 1, per do
        local i = off + k
        local t = pos_time(T0, D, per, k)
        if w.polos[i] then pot(w.polos[i], human(ga * 0.75), sub * 1.5, false, t) end
        if w.sangsih[i] and w.sangsih[i] ~= w.polos[i] then pot(w.sangsih[i] + 5 <= 18 and w.sangsih[i] + 5 or w.sangsih[i], human(ga * 0.7), sub * 1.5, false, t) end
      end
    elseif rs == "ocak" then
      local pat = S.OCAK[(dy > 0.85) and 2 or 1]
      local chord = S.byong(tone)
      local co = (b % 2 == 0) and 4 or 0
      for k = 1, 4 do
        local c = pat[co + k]
        if c then
          local t = pos_time(T0, D, 4, k)
          if c == "B" then
            for _, pd in ipairs(chord) do pot(pd, human(ga * 0.9), D * 0.4, false, t) end
          else
            for j = 1, 4, 2 do pot(chord[j], human(ga * 0.8), 0.05, true, t) end
          end
        end
      end
    end
    if col.gong and dy > 0.45 and rs ~= "rest" then
      for _, pd in ipairs(S.byong(tone)) do pot(pd, human(ga), D * 0.8, false, Tb) end
    end
  end

  -- the kendang --------------------------------------------------------
  do
    local feel = (per == 8) and "slow" or s.feel
    if final or (ending and n >= ending - 3) then
      feel = "ending"
    elseif role == "signal" then
      feel = "signal"
    elseif not cond.solo and per == 4 and b >= len - 1 and len >= 8 and feel ~= "slow" then
      feel = (cond.n % 3 == 0) and "fill" or feel
    end
    if cond.solo and b < len then
      -- the ugal alone
    elseif role ~= "hit" and role ~= "rest" then
      local pat = S.KENDANG[feel]
      local co = (b % 2 == 0) and 4 or 0
      for k = 1, 4 do
        local t = pos_time(T0, D, 4, k)
        local wc, lc = pat.w:sub(co + k, co + k), pat.l:sub(co + k, co + k)
        local acc = (k == 4 and b % 2 == 0) and 1.15 or 1
        if wc ~= "-" then drum(wc, human(gd * acc), t) end
        if lc ~= "-" then drum(lc, human(gd * 0.9 * acc), t) end
      end
    elseif role == "rest" then
      -- a quiet fill in the silence
      drum("d", gd * 0.6, pos_time(T0, D, 4, 2))
      drum("k", gd * 0.5, pos_time(T0, D, 4, 3))
    end
    if col.gong and not cond.solo then
      drum("D", gd * 1.1, Tb)
    end
  end

  -- the rincik ---------------------------------------------------------
  if not quiet and role ~= "hit" then
    if per == 8 then
      if col.gong then ceng(true, gc * 0.6, Tb) end
    else
      local pat = S.CENG[(dy < 0.35 and "soft") or (dy < 0.7 and "medium") or "loud"]
      local co = (b % 2 == 0) and 4 or 0
      for k = 1, 4 do
        if pat:sub(co + k, co + k) == "c" then
          local acc = (co + k == 1) and 1.2 or 1
          ceng(false, human(gc * acc), pos_time(T0, D, 4, k))
        end
      end
      if col.gong and dy > 0.3 then ceng(true, gc, Tb) end
    end
  end

  -- the suling ---------------------------------------------------------
  if suling_on(s) and mode == "play" and not final then
    local sd = P.near(tone, cond.sprev, 11, 17)
    if sd ~= cond.sprev or b == 1 then
      if per == 8 and math.random() < 0.3 then
        -- a turn on the way: the key above, then the tone
        suling(sd + 1, ga, T0 + D * 0.62)
      end
      suling(sd, ga, T0 + D * 0.78)
      cond.sprev = sd
    end
    -- a bird call: a trill, now and then
    if per == 8 and b % 4 == 3 and math.random() < 0.2 then
      for k = 0, 5 do suling(sd + (k % 2), ga, T0 + D * (0.1 + k * 0.06)) end
      suling(sd, ga, T0 + D * 0.5)
    end
  elseif cond.sprev then
    suling(0, 0, T0 + D * 0.5)
    cond.sprev = nil
  end

  if final then
    -- the last gong: everyone on it, and let it ring
    for _, pd in ipairs(S.byong(tone)) do pot(pd, human(ga), 3, false, Tb) end
    ceng(true, gc, Tb)
    drum("D", gd * 1.2, Tb)
    drum("U", gd, Tb)
    gong("lanang", gg * 0.7, Tb + 0.02)
    pemade(1, w.g, ga * 1.2, 5, Tb)
    pemade(2, math.min(w.g + 3, 15), ga * 1.2, 5, Tb)
    suling(0, 0, Tb)
    vis(Tb, "dance", "bow")
  end

  vis(Tb, "beat", b, len)
  if not quiet and role ~= "hit" and role ~= "signal" then vis(Tb, "dance", "beat", b) end
  if role == "signal" then vis(T0, "dance", "ready") end
  cond.pickup = false
  if cond.solo and b == len then cond.solo = false end
  return final
end

-- ------------------------------------------------------------------------
-- kebyar: the burst that opens a piece or breaks into it

-- everyone strikes at once and lets it ring (ring s) until the hands stop
-- it; gk: the gong or the kempur with it, or neither
local function byar(t, tone, gk, ring)
  local ga, gc, gd = gain(math.max(dyn, 0.75)), gain_ceng(math.max(dyn, 0.7)), gain_drum(math.max(dyn, 0.7))
  local gd0 = S.goal(tone, nil)
  ring = ring or 1.5
  pemade(1, gd0, ga * 1.3, ring, t)
  pemade(2, math.min(gd0 + 3, 15), ga * 1.3, ring, t)
  ugal(P.near(tone, nil, 2, 9), ga * 1.3, ring, t)
  calung(tone, ga * 1.2, ring + 0.5, t)
  penyacah(tone, ga * 1.1, ring, t)
  jegogan(tone, ga * 1.2, ring + 1, t)
  for _, pd in ipairs(S.byong(tone)) do pot(pd, ga * 1.1, ring, false, t) end
  ceng(true, gc * 1.3, t)
  drum("D", gd * 1.3, t)
  drum("U", gd * 1.1, t)
  if gk == "gong" then
    gong("gong", 1, t)
  elseif gk == "kempur" then
    gong("kempur", 0.9, t)
  end
end

-- a tone held by everyone in octaves, softer than a byar, no cymbals
local function hold(t, tone, ring)
  local ga = gain(math.max(dyn, 0.6))
  local gd0 = S.goal(tone, nil)
  pemade(1, gd0, ga, ring, t)
  pemade(2, gd0, ga * 0.9, ring, t)
  ugal(P.near(tone, nil, 2, 9), ga, ring, t)
  calung(tone, ga, ring + 0.4, t)
  penyacah(tone, ga * 0.9, ring, t)
  jegogan(tone, ga, ring + 0.8, t)
  local rd = S.reyong_goal(tone, nil)
  pot(rd, ga * 0.8, ring, false, t)
  if rd + 5 <= 18 then pot(rd + 5, ga * 0.6, ring, false, t) end
end

-- the flourish, everyone in unison, quickening then broadening; returns
-- the time of its last note
local function flourish(t, from, to, n, seed)
  local fl = S.flourish(from, to, n, seed)
  local ga, gc, gd = gain(math.max(dyn, 0.7)), gain_ceng(math.max(dyn, 0.6)), gain_drum(math.max(dyn, 0.6))
  local tempo_scale = util.clamp(112 / math.max(60, tempo), 0.8, 1.25)
  for i, f in ipairs(fl) do
    t = t + f[1] * tempo_scale
    local d = f[2]
    local a = human(ga * (i == #fl and 1.2 or 1))
    local dur = (i == #fl) and 0.8 or f[1] * 1.6
    pemade(1, d, a, dur, t)
    pemade(2, d, a, dur, t)
    ugal(d - 5, a, dur, t)
    pot(d, a * 0.8, dur, false, t)
    if d + 5 <= 18 then pot(d + 5, a * 0.6, dur, false, t) end
    if i % 3 == 1 then ceng(false, gc, t) end
    if i % 4 == 2 then drum("P", gd, t) end
  end
  return t
end

-- a quick run up to a tone (the last note on the time returned)
local function run_up(t, from, to, n, total)
  local ga = gain(math.max(dyn, 0.7))
  for i = 1, n do
    local x = (i - 1) / math.max(1, n - 1)
    local d = math.floor(from + (to - from) * x + 0.5)
    local tt = t + total * (1 - (1 - x) ^ 1.4)
    pemade(1, d, human(ga), total / n * 1.5, tt)
    pemade(2, d, human(ga), total / n * 1.5, tt)
    ugal(d - 5, human(ga), total / n * 1.5, tt)
  end
  return t + total
end

-- the kendang leads into the beat
local function lead_in(t)
  local gd = gain_drum(math.max(dyn, 0.6))
  local D = 60 / tempo
  drum("D", gd, t)
  drum("P", gd * 0.8, t + D * 0.5)
  drum("D", gd, t + D * 0.75)
end

local function kebyar_passage(T0)
  local s = sec[cur]
  local len = s.len
  local gt = s.pokok[len]
  local t = T0
  byar(t, gt, "gong")
  vis(t, "dance", "turn")
  vis(t, "rooster", "startle")
  t = t + 1.6 + 0.3 * math.random()
  local from = S.goal((gt + 2) % 5, nil)
  t = flourish(t, from, S.goal(s.pokok[len - 1], from), 9 + math.random(0, 6), math.random(1, 99999))
  t = t + 0.35
  byar(t, s.pokok[len], "kempur")
  vis(t, "dance", "angsel", 1.0)
  t = t + 1.1
  lead_in(t)
  return t
end

-- the opening of the piece: byar after byar left to ring, a run into the
-- gong, bursts in unison and tones held in the silence between, and the
-- kendang leads into the first section
local function kebyar_opening(T0)
  local s = sec[cur]
  local gt = s.pokok[s.len]
  local a, b, c, d = (gt + 4) % 5, (gt + 3) % 5, (gt + 2) % 5, (gt + 1) % 5
  local t = T0
  byar(t, a, "kempur", 3.2)
  vis(t, "dance", "turn")
  vis(t, "rooster", "startle")
  t = t + 3.4
  byar(t, a, nil, 2.5)
  vis(t, "dance", "angsel", 2.5)
  t = t + 2.7
  local g0 = S.goal(gt, nil)
  t = run_up(t, g0 - 5, g0, 6, 0.75)
  byar(t, gt, "gong", 5)
  vis(t, "dance", "angsel", 5)
  t = t + 5.8
  byar(t, b, nil, 2.6)
  t = t + 2.9
  t = flourish(t, S.goal(b, nil), S.goal(c, nil), 15, 4021)
  hold(t, c, 1.6)
  t = t + 2.6
  hold(t, d, 2.8)
  vis(t, "dance", "angsel", 2.8)
  t = t + 3.0
  hold(t, gt, 2.8)
  t = t + 3.0
  t = flourish(t, S.goal(gt, nil), S.goal(a, nil), 10, 977)
  hold(t, a, 2.4)
  t = t + 3.2
  byar(t, gt, "kempur", 2.4)
  vis(t, "dance", "angsel", 2.4)
  t = t + 2.6
  lead_in(t)
  return t
end

-- ------------------------------------------------------------------------
-- the conductor: sends each beat a little ahead, and keeps the tempo

-- where the kendang leads: the tempo and the strength, the params kept in step
local function lead_to(t, d)
  if t then
    tempo_t = util.clamp(t, 40, 200)
    params:set("tempo", math.floor(tempo_t + 0.5), true)
  end
  if d then
    dyn_t = util.clamp(d, 0, 1)
    params:set("dynamics", math.floor(dyn_t * 100 + 0.5), true)
  end
end

local function apply_at_gong()
  if want_sec then
    cur = want_sec
    want_sec = nil
    lead_to(sec[cur].tempo, sec[cur].dyn)
    params:set("section", cur, true)
    say(sec[cur].name, 2)
  end
  if want_melody then
    local s = sec[want_melody.sec or cur]
    if #want_melody.pokok == s.len then
      s.pokok, s.seed = want_melody.pokok, want_melody.seed
      say("the new melody", 1.6)
    end
    want_melody = nil
  end
end

local autopilot_gong
local finish

-- the piece, at each gong: its angsels, the kendang carrying the tempo and
-- the strength along, and at the end of a part the kebyar into the next
local function piece_gong()
  local p = PIECE[piece.i]
  if not p or ending then return end
  piece.g = piece.g + 1
  local s = sec[cur]
  if piece.g > p.gongan then
    local nxt = PIECE[piece.i + 1]
    piece.i, piece.g = piece.i + 1, 0
    if nxt then
      want_sec = (nxt.sec ~= cur) and nxt.sec or nil
      if nxt.into == "kebyar" then want_kebyar = true end
    end
    return
  end
  for _, k in ipairs(p.angsels or {}) do
    if k == piece.g then
      local n = cond.n + (s.len >= 16 and 12 or 6) - 1
      if angsel_free(n) then cond.ang[n] = (piece.g % 2 == 0) and 2 or 1 end
    end
  end
  local d
  if p.swell then
    d = s.dyn + 0.2 * piece.g / p.gongan
  else
    d = dyn_t + ((piece.g % 2 == 0) and -0.05 or 0.05)
  end
  lead_to(tempo_t + (p.accel or 0), d)
  if piece.g == p.gongan and not PIECE[piece.i + 1] then finish() end
end

local function step()
  local s = sec[cur]
  if cond.b == 1 then
    apply_at_gong()
    s = sec[cur]
    local who = leader()
    if who == "the piece" then
      piece_gong()
    elseif who == "autopilot" then
      autopilot_gong()
    end
    s = sec[cur]
  end
  if cond.b > s.len then cond.b = 1 end
  -- the kendang leads; the others follow over a few beats
  tempo = tempo + (tempo_t - tempo) * 0.22
  dyn = dyn + (dyn_t - dyn) * 0.3
  if ending then tempo_t = math.max(40, tempo_t * 0.94) end
  -- eight gangsa notes a beat when slow, four when not (changed at a window's start)
  if cond.b % 2 == 1 then
    if cond.per == 4 and tempo < 74 then cond.per = 8 end
    if cond.per == 8 and tempo > 80 then cond.per = 4 end
  end
  -- a composed angsel on the next beat: its signal is this one
  local nb = cond.b % s.len + 1
  if s.angsel[nb] and not cond.solo and angsel_free(cond.n + 1) then
    cond.ang[cond.n + 1] = s.angsel[nb]
  end
  local D = 60 / tempo
  local final = play_beat(s, cond.b, cond.T, D)
  cond.T = cond.T + D
  cond.b = cond.b % s.len + 1
  cond.n = cond.n + 1
  cond.ang[cond.n - 4] = nil
  if final then
    mode = "rest"
    ending = nil
    piece.i = nil
    say("suksma", 2.5)
    autopilot_state.rest_until = util.time() + 7
  end
end

local begin

local function conductor()
  while true do
    if mode == "rest" then
      clock.sleep(0.05)
      if leader() == "autopilot" and autopilot_state.rest_until and util.time() > autopilot_state.rest_until then
        autopilot_state.rest_until = nil
        begin(true)
      end
    else
      local wait = (cond.T - LOOK) - util.time()
      if wait > 0 then clock.sleep(wait) end
      if mode == "play" then
        if want_opening then
          want_opening = false
          want_kebyar = false
          cond.T = kebyar_opening(cond.T)
          cond.b = sec[cur].len
          cond.pickup = true
          cond.ang = {}
        elseif want_kebyar then
          want_kebyar = false
          cond.T = kebyar_passage(cond.T)
          cond.b = sec[cur].len
          cond.pickup = true
          cond.ang = {}
        else
          step()
        end
      end
    end
  end
end

-- begin: with a kebyar, or softly (the ugal alone, then everyone at the gong).
-- When the piece leads, it begins from its start.
function begin(burst)
  if mode == "play" then return end
  piece.i, piece.g = nil, 0
  if leader() == "the piece" then
    piece.i = 1
    cur = PIECE[1].sec
    want_sec, want_melody = nil, nil
    lead_to(sec[cur].tempo, sec[cur].dyn)
    params:set("section", cur, true)
  end
  local s = sec[cur]
  mode = "play"
  ending = nil
  tempo_t = params:get("tempo")
  tempo = tempo_t
  dyn_t = params:get("dynamics") / 100
  dyn = dyn_t
  cond.T = util.time() + 0.2
  cond.n = 1
  cond.ang = {}
  cond.win = nil
  cond.gprev, cond.rprev, cond.uprev, cond.sprev = nil, nil, nil, nil
  cond.per = tempo < 77 and 8 or 4
  autopilot_state.cycles = 0
  if burst and piece.i then
    want_opening = true
    say("kebyar!", 1.4)
  elseif burst then
    want_kebyar = true
    say("kebyar!", 1.4)
  else
    cond.b = s.len - 3
    cond.solo = true
    say("the ugal begins", 1.6)
  end
  dirty = true
end

function finish()
  if mode ~= "play" or ending then return end
  local s = sec[cur]
  local left = s.len - cond.b
  ending = cond.n + left + ((left < 2) and s.len or 0)
  say("to the last gong", 1.6)
end

local function kebyar()
  if mode == "rest" then
    begin(true)
  elseif not want_kebyar and not ending then
    want_kebyar = true
    say("kebyar!", 1.2)
  end
end

local function angsel()
  if mode ~= "play" or want_kebyar or cond.solo or ending then return end
  local n = cond.n + 1
  if not angsel_free(n) then return end
  cond.ang[n] = (math.random() < 0.35) and 2 or 1
  say("angsel", 0.8)
end

local function new_melody()
  local s = sec[cur]
  local seed = math.random(1, 999999)
  local m = { pokok = S.melody(s.len, seed), seed = seed, sec = cur }
  if mode == "play" then
    want_melody = m
    say("a new melody at the gong", 1.6)
  else
    s.pokok, s.seed = m.pokok, m.seed
    say("a new melody", 1.2)
  end
end

local function set_section(i)
  i = util.clamp(i, 1, #SECTIONS)
  if mode == "play" and piece.i and i ~= (want_sec or cur) then
    -- you take the lead from the piece
    piece.i = nil
    params:set("leads", 3, true)
  end
  if mode == "play" then
    if i ~= cur then
      want_sec = i
      say(sec[i].name .. " at the gong", 1.6)
    else
      want_sec = nil
    end
  else
    cur = i
    lead_to(sec[i].tempo, sec[i].dyn)
    tempo, dyn = tempo_t, dyn_t
    params:set("section", i, true)
    say(sec[i].name, 1.2)
  end
  dirty = true
end

-- the gamelan leads itself: sections, angsels and swells, a piece at a time
function autopilot_gong()
  local a = autopilot_state
  a.cycles = a.cycles + 1
  local s = sec[cur]
  if a.cycles >= 3 + math.random(0, 3) then
    a.cycles = 0
    a.sections = a.sections + 1
    if a.sections >= 5 then
      a.sections = 0
      finish()
      return
    end
    local nxt = cur
    while nxt == cur do nxt = math.random(1, #SECTIONS) end
    want_sec = nxt
    if math.random() < 0.4 then want_kebyar = true end
  else
    if math.random() < 0.35 then
      local b = 2 * math.random(1, s.len // 2)
      local n = cond.n + b
      if angsel_free(n) then cond.ang[n] = (math.random() < 0.3) and 2 or 1 end
    end
    if math.random() < 0.12 then new_melody() end
    lead_to(s.tempo * (0.92 + 0.18 * math.random()), util.clamp(s.dyn + (math.random() - 0.5) * 0.35, 0.1, 1))
  end
end

-- ------------------------------------------------------------------------
-- saving the melodies

local function data_path()
  return _path.data .. "kebyar/state.lua"
end

local STATE_VERSION = 3 -- the sections' tempos and lengths changed with 3

local function save_state()
  local out = { version = STATE_VERSION, cur = cur, sec = {} }
  for i, s in ipairs(sec) do
    out.sec[i] = { len = s.len, pokok = s.pokok, seed = s.seed, angsel = s.angsel }
  end
  util.make_dir(_path.data .. "kebyar")
  tab.save(out, data_path())
end

-- the piece's melodies are made from these seeds; the angsels come from
-- the piece (or the autopilot) until you write your own on the melody page
local function load_state()
  local ok, t = pcall(tab.load, data_path())
  if not (ok and t and t.version == STATE_VERSION) then t = nil end
  for i, d in ipairs(SECTIONS) do
    local s = {}
    for k, v in pairs(d) do s[k] = v end
    local saved = t and t.sec and t.sec[i]
    if saved and saved.pokok and #saved.pokok == saved.len then
      s.len, s.pokok, s.seed = saved.len, saved.pokok, saved.seed or i * 1000
      s.angsel = saved.angsel or {}
    else
      s.seed = 1931 + i * 977
      s.pokok = S.melody(s.len, s.seed)
      s.angsel = {}
    end
    sec[i] = s
  end
  cur = PIECE[1].sec
  if t and t.cur then cur = util.clamp(t.cur, 1, #SECTIONS) end
end

-- ------------------------------------------------------------------------
-- drawing

local IMG = {}
local function img(name)
  if IMG[name] == nil then
    local ok, im = pcall(screen.load_png, norns.state.path .. "img/" .. name .. ".png")
    IMG[name] = ok and im or false
  end
  return IMG[name] or nil
end

local function tempo_word(t)
  if t < 70 then return "slow" end
  if t < 105 then return "medium" end
  if t < 145 then return "fast" end
  return "very fast"
end

-- the dancer: what she does, and her place on the stage
local dance = { state = "kneel", x = 64, dir = 1, pose = 1, until_t = 0, eyes = 0, beat = 0 }
local DF = { kneel = 0, agemR = 1, agemL = 2, step = 3, angsel = 4, angselL = 5, angselR = 6, turn = 7, turnM = 8, bow = 9 }

local rooster = { x = nil, dir = 1, mode = "away", t = 0, next_t = 0 }

local function process_pending(now)
  local keep = {}
  for _, e in ipairs(pending) do
    if e[1] <= now then
      local t, kind, a, b = e[1], e[2], e[3], e[4]
      if kind == "dance" then
        if a == "beat" then
          if dance.state == "free" or dance.state == "kneel" or dance.state == "ready" then
            dance.state = "free"
            dance.beat = b
            if b % 2 == 0 then
              dance.pose = (dance.pose == DF.agemR) and DF.agemL or DF.agemR
            else
              dance.pose = DF.step
              dance.x = dance.x + dance.dir * 2
              if dance.x > L.stage.x1 - 9 or dance.x < L.stage.x0 + 9 then dance.dir = -dance.dir end
            end
          end
        elseif a == "angsel" then
          dance.state = "angsel"
          dance.t0 = t
          dance.until_t = t + (b or 1.5)
        elseif a == "ready" then
          if dance.state == "free" then dance.pose = DF.step end
        elseif a == "turn" then
          dance.state = "turn"
          dance.t0 = t
          dance.until_t = t + 1.6
        elseif a == "bow" then
          dance.state = "bow"
          dance.until_t = t + 3
        end
      elseif kind == "rooster" then
        if rooster.x then rooster.mode = "run"; rooster.t = t end
      elseif kind == "beat" then
        cond.shown_b, cond.shown_len = a, b
      elseif kind == "suling" then
        cond.suling_note = a
      elseif kind == "win" then
        cond.shown_win, cond.shown_per = a, b
      elseif a ~= nil then
        lit[kind] = lit[kind] or {}
        lit[kind][a] = t
        if kind == "pemade" or kind == "kantilan" then
          arms[kind] = arms[kind] or {}
          arms[kind][b] = { t, a }
        elseif kind == "reyong" then
          arms.reyong = arms.reyong or {}
          arms.reyong[util.clamp((a - 1) // 3 + 1, 1, 4)] = { t, a }
        elseif kind == "ugal" or kind == "calung" or kind == "jegogan" then
          arms[kind] = { [1] = { t, a } }
        elseif kind == "kendang" then
          arms.kendang = arms.kendang or {}
          arms.kendang[a] = { t, b }
        elseif kind == "ceng" or kind == "kempli" then
          arms[kind] = { [1] = { t, a } }
        end
      end
    else
      keep[#keep + 1] = e
    end
  end
  pending = keep
end

local function glow(t, now, tau)
  if not t then return 0 end
  local d = now - t
  if d < 0 then return 0 end
  return math.exp(-d / tau)
end

local function draw_keys(kind, keys, tau, base)
  local lk = lit[kind]
  if not lk then return end
  local now = util.time()
  for i, k in ipairs(keys) do
    local t = lk[i]
    local v = glow(t, now, tau)
    if v > 0.05 then
      screen.level(math.floor(util.clamp(base + (15 - base) * v, 0, 15)))
      screen.rect(k.x, k.y, k.w, k.h)
      screen.fill()
      -- a spark off the key as it is struck
      if now - t < 0.07 then
        screen.level(15)
        screen.rect(k.x, k.y - 2, k.w, 1)
        screen.fill()
      end
    end
  end
end

-- a player's arm: down on the key it struck, or a mallet held ready
local function draw_arm(p, tx, ty, struck)
  local sx, sy = p.sx, p.sy + 1
  if struck then
    screen.level(12)
    screen.move(sx + 0.5, sy + 0.5)
    screen.line(tx + 0.5, ty + 0.5)
    screen.stroke()
    screen.level(15)
    screen.pixel(tx, ty)
    screen.fill()
  else
    screen.level(9)
    screen.pixel(sx - 3, sy)
    screen.pixel(sx + 3, sy)
    screen.fill()
  end
end

local function draw_players(kind, players, keys, now)
  local a = arms[kind]
  for i, p in ipairs(players) do
    local e = a and a[i]
    if e and now - e[1] < 0.09 and keys[e[2]] then
      local k = keys[e[2]]
      draw_arm(p, k.x, k.y - 1, true)
    else
      draw_arm(p, 0, 0, false)
    end
  end
end

local function draw_gongs(now)
  local lg = lit.gong or {}
  for kind, name in pairs(GONG_VIS) do
    local gl = L.gong[name]
    local tau = (kind == "gong" or kind == "lanang") and 1.8 or (kind == "kempur" and 1.0 or 0.5)
    local v = glow(lg[kind], now, tau)
    if v > 0.03 then
      -- the gong shivers, its rim and boss catch the light
      local wob = (now - (lg[kind] or now) < 0.6) and ((math.floor(now * 30) % 2 == 0) and 0.5 or -0.5) or 0
      screen.level(math.floor(4 + 11 * v))
      screen.circle(gl.x + 0.5 + wob, gl.y + 0.5, gl.r)
      screen.stroke()
      screen.level(math.floor(8 + 7 * v))
      screen.rect(gl.x - 1 + wob, gl.y - 1, 2, 2)
      screen.fill()
    end
  end
  local vk = glow(lg.kempli, now, 0.12)
  if vk > 0.05 then
    screen.level(math.floor(7 + 8 * vk))
    screen.rect(L.kempli.x - 3, L.kempli.y + 1, 7, 1)
    screen.fill()
  end
end

local function draw_kendang(now)
  local a = arms.kendang or {}
  for i, name in ipairs({ "wadon", "lanang" }) do
    local kd = L.kendang[name]
    local p = L.kendang_players[i]
    local e = a[name]
    local struck = e and now - e[1] < 0.08
    if struck then
      -- the big head for the deep strokes, the small one for the slaps
      local small = (e[2] == 3 or e[2] == 5)
      local hx = small and kd.x0 or kd.x1
      screen.level(15)
      screen.rect(hx, kd.y - 2, 1, 4)
      screen.fill()
      draw_arm(p, hx, kd.y - 2, true)
    else
      draw_arm(p, 0, 0, false)
    end
  end
end

local function draw_reyong(now)
  local lk = lit.reyong or {}
  for i, p in ipairs(L.reyong) do
    local v = glow(lk[i], now, 0.18)
    if v > 0.05 then
      screen.level(math.floor(8 + 7 * v))
      screen.rect(p.x - 1, p.y + 1, 3, 1)
      screen.fill()
      screen.level(math.floor(10 + 5 * v))
      screen.pixel(p.x, p.y)
      screen.fill()
    end
  end
  local a = arms.reyong or {}
  for i, pl in ipairs(L.reyong_players) do
    local e = a[i]
    if e and now - e[1] < 0.09 and L.reyong[e[2]] then
      local p = L.reyong[e[2]]
      draw_arm(pl, p.x, p.y - 1, true)
    else
      draw_arm(pl, 0, 0, false)
    end
  end
end

local function draw_front(now)
  -- the rincik
  local a = arms.ceng and arms.ceng[1]
  local pl = L.ceng_player[1]
  if a and now - a[1] < 0.08 then
    screen.level(a[2] == 2 and 15 or 12)
    screen.rect(L.ceng.x - 3, L.ceng.y - 1, 7, 1)
    screen.fill()
    draw_arm(pl, L.ceng.x - 2, L.ceng.y - 2, true)
    draw_arm({ sx = pl.sx + 4, sy = pl.sy }, L.ceng.x + 2, L.ceng.y - 2, true)
  else
    screen.level(9)
    screen.rect(L.ceng.x - 3, L.ceng.y - 3, 2, 1)
    screen.rect(L.ceng.x + 2, L.ceng.y - 3, 2, 1)
    screen.fill()
  end
  -- the kempli player
  local lk = lit.gong and lit.gong.kempli
  draw_arm(L.kempli_player[1], L.kempli.x, L.kempli.y - 1, lk and now - lk < 0.08 and now >= lk)
end

local function draw_dancer(now)
  local im = img("dancer")
  if not im then return end
  local d = dance
  local f = d.pose
  if mode == "rest" and d.state ~= "bow" then
    d.state = "kneel"
  end
  if d.state == "kneel" then
    f = DF.kneel
  elseif d.state == "bow" then
    f = DF.bow
    if now > d.until_t then d.state = "kneel" end
  elseif d.state == "angsel" then
    -- frozen, only her eyes move: centre, a flick left, right, centre
    local e = math.floor((now - d.t0) / 0.16) % 4
    f = ({ DF.angsel, DF.angselL, DF.angselR, DF.angsel })[e + 1]
    if now > d.until_t then d.state = "free"; d.pose = DF.agemR end
  elseif d.state == "turn" then
    f = (math.floor((now - d.t0) / 0.12) % 2 == 0) and DF.turn or DF.turnM
    if now > d.until_t then d.state = "angsel"; d.t0 = now; d.until_t = now + 1.2 end
  end
  local x = math.floor(d.x - L.dancer.w / 2)
  screen.display_image_region(im, f * L.dancer.w, 0, L.dancer.w, L.dancer.h, x, L.stage.foot - L.dancer.h)
end

local function draw_rooster(now)
  local r = rooster
  if not r.x then
    if now > r.next_t and math.random() < 0.004 then
      r.dir = (math.random() < 0.5) and 1 or -1
      r.x = (r.dir > 0) and -10 or 128
      r.mode = "walk"
      r.t = now
    end
    return
  end
  local speed = (r.mode == "run") and 40 or 7
  r.x = r.x + r.dir * speed / 15
  if r.mode == "walk" and math.random() < 0.01 then r.mode = "peck"; r.t = now end
  if r.mode == "peck" and now - r.t > 0.8 then r.mode = "walk" end
  if r.x < -12 or r.x > 130 then
    r.x = nil
    r.next_t = now + 20
    return
  end
  local im = img("rooster")
  if not im then return end
  local f = (r.mode == "run") and 2 or (math.floor(now * 6) % 2)
  if r.mode == "peck" then f = 0 end
  local x = math.floor(r.x)
  local y = 56 - L.rooster.h + ((r.mode == "peck" and math.floor(now * 8) % 2 == 0) and 1 or 0)
  if r.dir > 0 then
    screen.display_image_region(im, f * L.rooster.w, 0, L.rooster.w, L.rooster.h, x, y)
  else
    -- facing left: draw it column by column, mirrored
    for c = 0, L.rooster.w - 1 do
      screen.display_image_region(im, f * L.rooster.w + c, 0, 1, L.rooster.h, x + L.rooster.w - 1 - c, y)
    end
  end
end

local function draw_smoke(now)
  for i, p in ipairs(L.incense) do
    for k = 0, 4 do
      local age = (now * 0.6 + k * 0.2 + i * 0.37) % 1
      local y = p.y - age * 14
      local x = p.x + math.sin(now * 1.3 + k + age * 5) * age * 3
      screen.level(math.floor(5 * (1 - age)) + 1)
      screen.pixel(math.floor(x), math.floor(y))
      screen.fill()
    end
  end
end

local function draw_text_box(x, y, s, lvl, right)
  local w = screen.text_extents(s)
  local x0 = right and (x - w) or x
  screen.level(0)
  screen.rect(x0 - 1, y - 6, w + 2, 7)
  screen.fill()
  screen.level(lvl or 15)
  screen.move(x0, y)
  screen.text(s)
end

local function draw_cycle()
  local len = cond.shown_len or sec[cur].len
  local b = cond.shown_b or 0
  local w = len * 3
  local x0 = 64 - w // 2
  for i = 1, len do
    local x = x0 + (i - 1) * 3
    local col = S.colotomy(len, i, sec[cur].sparse)
    local lvl = 3
    if col.gong then lvl = 7 elseif col.kempur then lvl = 5 end
    if mode == "play" and i == b then lvl = 15 end
    screen.level(lvl)
    if col.gong then
      screen.rect(x, 61, 2, 2)
    else
      screen.rect(x, 62, 1, 1)
    end
    screen.fill()
  end
end

local function draw_gamelan()
  local now = util.time()
  local bg = img("pavilion")
  if bg then screen.display_image(bg, 0, 0) end
  draw_smoke(now)
  draw_keys("calung", L.calung, 0.35, 6)
  draw_keys("jegogan", L.jegogan, 0.5, 6)
  draw_keys("pemade", L.pemade, 0.17, 6)
  draw_keys("ugal", L.ugal, 0.25, 6)
  draw_keys("kantilan", L.kantilan, 0.15, 6)
  draw_players("calung", L.calung_player, L.calung, now)
  draw_players("jegogan", L.jegogan_player, L.jegogan, now)
  draw_players("pemade", L.pemade_players, L.pemade, now)
  draw_players("ugal", L.ugal_player, L.ugal, now)
  draw_players("kantilan", L.kantilan_players, L.kantilan, now)
  draw_reyong(now)
  draw_gongs(now)
  draw_kendang(now)
  draw_front(now)
  draw_dancer(now)
  draw_rooster(now)
  draw_cycle()
  -- the header, over the thatch
  local s = sec[want_sec or cur]
  draw_text_box(2, 6, (want_sec and "> " or "") .. s.name, want_sec and 8 or 15)
  if mode == "play" then
    draw_text_box(126, 6, tempo_word(tempo) .. " " .. math.floor(tempo + 0.5), 10, true)
  else
    draw_text_box(126, 6, "K3 kebyar!", 10, true)
  end
  -- loud or soft: a little row of bars by the tempo
  local lv = math.floor(dyn_t * 6 + 0.5)
  for i = 1, 6 do
    screen.level(i <= lv and 12 or 2)
    screen.rect(126 - 6 * 2 + (i - 1) * 2, 9, 1, 1)
    screen.fill()
  end
end

local function draw_tabuh()
  local s = sec[cur]
  local bg = img("lontar")
  if bg then screen.display_image(bg, 0, 0) end
  screen.level(15)
  screen.move(2, 6)
  screen.text("tabuh")
  screen.level(6)
  screen.move(28, 6)
  screen.text(s.name)
  local len = s.len
  local colw = (len == 16) and 7 or 14
  local x0 = 64 - (len * colw) // 2 + colw // 2
  local function ny(t) return 46 - t * 7 end
  -- the line of the melody
  screen.level(2)
  for i = 1, len do
    local x = x0 + (i - 1) * colw
    local y = ny(s.pokok[i]) - 2
    if i == 1 then screen.move(x, y) else screen.line(x, y) end
  end
  screen.stroke()
  local playing = (mode == "play") and cond.shown_b or nil
  for i = 1, len do
    local x = x0 + (i - 1) * colw
    local t = s.pokok[i]
    local y = ny(t)
    if playing == i then
      screen.level(8)
      screen.rect(x - colw // 2 + 1, 49, colw - 2, 2)
      screen.fill()
    end
    if i == mel_cur then
      screen.level(15)
      screen.rect(x - 3, y - 6, 7, 8)
      screen.stroke()
    end
    screen.level((playing == i) and 15 or 11)
    screen.move(x, y)
    screen.text_center(P.vowel(t))
    -- the gongs under the leaf
    local col = S.colotomy(len, i, s.sparse)
    screen.level(col.gong and 15 or (col.kempur and 10 or (col.klentong and 7 or 3)))
    screen.move(x, 57)
    screen.text_center(col.gong and "G" or (col.kempur and "P" or (col.klentong and "t" or ".")))
    if s.angsel[i] then
      -- an angsel lands here: a tick on the leaf's edge, two for a long one
      screen.level(14)
      if s.angsel[i] == 2 then
        screen.rect(x - 2, 8, 1, 4)
        screen.rect(x + 1, 8, 1, 4)
      else
        screen.rect(x, 8, 1, 4)
      end
      screen.fill()
    end
  end
  if want_melody then
    screen.level(8)
    screen.move(126, 63)
    screen.text_right("new melody at the gong")
  else
    screen.level(4)
    screen.move(2, 63)
    screen.text(P.name(s.pokok[mel_cur]))
    screen.move(126, 63)
    screen.text_right(s.len .. " beats")
  end
end

local function draw_kotekan()
  screen.level(15)
  screen.move(2, 7)
  screen.text("kotekan")
  local per = cond.per
  local rows = {
    { "gangsa", GANGSA_NAME[GANGSA[params:get("gangsa")]] .. (params:get("gangsa") == 1 and (" > " .. GANGSA_NAME[gangsa_style(per)]) or "") },
    { "reyong", REYONG[params:get("reyong")] .. (params:get("reyong") == 1 and (" > " .. reyong_style(per)) or "") },
    { "suling", SULING[params:get("suling")] },
    { "leads", leader() .. ((piece.i and PIECE[piece.i]) and (" " .. piece.i .. "/" .. #PIECE) or "") },
  }
  for i, r in ipairs(rows) do
    local y = 15 + (i - 1) * 7
    screen.level(i == kot_sel and 15 or 5)
    screen.move(2, y)
    screen.text(r[1])
    screen.move(44, y)
    screen.text(r[2])
  end
  -- the window being heard, as a little roll: a row for each key, polos
  -- filled, sangsih hollow; together they make one line
  local w = cond.shown_win
  screen.level(12)
  screen.rect(58, 3, 5, 3)
  screen.fill()
  screen.move(65, 7)
  screen.text("polos")
  screen.level(9)
  screen.rect(89.5, 3.5, 4, 2)
  screen.stroke()
  screen.move(96, 7)
  screen.text("sangsih")
  if not w or mode == "rest" then
    screen.level(3)
    screen.move(64, 54)
    screen.text_center("K3 to begin")
    return
  end
  local lo, hi = 99, -99
  for i = 1, 8 do
    for _, part in ipairs({ w.polos, w.sangsih }) do
      if part[i] then lo, hi = math.min(lo, part[i]), math.max(hi, part[i]) end
    end
  end
  local top, bottom = 43, 61
  local step = math.min(6, math.floor((bottom - top) / math.max(1, hi - lo)))
  local x0, cw = 14, 14
  local per = cond.shown_per or 4
  local hb = cond.shown_b or 1
  local heard = (per == 4 and hb % 2 == 1) and 4 or 8
  for d = lo, hi do
    local y = bottom - (d - lo) * step
    screen.level(4)
    screen.move(2, y + 2)
    screen.text(P.vowel(d))
    screen.level(1)
    screen.rect(x0, y, 8 * cw - 2, 1)
    screen.fill()
  end
  for i = 1, 8 do
    local x = x0 + (i - 1) * cw
    local done = i <= heard
    local p, s = w.polos[i], w.sangsih[i]
    if p then
      screen.level(done and 15 or 5)
      screen.rect(x, bottom - (p - lo) * step - 1, cw - 4, 3)
      screen.fill()
    end
    if s then
      screen.level(done and 12 or 4)
      screen.rect(x + 0.5, bottom - (s - lo) * step - 1.5, cw - 5, 2)
      screen.stroke()
    end
  end
end

function redraw()
  if splashing() then
    Splash.draw(util.time() - splash_t0)
    screen.update()
    return
  end
  screen.clear()
  screen.aa(0)
  screen.font_face(1)
  screen.font_size(8)
  local now = util.time()
  process_pending(now)
  if page == 1 then
    draw_gamelan()
  elseif page == 2 then
    draw_tabuh()
  else
    draw_kotekan()
  end
  if msg and now < msg_until then
    local w = screen.text_extents(msg)
    local x = 64 - w // 2
    local y = (page == 1) and 6 or 63
    screen.level(0)
    screen.rect(x - 3, y - 7, w + 6, 9)
    screen.fill()
    screen.level(15)
    screen.rect(x - 3, y - 7, w + 6, 9)
    screen.stroke()
    screen.move(x, y)
    screen.text(msg)
  end
  -- page dots
  for i = 1, #PAGES do
    screen.level(i == page and 15 or 3)
    screen.rect(127 - (#PAGES - i) * 3, 0, 2, 1)
    screen.fill()
  end
  screen.update()
end

-- ------------------------------------------------------------------------
-- the grid: the melody (rows 1 to 5), its angsels (6), then the sections, the
-- styles and what is played. On 64 keys, eight beats of the melody, those of
-- its cursor. On 256, the next section's melody and angsels under it, to
-- write while this one plays.

local grid_dirty = true

-- by the number of keys: where each thing is. gangsa, reyong: a key a style,
-- or (64) one key that goes round them
local LAYOUT = {
  [64] = { gangsa = { 5, 7, 1 }, reyong = { 6, 7, 1 }, half = { 8, 7 },
    angsel = { 1, 8 }, kebyar = { 2, 8 }, slower = { 3, 8 }, faster = { 4, 8 },
    melody = { 5, 8 }, suling = { 6, 8 }, leads = { 7, 8 }, go = { 8, 8 } },
  [128] = { gangsa = { 6, 7, 5 }, reyong = { 12, 7, 5 },
    angsel = { 1, 8 }, kebyar = { 2, 8 }, slower = { 4, 8 }, faster = { 5, 8 },
    softer = { 7, 8 }, louder = { 8, 8 }, melody = { 10, 8 }, suling = { 12, 8 },
    leads = { 14, 8 }, go = { 16, 8 } },
}
LAYOUT[256] = LAYOUT[128]

local function grid_layout()
  local cols, rows = grid_size()
  return LAYOUT[cols < 16 and 64 or (rows > 8 and 256 or 128)]
end

-- the section, the row and the beat of a key of the melodies
local function grid_beat(x, y)
  if grid_size() < 16 and mel_cur > 8 then x = x + 8 end
  if y > 8 then return cur % #SECTIONS + 1, y - 8, x end
  return cur, y, x
end

local function grid_redraw()
  if not g or not g.device then return end
  g:all(0)
  local cols, rows = grid_size()
  if splashing() then
    Splash.grid(g, util.time() - splash_t0, cols, rows)
    g:refresh()
    return
  end
  local L = grid_layout()
  for top = 0, rows - 8, 8 do
    for k = 1, cols do
      local si, _, x = grid_beat(k, top + 1)
      local s = sec[si]
      if x <= s.len then
        local b = (mode == "play" and si == cur) and cond.shown_b or nil
        for row = 1, 5 do
          local l = (s.pokok[x] == 5 - row) and 10 or 2
          if b == x then l = l + 4 end
          g:led(k, top + row, util.clamp(l, 0, 15))
        end
        if s.angsel[x] then g:led(k, top + 6, s.angsel[x] == 2 and 12 or 7) end
      end
    end
  end
  local function led(k, l) if L[k] then g:led(L[k][1], L[k][2], l) end end
  for i = 1, #SECTIONS do
    g:led(i, 7, (i == cur) and 12 or ((i == want_sec) and 7 or 3))
  end
  for _, k in ipairs({ "gangsa", "reyong" }) do
    local at, n = params:get(k), L[k][3]
    if n == 1 then led(k, at > 1 and 9 or 4)
    else for i = 1, n do g:led(L[k][1] + i - 1, L[k][2], (i == at) and 12 or 3) end end
  end
  led("half", mel_cur > 8 and 12 or (sec[cur].len > 8 and 4 or 0))
  led("angsel", 8)
  led("kebyar", 10)
  for _, k in ipairs({ "slower", "faster", "softer", "louder" }) do led(k, 4) end
  led("melody", 6)
  led("suling", (params:get("suling") == 2) and 10 or 3)
  led("leads", ({ 10, 6, 3 })[params:get("leads")])
  led("go", (mode == "play") and 12 or 5)
  g:refresh()
end

local function grid_key(x, y, z)
  if z == 1 and skip_splash() then return end
  if z == 0 then return end
  local L = grid_layout()
  local function at(k) return L[k] and x == L[k][1] and y == L[k][2] end
  if y <= 6 or y > 8 then
    local si, row, b = grid_beat(x, y)
    local s = sec[si]
    if b <= s.len then
      if row <= 5 then
        s.pokok[b] = 5 - row
        if si == cur then mel_cur = b end
      elseif row == 6 then
        s.angsel[b] = (not s.angsel[b] and 1) or (s.angsel[b] == 1 and 2) or nil
      end
    end
  elseif y == 7 then
    if x <= #SECTIONS then
      set_section(x)
    elseif at("half") then
      if sec[cur].len > 8 then mel_cur = (mel_cur + 7) % 16 + 1 end
    else
      for k, names in pairs({ gangsa = GANGSA, reyong = REYONG }) do
        local i, n = x - L[k][1] + 1, L[k][3]
        if i >= 1 and i <= n then
          if n == 1 then
            i = params:get(k) % #names + 1
            say(k .. ": " .. names[i], 1)
          end
          params:set(k, i)
        end
      end
    end
  elseif at("angsel") then angsel()
  elseif at("kebyar") then kebyar()
  elseif at("slower") then params:delta("tempo", -4)
  elseif at("faster") then params:delta("tempo", 4)
  elseif at("softer") then params:delta("dynamics", -8)
  elseif at("louder") then params:delta("dynamics", 8)
  elseif at("melody") then new_melody()
  elseif at("suling") then params:set("suling", params:get("suling") == 2 and 3 or 2)
  elseif at("leads") then params:set("leads", params:get("leads") % #LEADS + 1)
  elseif at("go") then
    if mode == "play" then finish() else begin(true) end
  end
  dirty = true
  grid_dirty = true
end

-- ------------------------------------------------------------------------
-- MIDI: a keyboard leads the melody, the gamelan follows a beat later

local function midi_event(data)
  local msg_ = midi.to_msg(data)
  if params:get("midi_ch_in") > 1 and msg_.ch and msg_.ch ~= params:get("midi_ch_in") - 1 then return end
  if msg_.type == "note_on" and msg_.vel > 0 then
    local tone = P.from_midi(msg_.note)
    local vel = msg_.vel / 127
    -- the leader plays it at once
    local ud = P.near(tone, cond.uprev, 2, 9)
    ugal(ud, gain(vel), 0.8, util.time() + 0.01)
    cond.uprev = ud
    if mode == "play" and params:get("midi_leads") == 2 then
      cond.lead[cond.n] = tone
    end
    dirty = true
  elseif msg_.type == "cc" then
    if msg_.cc == 1 then
      params:set("dynamics", math.floor(msg_.val / 127 * 100))
    elseif msg_.cc == 2 then
      params:set("tempo", math.floor(40 + msg_.val / 127 * 160))
    end
  end
end

-- ------------------------------------------------------------------------
-- controls

function enc(n, d)
  if skip_splash() then return end
  if k1 and n == 1 then
    page = util.clamp(page + d, 1, #PAGES)
    dirty = true
    return
  end
  if page == 1 then
    if n == 1 then
      set_section((want_sec or cur) + d)
    elseif n == 2 then
      params:delta("tempo", d * 2)
    elseif n == 3 then
      params:delta("dynamics", d * 2)
    end
  elseif page == 2 then
    local s = sec[cur]
    if n == 1 then
      set_section((want_sec or cur) + d)
    elseif n == 2 then
      if k1 then
        local nl = (d > 0) and 16 or 8
        if nl ~= s.len then
          s.len = nl
          s.seed = math.random(1, 999999)
          s.pokok = S.melody(nl, s.seed)
          s.angsel = {}
          mel_cur = 1
          want_melody = nil
          if mode == "play" and cond.b > nl then cond.b = 1 end
          say(nl .. " beats", 1)
        end
      else
        mel_cur = util.clamp(mel_cur + d, 1, s.len)
      end
    elseif n == 3 then
      s.pokok[mel_cur] = (s.pokok[mel_cur] + d) % 5
      if mode == "rest" then
        calung(s.pokok[mel_cur], 0.7, 0.8, util.time() + 0.01)
      end
    end
  else
    if n == 2 then
      kot_sel = util.clamp(kot_sel + d, 1, 4)
    elseif n == 3 then
      if kot_sel == 1 then params:delta("gangsa", d)
      elseif kot_sel == 2 then params:delta("reyong", d)
      elseif kot_sel == 3 then params:delta("suling", d)
      else params:delta("leads", d) end
    elseif n == 1 then
      set_section((want_sec or cur) + d)
    end
  end
  dirty = true
  grid_dirty = true
end

function key(n, z)
  if z == 1 and n > 1 and skip_splash() then return end
  if n == 1 then
    k1 = z == 1
    return
  end
  if z == 0 then return end
  if page == 2 and n ~= 1 then
    local s = sec[cur]
    if k1 and n == 3 then
      s.angsel[mel_cur] = (not s.angsel[mel_cur] and 1) or (s.angsel[mel_cur] == 1 and 2) or nil
      say(s.angsel[mel_cur] and ("angsel on beat " .. mel_cur) or "no angsel there", 1)
    elseif k1 and n == 2 then
      new_melody()
    elseif n == 2 then
      new_melody()
    elseif n == 3 then
      local out, i = S.vary(s.pokok, math.random(1, 99999))
      s.pokok = out
      if i then mel_cur = i end
      say("varied", 0.8)
    end
    dirty = true
    grid_dirty = true
    return
  end
  if k1 then
    if n == 2 then new_melody()
    elseif n == 3 then
      if mode == "play" then finish() else begin(false) end
    end
  else
    if n == 2 then angsel()
    elseif n == 3 then kebyar() end
  end
  dirty = true
  grid_dirty = true
end

-- ------------------------------------------------------------------------
-- params and init

local function add_params()
  params:add_separator("kebyar")
  params:add_option("section", "section", (function()
    local t = {}
    for i, s in ipairs(SECTIONS) do t[i] = s.name end
    return t
  end)(), 1)
  params:set_action("section", function(v) set_section(v) end)
  params:add_number("tempo", "tempo", 40, 200, 112)
  params:set_action("tempo", function(v) tempo_t = v; if mode == "rest" then tempo = v end end)
  params:add_number("dynamics", "soft / loud", 0, 100, 70, function(p) return p:get() .. "%" end)
  params:set_action("dynamics", function(v) dyn_t = v / 100; if mode == "rest" then dyn = dyn_t end end)
  params:add_option("gangsa", "gangsa play", GANGSA, 1)
  params:add_option("reyong", "reyong play", REYONG, 1)
  params:add_option("suling", "suling", SULING, 1)
  params:add_option("leads", "who leads", LEADS, 1)
  params:set_action("leads", function(v)
    if LEADS[v] ~= "the piece" then piece.i = nil end
  end)

  params:add_separator("kebyar_sound", "the sound")
  params:add_control("ombak", "ombak (beat rate)", controlspec.new(0, 12, "lin", 0.1, 7.8, "Hz"))
  params:set_action("ombak", function(v) engine.ombak(v) end)
  params:add_control("pitch", "ding (jegogan)", controlspec.new(110, 160, "lin", 0.01, P.BASE, "Hz"))
  params:add_control("space", "pavilion's air", controlspec.new(0, 1, "lin", 0.01, 0.22))
  params:set_action("space", function(v) engine.space(v) end)
  params:add_control("level", "level", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:set_action("level", function(v) engine.level(v) end)

  params:add_separator("kebyar_midi", "midi")
  params:add_number("midi_in", "midi in", 1, 16, 1)
  params:set_action("midi_in", function(v)
    m_in = midi.connect(v)
    m_in.event = midi_event
  end)
  params:add_option("midi_ch_in", "in channel", { "all", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" }, 1)
  params:add_option("midi_leads", "keyboard leads", { "no", "yes" }, 2)
  params:add_option("midi_out", "midi out", { "off", "pokok + gong" }, 1)
  params:add_number("midi_out_dev", "out device", 1, 16, 1)
  params:set_action("midi_out_dev", function(v) m_out = midi.connect(v) end)
  params:add_number("midi_ch", "out channel", 1, 16, 1)
end

function init()
  splash_t0 = util.time()
  load_state()
  add_params()
  params:set("section", cur, true)
  tempo, tempo_t = sec[cur].tempo, sec[cur].tempo
  params:set("tempo", tempo, true)
  dyn_t = params:get("dynamics") / 100
  dyn = dyn_t
  engine.ombak(params:get("ombak"))
  engine.space(params:get("space"))
  engine.level(params:get("level"))
  m_in = midi.connect(params:get("midi_in"))
  m_in.event = midi_event
  m_out = midi.connect(params:get("midi_out_dev"))
  g.key = grid_key
  conductor_clock = clock.run(conductor)
  clock.run(dispatcher)
  clock.run(function()
    while true do
      -- smooth for the splash, then at the usual pace
      clock.sleep(splashing() and (1 / 30) or (1 / 20))
      redraw()
      if grid_dirty or mode == "play" or splash_grid then
        grid_redraw()
        grid_dirty = false
        splash_grid = splashing()
      end
    end
  end)
  say("K3: kebyar!", Splash.DUR + 3)
end

function cleanup()
  save_state()
end
