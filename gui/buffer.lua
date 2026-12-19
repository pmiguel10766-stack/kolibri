-- /kolibri/gui/buffer.lua
-- Double buffer para OpenComputers.
-- Todo desenho vai para um buffer em memória. No flush() só são enviadas à GPU
-- as células que mudaram, agrupadas em trechos contíguos com as mesmas cores.
--
-- Cada célula tem: caractere, cor de frente (fg) e cor de fundo (bg).
-- Gradientes usam o meio-bloco superior "▀": a cor de frente pinta o pixel de
-- cima e a de fundo pinta o pixel de baixo, dobrando a resolução vertical.

local unicode = require("unicode")

local buffer = {}
buffer.__index = buffer

local floor, max, min = math.floor, math.max, math.min
local UPPER = "▀"

local BOX = {
  double = { tl = "╔", tr = "╗", bl = "╚", br = "╝", h = "═", v = "║" },
  single = { tl = "┌", tr = "┐", bl = "└", br = "┘", h = "─", v = "│" },
}

-- Mistura duas cores 0xRRGGBB com fator t (0 = c1, 1 = c2)
function buffer.mix(c1, c2, t)
  if t < 0 then t = 0 elseif t > 1 then t = 1 end
  local function channel(shift)
    local a = (c1 >> shift) & 0xFF
    local b = (c2 >> shift) & 0xFF
    return floor(a + (b - a) * t + 0.5)
  end
  return (channel(16) << 16) | (channel(8) << 8) | channel(0)
end

-- Cria um buffer de w x h células
function buffer.new(w, h)
  local self = setmetatable({
    w = w,
    h = h,
    chars = {}, fg = {}, bg = {},   -- estado desejado (back buffer)
    sc = {}, sf = {}, sb = {},      -- estado que a GPU já mostra (front buffer)
    dirty = {},                     -- linhas alteradas desde o último flush
  }, buffer)

  for i = 1, w * h do
    self.chars[i] = " "
    self.fg[i] = 0xFFFFFF
    self.bg[i] = 0x000000
  end

  self:invalidate()
  return self
end

-- Força o redesenho completo no próximo flush
function buffer:invalidate()
  self.sc, self.sf, self.sb = {}, {}, {}
  for y = 1, self.h do self.dirty[y] = true end
end

-- Escreve uma célula (com recorte nas bordas)
function buffer:set(x, y, ch, f, b)
  if x < 1 or y < 1 or x > self.w or y > self.h then return end
  local i = (y - 1) * self.w + x
  self.chars[i] = ch
  self.fg[i] = f
  self.bg[i] = b
  self.dirty[y] = true
end

-- Preenche um retângulo com um caractere e cores
function buffer:fill(x, y, w, h, ch, f, b)
  local x1, y1 = max(1, x), max(1, y)
  local x2, y2 = min(self.w, x + w - 1), min(self.h, y + h - 1)
  for yy = y1, y2 do
    local base = (yy - 1) * self.w
    for xx = x1, x2 do
      local i = base + xx
      self.chars[i] = ch
      self.fg[i] = f
      self.bg[i] = b
    end
    self.dirty[yy] = true
  end
end

-- Limpa o buffer inteiro
function buffer:clear(f, b)
  self:fill(1, 1, self.w, self.h, " ", f, b)
end

-- Escreve texto (suporta caracteres Unicode)
function buffer:text(x, y, str, f, b)
  local n = unicode.len(str)
  for k = 1, n do
    self:set(x + k - 1, y, unicode.sub(str, k, k), f, b)
  end
end

-- Desenha uma caixa com borda "double" ou "single"
function buffer:box(x, y, w, h, style, f, b)
  local s = BOX[style or "double"]
  self:fill(x + 1, y, w - 2, 1, s.h, f, b)
  self:fill(x + 1, y + h - 1, w - 2, 1, s.h, f, b)
  self:fill(x, y + 1, 1, h - 2, s.v, f, b)
  self:fill(x + w - 1, y + 1, 1, h - 2, s.v, f, b)
  self:set(x, y, s.tl, f, b)
  self:set(x + w - 1, y, s.tr, f, b)
  self:set(x, y + h - 1, s.bl, f, b)
  self:set(x + w - 1, y + h - 1, s.br, f, b)
end

-- Gradiente vertical suave usando meio-blocos.
-- Cada linha de texto mostra dois "pixels" (cima e baixo), então o gradiente
-- tem o dobro da resolução vertical.
function buffer:vgradient(x, y, w, h, top, bottom)
  local steps = max(1, h * 2 - 1)
  for row = 0, h - 1 do
    local ct = buffer.mix(top, bottom, (2 * row) / steps)
    local cb = buffer.mix(top, bottom, (2 * row + 1) / steps)
    for col = 0, w - 1 do
      self:set(x + col, y + row, UPPER, ct, cb)
    end
  end
end

-- Envia para a GPU somente o que mudou desde o último flush
function buffer:flush(gpu)
  local w = self.w
  local chars, fg, bg = self.chars, self.fg, self.bg
  local sc, sf, sb = self.sc, self.sf, self.sb
  local lastF, lastB

  for y = 1, self.h do
    if self.dirty[y] then
      local base = (y - 1) * w
      local x = 1
      while x <= w do
        local i = base + x
        local f, b = fg[i], bg[i]
        if sc[i] == chars[i] and sf[i] == f and sb[i] == b then
          x = x + 1
        else
          -- Agrupa células alteradas consecutivas com as mesmas cores
          local startX = x
          local parts, n = {}, 0
          while x <= w do
            local j = base + x
            local ff, bb = fg[j], bg[j]
            if ff ~= f or bb ~= b then break end
            local cc = chars[j]
            if sc[j] == cc and sf[j] == ff and sb[j] == bb then break end
            n = n + 1
            parts[n] = cc
            sc[j], sf[j], sb[j] = cc, ff, bb
            x = x + 1
          end
          if f ~= lastF then gpu.setForeground(f); lastF = f end
          if b ~= lastB then gpu.setBackground(b); lastB = b end
          gpu.set(startX, y, table.concat(parts))
        end
      end
    end
  end

  self.dirty = {}
end

return buffer
