-- pelog selisir: the five tones of a gong kebyar, and where each
-- instrument plays them.
--
-- A degree counts tones up from the jegogan's ding (degree 0): five to an
-- octave, ding dong deng dung dang, written i o e u a. Every gamelan is
-- tuned by its own smith, and not by a formula: these are the keys of one
-- kebyar in Bali, measured from a recording (the lower key of each pair,
-- the pengumbang). Its octaves are wide, the bass's wider than the
-- gangsa's, and the steps are not quite the same from one octave to the
-- next.

local P = {}

P.NAMES = { "ding", "dong", "deng", "dung", "dang" }
P.VOWEL = { "i", "o", "e", "u", "a" }
P.BASE = 135.44 -- the jegogan's ding, Hz
P.FREQ = {
  [0] = 135.44, 147.81, 162.15, 205.43, 221.9,
  278.2, 302.5, 329.0, 424.9, 454.16,
  577.74, 620.7, 676.3, 856.69, 914.32,
  1166.0, 1240.6, 1381.0, 1722.0, 1838.0,
  2335.2,
}
P.TOP = 20
P.OCTAVE = 2 ^ (1215 / 1200) -- beyond the table

-- each instrument's keys, as degrees (lowest, highest)
P.RANGE = {
  jegogan = { 0, 4 },
  calung = { 5, 9 },
  penyacah = { 10, 14 },
  ugal = { 1, 10 },
  pemade = { 6, 15 },
  kantilan = { 11, 20 },
  reyong = { 7, 18 },
  suling = { 10, 19 },
}

function P.tone(d)
  return d % 5
end

function P.octave(d)
  return (d - d % 5) // 5
end

-- the key's frequency; base moves the whole gamelan (the jegogan's ding)
function P.hz(d, base)
  local k = (base or P.BASE) / P.BASE
  local o = 0
  while d > P.TOP do d, o = d - 5, o + 1 end
  while d < 0 do d, o = d + 5, o - 1 end
  return P.FREQ[d] * k * P.OCTAVE ^ o
end

-- the degree of tone t nearest to degree prev, within lo..hi (the lower
-- one on a tie); prev nil: the lowest that fits
function P.near(t, prev, lo, hi)
  local best, bd
  local d = lo + ((t - lo) % 5)
  while d <= hi do
    local dist = prev and math.abs(d - prev) or d
    if not best or dist < bd then best, bd = d, dist end
    d = d + 5
  end
  return best or (lo + ((t - lo) % 5))
end

function P.name(t)
  return P.NAMES[(t % 5) + 1]
end

function P.vowel(t)
  return P.VOWEL[(t % 5) + 1]
end

-- a MIDI note to a tone: twelve keys onto five, by ear (ding on C)
local KEYS = { 0, 1, 1, 2, 2, 3, 3, 3, 4, 4, 5, 5 }
function P.from_midi(n)
  local k = KEYS[(n % 12) + 1]
  return k % 5, (n // 12) + (k == 5 and 1 or 0)
end

return P
