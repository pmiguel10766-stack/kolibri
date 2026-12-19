-- /kolibri/apps/themes.lua
-- Seletor de temas: gradientes de fundo (papel de parede) e cor da barra de tarefas.
-- Cada tema tem quatro cantos de cor (tl, tr, bl, br), interpolados no desktop,
-- e a cor da barra de tarefas.
--
-- Este módulo também guarda o tema atual. O desktop lê M.current() ao montar o
-- papel de parede e observa M.version para redesenhar quando o tema muda.
--
-- Uso: wm.open(require("apps.themes").window())

local buffer = require("gui.buffer")

local M = {}

M.list = {
  { name = "Oliva (padrão)", tl = 0x3E8C7E, tr = 0x8A8C3C, bl = 0x4E8A5E, br = 0x3F7F8F, taskbar = 0xC0C0C0 },
  { name = "Oceano",         tl = 0x1F4E7A, tr = 0x2F7AA0, bl = 0x18325C, br = 0x3F9AB0, taskbar = 0xB8C8D8 },
  { name = "Areia",          tl = 0xB98B4B, tr = 0x8F6B3A, bl = 0xC9A66B, br = 0x6E5A3A, taskbar = 0xD8C8A8 },
  { name = "Floresta",       tl = 0x1E4D2B, tr = 0x2F6B3A, bl = 0x0F2A18, br = 0x3A7D44, taskbar = 0xB0C8B0 },
  { name = "Crepúsculo",     tl = 0x4B2E83, tr = 0xB0467A, bl = 0x2A1B4D, br = 0xE07A5F, taskbar = 0xD0C0D8 },
  { name = "Grafite",        tl = 0x2B2B2B, tr = 0x4A4A4A, bl = 0x161616, br = 0x333333, taskbar = 0x9A9A9A },
  { name = "Azul clássico",  tl = 0x0000AA, tr = 0x0000AA, bl = 0x0000AA, br = 0x0000AA, taskbar = 0xC0C0C0 },
}

M.index = 1
M.version = 1          -- sobe a cada troca de tema (o desktop compara)

function M.current()
  return M.list[M.index]
end

function M.set(i)
  if i < 1 or i > #M.list then return end
  M.index = i
  M.version = M.version + 1
end

function M.next()
  M.set(M.index % #M.list + 1)
end

-- ---------------------------------------------------------------------------
-- Janela do seletor
-- ---------------------------------------------------------------------------

local COL = {
  black = 0x000000,
  white = 0xFFFFFF,
  panel = 0xC0C0C0,
  sel = 0x0000AA,
}

local LIST_TOP = 3        -- primeira linha da lista (local)
local PREV_X = 27         -- coluna inicial da prévia
local PREV_W = 16         -- largura da prévia

-- Prévia do gradiente em meio-blocos: cada célula mostra topo e base
local function drawPreview(c, t, row, bg)
  for u = 0, PREV_W - 1 do
    local f = u / (PREV_W - 1)
    local top = buffer.mix(t.tl, t.tr, f)
    local bot = buffer.mix(t.bl, t.br, f)
    c.set(PREV_X + u, row, "▀", top, bot)
  end
end

local function draw(win, c)
  c.fill(1, 1, c.width, c.height, " ", COL.black, COL.panel)
  c.text(2, 1, "Escolha um tema (clique ou setas)", COL.black, COL.panel)

  for i, t in ipairs(M.list) do
    local row = LIST_TOP + i - 1
    local current = (i == M.index)
    local fg = current and COL.white or COL.black
    local bg = current and COL.sel or COL.panel

    c.fill(1, row, c.width, 1, " ", fg, bg)
    c.text(1, row, current and " > " or "   ", fg, bg)
    c.text(4, row, t.name, fg, bg)
    drawPreview(c, t, row, bg)
  end

  -- Rodapé: tema atual e cor da barra
  local footer = "Tema: " .. M.current().name
  c.text(2, c.height, footer, COL.black, COL.panel)
end

local function touch(win, lx, ly, button)
  if button ~= 0 then return end
  local i = ly - LIST_TOP + 1
  if i >= 1 and i <= #M.list then
    M.set(i)
  end
end

local function key(win, char, code)
  if code == 200 then         -- cima: tema anterior
    M.set(math.max(1, M.index - 1))
  elseif code == 208 then     -- baixo: próximo tema
    M.set(math.min(#M.list, M.index + 1))
  end
end

function M.window()
  return {
    title = "Temas",
    w = 46,      -- interior 44 x 11
    h = 13,
    app = {
      draw = draw,
      touch = touch,
      key = key,
    },
  }
end

return M
