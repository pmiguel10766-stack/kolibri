-- /kolibri/apps/fifteen.lua
-- Quebra-cabeça 15 dentro de uma janela do wm.lua.
-- Objetivo: deixar as peças em ordem de 1 a 15, com o espaço vazio no canto
-- inferior direito.
-- Mouse: clique numa peça ao lado do vazio para deslizá-la.
-- Teclado: setas movem o vazio (a peça vizinha desliza para ele); R embaralha de novo.
-- O embaralhamento é feito com movimentos legais, então o jogo sempre tem solução.
--
-- Uso: wm.open(require("apps.fifteen").window())

local computer = require("computer")

local M = {}

local N = 4                    -- grade 4x4
local TW, TH = 8, 3            -- largura e altura de cada célula (com 1 coluna e 1 linha de folga)
local FX, FY = 2, 2            -- origem da grade no interior da janela (local)
local SHUFFLE_MOVES = 300

local COL = {
  black = 0x000000,
  white = 0xFFFFFF,
  panel = 0xC0C0C0,
  field = 0x202020,
  tile = 0x3A6EA5,
  tileOk = 0x3A7D44,   -- peça já no lugar certo
}

local seeded = false
local function seed()
  if not seeded then
    math.randomseed(math.floor(computer.uptime() * 1000) + os.time())
    seeded = true
  end
end

local function idx(r, c)
  return (r - 1) * N + c
end

local function isSolved(b)
  for i = 1, N * N - 1 do
    if b[i] ~= i then return false end
  end
  return b[N * N] == 0
end

-- Cria um tabuleiro embaralhado com movimentos legais (sempre solucionável)
local function newBoard()
  local b
  local br, bc
  repeat
    b = {}
    for i = 1, N * N - 1 do b[i] = i end
    b[N * N] = 0
    br, bc = N, N
    local last = nil
    for _ = 1, SHUFFLE_MOVES do
      local opts = {}
      for _, d in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
        local nr, nc = br + d[1], bc + d[2]
        local inside = nr >= 1 and nr <= N and nc >= 1 and nc <= N
        local undo = last and d[1] == -last[1] and d[2] == -last[2]
        if inside and not undo then
          opts[#opts + 1] = d
        end
      end
      local d = opts[math.random(#opts)]
      local nr, nc = br + d[1], bc + d[2]
      b[idx(br, bc)], b[idx(nr, nc)] = b[idx(nr, nc)], b[idx(br, bc)]
      br, bc = nr, nc
      last = d
    end
  until not isSolved(b)
  return b, br, bc
end

local function newState()
  seed()
  local b, br, bc = newBoard()
  return {
    b = b,
    br = br, bc = bc,       -- posição do espaço vazio
    moves = 0,
    started = false,
    startT = nil,
    finalSec = nil,
    solved = false,
    shownSec = -1,
  }
end

local function currentSec(s)
  if s.solved then return s.finalSec or 0 end
  if s.started then
    return math.min(999, math.floor(computer.uptime() - s.startT))
  end
  return 0
end

-- Desliza a peça de (r, c) para o vazio, se for vizinha dele
local function tryMove(s, r, c)
  if s.solved then return end
  if r < 1 or r > N or c < 1 or c > N then return end
  if math.abs(r - s.br) + math.abs(c - s.bc) ~= 1 then return end

  local b = s.b
  b[idx(s.br, s.bc)] = b[idx(r, c)]
  b[idx(r, c)] = 0
  s.br, s.bc = r, c
  s.moves = s.moves + 1

  if not s.started then
    s.started = true
    s.startT = computer.uptime()
  end

  if isSolved(b) then
    s.solved = true
    s.finalSec = currentSec(s)
  end
end

local function restart(win)
  win.state = newState()
end

-- ---------------------------------------------------------------------------
-- Desenho
-- ---------------------------------------------------------------------------

local function draw(win, c)
  local s = win.state

  -- Cabeçalho
  c.fill(1, 1, c.width, 1, " ", COL.black, COL.panel)
  c.text(1, 1, string.format(" Movimentos: %3d   Tempo: %3d   [R] novo",
    s.moves, currentSec(s)), COL.black, COL.panel)

  -- Fundo da grade
  c.fill(FX, FY, N * TW, N * TH, " ", COL.white, COL.field)

  -- Peças
  for r = 1, N do
    for col = 1, N do
      local v = s.b[idx(r, col)]
      if v > 0 then
        local lx = FX + (col - 1) * TW
        local ly = FY + (r - 1) * TH
        local bg = (v == idx(r, col)) and COL.tileOk or COL.tile
        -- Peça com 1 coluna e 1 linha de folga à direita e embaixo
        c.fill(lx, ly, TW - 1, TH - 1, " ", COL.white, bg)
        local label = tostring(v)
        local tx = lx + math.floor((TW - 1 - #label) / 2)
        c.text(tx, ly, label, COL.white, bg)
      end
    end
  end

  -- Linha de status (última linha do interior)
  local msg
  if s.solved then
    msg = string.format("RESOLVIDO em %d movimentos!", s.moves)
  else
    msg = "Clique numa peça ao lado do vazio, ou use as setas."
  end
  c.text(FX, c.height, msg, COL.black, COL.panel)
end

-- ---------------------------------------------------------------------------
-- Entrada
-- ---------------------------------------------------------------------------

local function touch(win, lx, ly, button)
  -- Cabeçalho: embaralha de novo
  if ly == 1 then
    restart(win)
    return
  end

  if lx < FX or ly < FY then return end
  local col = math.floor((lx - FX) / TW) + 1
  local r = math.floor((ly - FY) / TH) + 1
  if col > N or r > N then return end

  tryMove(win.state, r, col)
end

local function key(win, char, code)
  local s = win.state
  local ch = ""
  if char and char > 31 and char < 127 then
    ch = string.char(char):lower()
  end

  -- Setas movem o vazio: a peça vizinha desliza para ele
  if code == 200 then         -- cima: a peça de baixo sobe
    tryMove(s, s.br + 1, s.bc)
  elseif code == 208 then     -- baixo: a peça de cima desce
    tryMove(s, s.br - 1, s.bc)
  elseif code == 203 then     -- esquerda: a peça da direita vai para a esquerda
    tryMove(s, s.br, s.bc + 1)
  elseif code == 205 then     -- direita: a peça da esquerda vai para a direita
    tryMove(s, s.br, s.bc - 1)
  elseif ch == "r" then
    restart(win)
  end
end

-- Atualiza o cronômetro uma vez por segundo enquanto o jogo está em andamento
local function tick(win)
  local s = win.state
  if not s.started or s.solved then return false end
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
    title = "15",
    w = 36,     -- interior 34 x 14: grade 32 x 12, cabeçalho e status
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
