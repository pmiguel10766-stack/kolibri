-- /kolibri/apps/mine.lua
-- Campo Minado dentro de uma janela do wm.lua.
-- Mouse: botão esquerdo revela, botão direito marca/desmarca bandeira.
-- Clique na linha do cabeçalho reinicia.
-- Teclado: setas movem o cursor, Espaço/Enter revelam, F marca, R reinicia.
-- O primeiro clique é sempre seguro (as minas são sorteadas depois dele).
--
-- Uso: wm.open(require("apps.mine").window())

local computer = require("computer")

local M = {}

local GW, GH = 16, 10          -- grade em células
local MINES = 20
local FX, FY = 2, 3            -- origem da grade no interior da janela (local)
local CELL = 2                 -- colunas por célula (fica quase quadrada)

local COL = {
  black = 0x000000,
  white = 0xFFFFFF,
  panel = 0xC0C0C0,
  border = 0x404040,
  hidden = 0xA8A8A8,
  shown = 0xD8D8D8,
  cursor = 0x9FA8FF,
  mine = 0x202020,
  boom = 0xFF2020,
  flag = 0xE03030,
}

local NUM_COL = {
  [1] = 0x0000FF, [2] = 0x008000, [3] = 0xFF0000, [4] = 0x000080,
  [5] = 0x800000, [6] = 0x008080, [7] = 0x000000, [8] = 0x808080,
}

local seeded = false
local function seed()
  if not seeded then
    math.randomseed(math.floor(computer.uptime() * 1000) + os.time())
    seeded = true
  end
end

local function idx(x, y)
  return (y - 1) * GW + x
end

local function neighbors(x, y)
  local out = {}
  for dy = -1, 1 do
    for dx = -1, 1 do
      if not (dx == 0 and dy == 0) then
        local nx, ny = x + dx, y + dy
        if nx >= 1 and nx <= GW and ny >= 1 and ny <= GH then
          out[#out + 1] = { nx, ny }
        end
      end
    end
  end
  return out
end

local function newState()
  return {
    mine = {},          -- mine[i] = true se houver mina
    near = {},          -- near[i] = número de minas vizinhas
    open = {},          -- open[i] = célula revelada
    flag = {},          -- flag[i] = bandeira
    openCount = 0,      -- células reveladas que não são minas
    flagCount = 0,
    state = "ready",    -- ready | playing | won | lost
    cx = 1, cy = 1,     -- cursor do teclado
    startT = nil,
    finalSec = nil,
    boom = nil,         -- índice da mina que explodiu
  }
end

-- Sorteia as minas evitando a célula clicada e seus vizinhos
local function placeMines(s, sx, sy)
  seed()
  local placed = 0
  while placed < MINES do
    local x, y = math.random(1, GW), math.random(1, GH)
    local i = idx(x, y)
    local nearSafe = math.abs(x - sx) <= 1 and math.abs(y - sy) <= 1
    if not s.mine[i] and not nearSafe then
      s.mine[i] = true
      placed = placed + 1
    end
  end

  for y = 1, GH do
    for x = 1, GW do
      local n = 0
      for _, p in ipairs(neighbors(x, y)) do
        if s.mine[idx(p[1], p[2])] then n = n + 1 end
      end
      s.near[idx(x, y)] = n
    end
  end
end

-- Revela a célula e, se for zero, espalha pelos vizinhos (flood fill)
local function floodOpen(s, sx, sy)
  local stack = { { sx, sy } }
  while #stack > 0 do
    local p = table.remove(stack)
    local x, y = p[1], p[2]
    local i = idx(x, y)
    if not s.open[i] and not s.flag[i] and not s.mine[i] then
      s.open[i] = true
      s.openCount = s.openCount + 1
      if s.near[i] == 0 then
        for _, q in ipairs(neighbors(x, y)) do
          if not s.open[idx(q[1], q[2])] then
            stack[#stack + 1] = q
          end
        end
      end
    end
  end
end

local function currentSec(s)
  if s.state == "playing" then
    return math.min(999, math.floor(computer.uptime() - s.startT))
  end
  return s.finalSec or 0
end

local function endGame(s, won)
  s.finalSec = currentSec(s)
  s.state = won and "won" or "lost"
end

local function reveal(s, x, y)
  if s.state == "won" or s.state == "lost" then return end
  local i = idx(x, y)
  if s.open[i] or s.flag[i] then return end

  if s.state == "ready" then
    placeMines(s, x, y)
    s.state = "playing"
    s.startT = computer.uptime()
  end

  if s.mine[i] then
    s.boom = i
    for k in pairs(s.mine) do s.open[k] = true end
    endGame(s, false)
    return
  end

  floodOpen(s, x, y)

  if s.openCount == GW * GH - MINES then
    for k in pairs(s.mine) do
      s.flag[k] = true
    end
    s.flagCount = MINES
    endGame(s, true)
  end
end

local function toggleFlag(s, x, y)
  if s.state == "won" or s.state == "lost" then return end
  local i = idx(x, y)
  if s.open[i] then return end
  if s.flag[i] then
    s.flag[i] = nil
    s.flagCount = s.flagCount - 1
  elseif s.flagCount < MINES then
    s.flag[i] = true
    s.flagCount = s.flagCount + 1
  end
end

local function restart(win)
  win.state = newState()
end

-- ---------------------------------------------------------------------------
-- Desenho
-- ---------------------------------------------------------------------------

local function drawCell(c, s, x, y)
  local i = idx(x, y)
  local lx = FX + (x - 1) * CELL
  local ly = FY + (y - 1)
  local bg = s.open[i] and COL.shown or COL.hidden
  local ch, fg = nil, COL.black

  if s.open[i] then
    if s.mine[i] then
      bg = (s.boom == i) and COL.boom or COL.shown
      ch, fg = "*", COL.mine
    elseif s.near[i] > 0 then
      ch, fg = tostring(s.near[i]), NUM_COL[s.near[i]]
    end
  elseif s.flag[i] then
    ch, fg = "F", COL.flag
  end

  -- Cursor do teclado: destaca células ainda fechadas
  if x == s.cx and y == s.cy and not s.open[i] then
    bg = COL.cursor
  end

  c.fill(lx, ly, CELL, 1, " ", fg, bg)
  if ch then
    c.set(lx, ly, ch, fg, bg)
  end
end

local function draw(win, c)
  local s = win.state

  c.fill(1, 1, c.width, c.height, " ", COL.black, COL.panel)
  c.text(1, 1, string.format(" Minas: %2d  Tempo: %3d  [R] novo",
    MINES - s.flagCount, currentSec(s)), COL.black, COL.panel)

  -- Moldura da grade
  local bottom = FY + GH
  c.fill(1, 2, c.width, 1, " ", COL.white, COL.border)
  c.fill(1, bottom, c.width, 1, " ", COL.white, COL.border)
  c.fill(1, 2, 1, bottom - 1, " ", COL.white, COL.border)
  c.fill(c.width, 2, 1, bottom - 1, " ", COL.white, COL.border)

  for y = 1, GH do
    for x = 1, GW do
      drawCell(c, s, x, y)
    end
  end

  -- Mensagem de estado na última linha
  local msg = ""
  if s.state == "won" then
    msg = "VOCÊ VENCEU!"
  elseif s.state == "lost" then
    msg = "BOOM! Clique no cabeçalho ou tecle R"
  end
  if msg ~= "" then
    c.text(FX, c.height, msg, COL.black, COL.panel)
  end
end

-- ---------------------------------------------------------------------------
-- Entrada
-- ---------------------------------------------------------------------------

-- Converte coordenadas locais em célula da grade (ou nil)
local function cellAt(lx, ly)
  if lx < FX or lx >= FX + GW * CELL then return nil end
  if ly < FY or ly >= FY + GH then return nil end
  local x = math.floor((lx - FX) / CELL) + 1
  local y = ly - FY + 1
  return x, y
end

local function touch(win, lx, ly, button)
  -- Cabeçalho: reinicia
  if ly == 1 then
    restart(win)
    return
  end

  local x, y = cellAt(lx, ly)
  if not x then return end

  local s = win.state
  s.cx, s.cy = x, y
  if button == 1 then
    toggleFlag(s, x, y)
  else
    reveal(s, x, y)
  end
end

local function key(win, char, code)
  local s = win.state
  local ch = ""
  if char and char > 31 and char < 127 then
    ch = string.char(char):lower()
  end

  if code == 200 then         -- cima
    s.cy = math.max(1, s.cy - 1)
  elseif code == 208 then     -- baixo
    s.cy = math.min(GH, s.cy + 1)
  elseif code == 203 then     -- esquerda
    s.cx = math.max(1, s.cx - 1)
  elseif code == 205 then     -- direita
    s.cx = math.min(GW, s.cx + 1)
  elseif char == 32 or char == 13 then   -- Espaço ou Enter: revela
    reveal(s, s.cx, s.cy)
  elseif ch == "f" then
    toggleFlag(s, s.cx, s.cy)
  elseif ch == "r" then
    restart(win)
  end
end

-- Atualiza o cronômetro uma vez por segundo
local function tick(win)
  local s = win.state
  if s.state ~= "playing" then return false end
  local sec = currentSec(s)
  if sec ~= s.shownSec then
    s.shownSec = sec
    return true
  end
  return false
end

local function onOpen(win)
  win.state = newState()
end

function M.window()
  return {
    title = "Minas",
    w = 36,     -- interior 34 x 14: cabe a grade 16x10 com moldura e status
    h = 16,
    app = {
      onOpen = onOpen,
      draw = draw,
      touch = touch,
      key = key,
      tick = tick,
    },
  }
end

return M
