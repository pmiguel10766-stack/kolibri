-- /kolibri/apps/pong.lua
-- Pong contra a IA dentro de uma janela do wm.lua.
-- Você controla a raquete da esquerda.
-- Controles: W/S ou setas para mover; clique na quadra para posicionar a raquete.
-- R reinicia. Vence quem fizer 7 pontos.
-- A física usa computer.uptime(), então a velocidade não depende do frame rate.
--
-- Uso: wm.open(require("apps.pong").window())

local computer = require("computer")

local M = {}

local FW, FH = 42, 15          -- tamanho da quadra (células)
local PH = 4                   -- altura das raquetes
local PAD_P, PAD_A = 2, 41     -- colunas das raquetes (jogador e IA)
local WIN_SCORE = 7
local BALL_SPEED = 22          -- células por segundo
local MAX_SPEED = 34
local AI_SPEED = 13            -- velocidade máxima da IA
local PLAYER_STEP = 2          -- células por tecla pressionada
local FRAME = 0.08             -- intervalo do ciclo de jogo (s)
local SERVE_DELAY = 1.0        -- pausa antes de cada saque (s)

local COL = {
  black = 0x000000,
  white = 0xFFFFFF,
  panel = 0xC0C0C0,
  field = 0x0B4D2B,
  line = 0x5FA37A,
  ball = 0xFFFF55,
}

local seeded = false
local function seed()
  if not seeded then
    math.randomseed(math.floor(computer.uptime() * 1000) + os.time())
    seeded = true
  end
end

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function newBall(dir)
  return {
    x = FW / 2 + 0.5,
    y = FH / 2 + 0.5,
    vx = dir * BALL_SPEED,
    vy = (math.random() * 2 - 1) * 6,
  }
end

local function newState()
  seed()
  return {
    pY = (FH - PH) / 2 + 1,     -- topo da raquete do jogador (célula)
    aY = (FH - PH) / 2 + 1,     -- topo da raquete da IA
    pS = 0,
    aS = 0,
    ball = newBall(math.random(2) == 1 and 1 or -1),
    state = "serve",            -- serve | play | over
    serveT = computer.uptime() + SERVE_DELAY,
    aiErr = 0,                  -- erro de mira da IA (deixa ela falível)
    last = nil,
  }
end

local function reset(win)
  win.state = newState()
  win.app.rate = FRAME
end

-- Coloca a bola no centro e agenda o saque (dir: -1 vai para a esquerda)
local function serve(s, dir)
  s.ball = newBall(dir)
  s.state = "serve"
  s.serveT = computer.uptime() + SERVE_DELAY
  s.aiErr = math.random() * 4 - 2
end

local function checkOver(s)
  if s.pS >= WIN_SCORE or s.aS >= WIN_SCORE then
    s.state = "over"
    return true
  end
  return false
end

-- Um passo de física com dt segundos
local function update(win, dt)
  local s = win.state
  local b = s.ball

  b.x = b.x + b.vx * dt
  b.y = b.y + b.vy * dt

  -- Paredes de cima e de baixo (reflexão)
  if b.y < 1 then
    b.y = 2 - b.y
    b.vy = -b.vy
  elseif b.y > FH then
    b.y = 2 * FH - b.y
    b.vy = -b.vy
  end

  -- Raquete do jogador (à esquerda)
  if b.vx < 0 and b.x <= PAD_P + 1 then
    if b.y >= s.pY - 0.5 and b.y <= s.pY + PH - 0.5 then
      b.x = PAD_P + 1
      b.vx = math.min(MAX_SPEED, -b.vx * 1.05)
      -- O ângulo depende de onde a bola bateu na raquete
      b.vy = (b.y - (s.pY + PH / 2 - 0.5)) * 7
    end
  end

  -- Raquete da IA (à direita)
  if b.vx > 0 and b.x >= PAD_A - 1 then
    if b.y >= s.aY - 0.5 and b.y <= s.aY + PH - 0.5 then
      b.x = PAD_A - 1
      b.vx = -math.min(MAX_SPEED, b.vx * 1.05)
      b.vy = (b.y - (s.aY + PH / 2 - 0.5)) * 7
    end
  end

  -- Pontos: quem perdeu recebe o próximo saque
  if b.x < 1 then
    s.aS = s.aS + 1
    if not checkOver(s) then serve(s, -1) end
  elseif b.x > FW then
    s.pS = s.pS + 1
    if not checkOver(s) then serve(s, 1) end
  end

  -- IA: segue a bola com velocidade limitada e um pequeno erro de mira
  local target = b.y - PH / 2 + s.aiErr
  local step = AI_SPEED * dt
  if b.vx < 0 then step = step * 0.5 end   -- relaxa quando a bola vai para o lado do jogador
  local d = clamp(target - s.aY, -step, step)
  s.aY = clamp(s.aY + d, 1, FH - PH + 1)
end

-- ---------------------------------------------------------------------------
-- Ciclo do wm: avança o jogo
-- ---------------------------------------------------------------------------

local function tick(win)
  local s = win.state
  if s.state == "over" then
    win.app.rate = 1       -- jogo parado: não precisa de ciclos rápidos
    return false
  end

  -- Janela minimizada: pausa
  if win.minimized then
    s.last = nil
    return false
  end

  local now = computer.uptime()
  if not s.last then
    s.last = now
    return false
  end
  local dt = math.min(now - s.last, 0.2)   -- limita o passo após pausas longas
  s.last = now

  if s.state == "serve" then
    if now >= s.serveT then
      s.state = "play"
    end
    return true
  end

  update(win, dt)
  return true
end

-- ---------------------------------------------------------------------------
-- Desenho
-- ---------------------------------------------------------------------------

local function draw(win, c)
  local s = win.state

  -- Linha de placar (linha 1)
  c.fill(1, 1, c.width, 1, " ", COL.black, COL.panel)
  c.text(1, 1, string.format(" Você %d x %d IA   W/S ou setas   R: novo", s.pS, s.aS),
    COL.black, COL.panel)

  -- Quadra (linhas 2 a FH+1)
  c.fill(1, 2, FW, FH, " ", COL.white, COL.field)

  -- Linha central tracejada
  for fy = 1, FH do
    if fy % 2 == 1 then
      c.set(FW // 2, fy + 1, "│", COL.line, COL.field)
    end
  end

  -- Raquetes
  local py = math.floor(s.pY + 0.5)
  local ay = math.floor(s.aY + 0.5)
  for k = 0, PH - 1 do
    c.set(PAD_P, py + k + 1, " ", COL.white, COL.white)
    c.set(PAD_A, ay + k + 1, " ", COL.white, COL.white)
  end

  -- Bola
  local bx = clamp(math.floor(s.ball.x + 0.5), 1, FW)
  local by = clamp(math.floor(s.ball.y + 0.5), 1, FH)
  c.set(bx, by + 1, " ", COL.ball, COL.ball)

  -- Mensagem de fim de jogo
  if s.state == "over" then
    local msg = (s.pS > s.aS) and " VOCÊ VENCEU! " or " A IA VENCEU! "
    local mx = math.floor((FW - #msg) / 2) + 1
    c.text(mx, 8, msg, COL.white, COL.black)
    c.text(mx, 9, " R: jogar de novo ", COL.white, COL.black)
  end
end

-- ---------------------------------------------------------------------------
-- Entrada
-- ---------------------------------------------------------------------------

local function touch(win, lx, ly, button)
  local s = win.state
  if s.state == "over" then
    if button == 0 then reset(win) end
    return
  end
  -- Clique na quadra: centraliza a raquete do jogador na altura do clique
  local fy = ly - 1
  if fy >= 1 and fy <= FH then
    s.pY = clamp(fy - PH / 2, 1, FH - PH + 1)
  end
end

local function key(win, char, code)
  local s = win.state
  local ch = ""
  if char and char > 31 and char < 127 then
    ch = string.char(char):lower()
  end

  if ch == "r" then
    reset(win)
  elseif code == 200 or ch == "w" then
    s.pY = clamp(s.pY - PLAYER_STEP, 1, FH - PH + 1)
  elseif code == 208 or ch == "s" then
    s.pY = clamp(s.pY + PLAYER_STEP, 1, FH - PH + 1)
  end
end

local function onOpen(win)
  win.state = newState()
end

function M.window()
  return {
    title = "Pong",
    w = 44,       -- interior 42 x 16: placar + quadra 42 x 15
    h = 18,
    app = {
      onOpen = onOpen,
      draw = draw,
      touch = touch,
      key = key,
      tick = tick,
      rate = FRAME,
    },
  }
end

return M
