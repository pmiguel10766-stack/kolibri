-- /kolibri/apps/snake.lua
-- Jogo Snake dentro de uma janela do wm.lua.
-- Controles: setas ou WASD. Após o Game Over, R (ou um clique) reinicia.
-- O tempo usa computer.uptime(), e o avanço é feito por wm.tick(), para não
-- travar o resto do sistema.
--
-- Uso: wm.open(require("apps.snake").window())

local computer = require("computer")

local M = {}

local GW, GH = 20, 12          -- grade em células
local FX, FY = 2, 3            -- origem da grade no interior da janela (local)
local BASE_INTERVAL = 0.16     -- segundos por passo no início
local MIN_INTERVAL = 0.06      -- passo mais rápido possível

local COL = {
  black = 0x000000,
  white = 0xFFFFFF,
  panel = 0xC0C0C0,
  border = 0x404040,
  grid = 0x14301C,
  body = 0x2EA043,
  head = 0x9CFF57,
  food = 0xE03030,
}

local best = 0                 -- recorde da sessão
local seeded = false

local function seed()
  if not seeded then
    math.randomseed(math.floor(computer.uptime() * 1000) + os.time())
    seeded = true
  end
end

local function interval(score)
  return math.max(MIN_INTERVAL, BASE_INTERVAL - score * 0.004)
end

local function occupied(s, x, y)
  for _, p in ipairs(s.snake) do
    if p.x == x and p.y == y then return true end
  end
  return false
end

local function placeFood(s)
  for _ = 1, 200 do
    local x, y = math.random(1, GW), math.random(1, GH)
    if not occupied(s, x, y) then
      s.food = { x = x, y = y }
      return
    end
  end
  -- Grade quase cheia: procura a primeira célula livre
  for y = 1, GH do
    for x = 1, GW do
      if not occupied(s, x, y) then
        s.food = { x = x, y = y }
        return
      end
    end
  end
  s.food = nil  -- nenhuma célula livre sobrou
end

local function reset(win)
  seed()
  local s = {
    snake = { { x = 10, y = 6 }, { x = 9, y = 6 }, { x = 8, y = 6 } },
    dx = 1, dy = 0,     -- direção aplicada no último passo
    ndx = 1, ndy = 0,   -- direção pedida pelo jogador (vale no próximo passo)
    score = 0,
    alive = true,
    last = nil,
  }
  win.state = s
  placeFood(s)
  win.app.rate = BASE_INTERVAL / 2
end

-- Avança uma célula. Marca Game Over se bater na parede ou no próprio corpo.
local function step(win)
  local s = win.state
  s.dx, s.dy = s.ndx, s.ndy

  local head = s.snake[1]
  local nx, ny = head.x + s.dx, head.y + s.dy
  local eat = s.food ~= nil and nx == s.food.x and ny == s.food.y
  local dead = nx < 1 or nx > GW or ny < 1 or ny > GH

  if not dead then
    -- Ao andar, a cauda sai da frente; ao comer, ela fica
    local limit = eat and #s.snake or (#s.snake - 1)
    for i = 1, limit do
      local p = s.snake[i]
      if p.x == nx and p.y == ny then
        dead = true
        break
      end
    end
  end

  if dead then
    s.alive = false
    best = math.max(best, s.score)
    win.app.rate = 1   -- sem precisar de passos rápidos com o jogo parado
    return
  end

  table.insert(s.snake, 1, { x = nx, y = ny })
  if eat then
    s.score = s.score + 1
    placeFood(s)
  else
    table.remove(s.snake)
  end
end

-- Pede uma direção. Ignora a volta de 180° sobre a direção atual.
local function setDir(s, dx, dy)
  if dx == -s.dx and dy == -s.dy then return end
  s.ndx, s.ndy = dx, dy
end

-- ---------------------------------------------------------------------------
-- Ciclo do wm: avança o jogo pelo tempo decorrido
-- ---------------------------------------------------------------------------

local function tick(win)
  local s = win.state
  if not s or not s.alive then return false end

  -- Janela minimizada: pausa e não acumula passos
  if win.minimized then
    s.last = nil
    return false
  end

  local now = computer.uptime()
  if not s.last then
    s.last = now
    return false
  end

  local iv = interval(s.score)
  win.app.rate = iv / 2          -- pede ao desktop um ciclo mais curto que o passo

  local changed = false
  local n = 0
  while now - s.last >= iv and n < 2 and s.alive do
    s.last = s.last + iv
    n = n + 1
    step(win)
    changed = true
  end

  -- Evita uma rajada de passos depois de uma pausa longa
  if now - s.last > iv * 3 then
    s.last = now
  end
  return changed
end

-- ---------------------------------------------------------------------------
-- Desenho
-- ---------------------------------------------------------------------------

local function drawCell(c, gx, gy, color)
  -- Cada célula ocupa 2 colunas para ficar aproximadamente quadrada
  c.fill(FX + (gx - 1) * 2, FY + (gy - 1), 2, 1, " ", COL.white, color)
end

local function draw(win, c)
  local s = win.state

  c.fill(1, 1, c.width, c.height, " ", COL.black, COL.panel)
  c.text(1, 1, string.format(" Pontos: %3d   Recorde: %3d", s.score, best), COL.black, COL.panel)

  -- Moldura da grade (a grade ocupa exatamente o interior restante)
  local bottom = FY + GH
  c.fill(1, 2, c.width, 1, " ", COL.white, COL.border)
  c.fill(1, bottom, c.width, 1, " ", COL.white, COL.border)
  c.fill(1, 2, 1, bottom - 1, " ", COL.white, COL.border)
  c.fill(c.width, 2, 1, bottom - 1, " ", COL.white, COL.border)

  -- Fundo da grade
  c.fill(FX, FY, GW * 2, GH, " ", COL.white, COL.grid)

  -- Comida
  if s.food then
    drawCell(c, s.food.x, s.food.y, COL.food)
  end

  -- Cobra: corpo da cauda para a cabeça, cabeça por último
  for i = #s.snake, 2, -1 do
    drawCell(c, s.snake[i].x, s.snake[i].y, COL.body)
  end
  drawCell(c, s.snake[1].x, s.snake[1].y, COL.head)

  -- Tela de Game Over
  if not s.alive then
    local mid = FY + math.floor(GH / 2) - 1
    local t1 = " FIM DE JOGO "
    local t2 = " R: reiniciar  |  clique "
    c.text(FX + math.floor((GW * 2 - #t1) / 2), mid, t1, COL.white, COL.black)
    c.text(FX + math.floor((GW * 2 - #t2) / 2), mid + 1, t2, COL.white, COL.black)
  end
end

-- ---------------------------------------------------------------------------
-- Entrada
-- ---------------------------------------------------------------------------

local function key(win, char, code)
  local s = win.state
  local ch = ""
  if char and char > 31 and char < 127 then
    ch = string.char(char):lower()
  end

  if code == 200 or ch == "w" then
    setDir(s, 0, -1)
  elseif code == 208 or ch == "s" then
    setDir(s, 0, 1)
  elseif code == 203 or ch == "a" then
    setDir(s, -1, 0)
  elseif code == 205 or ch == "d" then
    setDir(s, 1, 0)
  elseif ch == "r" and not s.alive then
    reset(win)
  end
end

local function touch(win, lx, ly, button)
  if not win.state.alive and button == 0 then
    reset(win)
  end
end

local function onOpen(win)
  reset(win)
end

function M.window()
  return {
    title = "Snake",
    w = 44,     -- interior 42 x 15: cabe a grade 20x12 com moldura
    h = 17,
    app = {
      onOpen = onOpen,
      draw = draw,
      touch = touch,
      key = key,
      tick = tick,
      rate = BASE_INTERVAL / 2,
    },
  }
end

return M
