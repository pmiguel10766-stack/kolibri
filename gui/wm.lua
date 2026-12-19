-- /kolibri/gui/wm.lua
-- Gerenciador de janelas (Fase 3A).
-- Janelas com barra de título (azul = focada, cinza = inativa), botões _ e X,
-- arraste pela barra, z-order por clique, minimizar/restaurar e despacho de
-- eventos somente para a janela em foco, com coordenadas locais.
--
-- Contrato de um app (tabela em open({ app = ... })):
--   app.onOpen(win)                  opcional, ao abrir
--   app.onClose(win)                 opcional, ao fechar
--   app.draw(win, canvas)            desenha o conteúdo em coordenadas locais
--   app.touch(win, lx, ly, button)   clique no conteúdo (lx, ly locais)
--   app.key(win, char, code)         tecla (só com a janela em foco)
--   app.scroll(win, lx, ly, delta)   rolagem do mouse
--   app.tick(win) -> bool            chamado periodicamente; true = redesenhar
--
-- Coordenadas locais: (1,1) é o canto superior esquerdo do interior da janela.
-- O canvas recorta tudo que cair fora do interior.

local unicode = require("unicode")

local M = {}

local C = {
  black = 0x000000,
  white = 0xFFFFFF,
  winBg = 0xC0C0C0,
  titleOn = 0x0000AA,
  titleOff = 0x808080,
  btnBg = 0xC0C0C0,
}

local windows = {}     -- ordem de empilhamento: o último é o de cima
local focused = nil
local dragging = nil   -- { win, dx, dy }
local areaW, areaH = 80, 24
local nextId = 1
local cascade = 0

-- ---------------------------------------------------------------------------
-- Área e posição
-- ---------------------------------------------------------------------------

-- Área útil do desktop (sem a barra de tarefas). Chamar antes de abrir janelas.
function M.setArea(w, h)
  areaW, areaH = w, h
end

local function clampPos(win, x, y)
  local maxX = math.max(1, areaW - win.w + 1)
  local maxY = math.max(1, areaH - win.h + 1)
  return math.max(1, math.min(x, maxX)), math.max(1, math.min(y, maxY))
end

local function topVisible()
  for i = #windows, 1, -1 do
    if not windows[i].minimized then
      return windows[i]
    end
  end
  return nil
end

local function detach(win)
  for i, w in ipairs(windows) do
    if w == win then
      table.remove(windows, i)
      break
    end
  end
end

-- Traz a janela para frente e dá foco a ela
local function raise(win)
  detach(win)
  windows[#windows + 1] = win
  focused = win
end

-- ---------------------------------------------------------------------------
-- Abrir, fechar, minimizar, restaurar
-- ---------------------------------------------------------------------------

-- spec: { title, w, h, x?, y?, app }
function M.open(spec)
  cascade = cascade + 1
  local off = cascade % 6
  local win = {
    id = nextId,
    title = spec.title or "Window",
    w = spec.w or 40,
    h = spec.h or 15,
    app = spec.app or {},
    state = {},
    minimized = false,
  }
  nextId = nextId + 1

  local x = spec.x or (6 + off * 3)
  local y = spec.y or (3 + off * 2)
  win.x, win.y = clampPos(win, x, y)

  windows[#windows + 1] = win
  focused = win

  if win.app.onOpen then
    win.app.onOpen(win)
  end
  return win
end

function M.close(win)
  detach(win)
  if win.app.onClose then
    win.app.onClose(win)
  end
  if focused == win then
    focused = topVisible()
  end
  if dragging and dragging.win == win then
    dragging = nil
  end
end

function M.minimize(win)
  win.minimized = true
  if focused == win then
    focused = topVisible()
  end
  if dragging and dragging.win == win then
    dragging = nil
  end
end

function M.restore(win)
  win.minimized = false
  raise(win)
end

-- Usado pelos botões da barra de tarefas
function M.toggle(win)
  if win.minimized then
    M.restore(win)
  elseif focused == win then
    M.minimize(win)
  else
    raise(win)
  end
end

function M.focused()
  return focused
end

-- Lista de janelas em ordem de abertura (cópia)
function M.list()
  local out = {}
  for i, w in ipairs(windows) do out[i] = w end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- Dados para os botões da barra de tarefas
function M.taskButtons()
  local out = {}
  for _, w in ipairs(M.list()) do
    out[#out + 1] = {
      win = w,
      label = w.title,
      active = (w == focused and not w.minimized),
    }
  end
  return out
end

-- ---------------------------------------------------------------------------
-- Canvas: API de desenho local que recorta no interior da janela
-- ---------------------------------------------------------------------------

local function makeCanvas(win, buf)
  local ox, oy = win.x + 1, win.y + 1
  local iw, ih = win.w - 2, win.h - 2
  local c = { width = iw, height = ih }

  function c.set(lx, ly, ch, f, b)
    if lx < 1 or ly < 1 or lx > iw or ly > ih then return end
    buf:set(ox + lx - 1, oy + ly - 1, ch, f, b)
  end

  function c.text(lx, ly, s, f, b)
    local n = unicode.len(s)
    for k = 1, n do
      c.set(lx + k - 1, ly, unicode.sub(s, k, k), f, b)
    end
  end

  function c.fill(lx, ly, w, h, ch, f, b)
    local x1, y1 = math.max(1, lx), math.max(1, ly)
    local x2, y2 = math.min(iw, lx + w - 1), math.min(ih, ly + h - 1)
    for yy = y1, y2 do
      for xx = x1, x2 do
        buf:set(ox + xx - 1, oy + yy - 1, ch, f, b)
      end
    end
  end

  return c
end

-- ---------------------------------------------------------------------------
-- Desenho
-- ---------------------------------------------------------------------------

local function drawWindow(win, buf)
  local x, y, w, h = win.x, win.y, win.w, win.h
  local tbg = (win == focused) and C.titleOn or C.titleOff

  -- Corpo e borda simples
  buf:fill(x, y, w, h, " ", C.black, C.winBg)
  buf:box(x, y, w, h, "single", C.black, C.winBg)

  -- Barra de título
  buf:fill(x + 1, y, w - 2, 1, " ", C.white, tbg)
  buf:set(x, y, "┌", C.white, tbg)
  buf:set(x + w - 1, y, "┐", C.white, tbg)

  local maxT = math.max(0, w - 10)
  local title = win.title
  if unicode.len(title) > maxT then
    title = unicode.sub(title, 1, maxT)
  end
  buf:text(x + 2, y, title, C.white, tbg)

  -- Botões: _ (minimizar) e X (fechar)
  buf:text(x + w - 8, y, " _ ", C.black, C.btnBg)
  buf:text(x + w - 4, y, " X ", C.black, C.btnBg)

  -- Conteúdo do app
  if win.app.draw then
    win.app.draw(win, makeCanvas(win, buf))
  end
end

-- Desenha todas as janelas visíveis, do fundo para o topo
function M.draw(buf)
  for _, win in ipairs(windows) do
    if not win.minimized then
      drawWindow(win, buf)
    end
  end
end

-- ---------------------------------------------------------------------------
-- Eventos
-- ---------------------------------------------------------------------------

local function hitWindow(x, y)
  for i = #windows, 1, -1 do
    local win = windows[i]
    if not win.minimized
      and x >= win.x and x <= win.x + win.w - 1
      and y >= win.y and y <= win.y + win.h - 1 then
      return win
    end
  end
  return nil
end

-- Clique (touch) de tela. Retorna true se uma janela tratou o clique.
function M.touch(x, y, button)
  local win = hitWindow(x, y)
  if not win then return false end

  raise(win)

  local rel = x - win.x    -- coluna relativa (0 = borda esquerda)
  local ly = y - win.y     -- linha relativa (0 = barra de título)

  if ly == 0 then
    -- Botão X: colunas w-4 a w-2
    if rel >= win.w - 4 and rel <= win.w - 2 then
      M.close(win)
    -- Botão _: colunas w-8 a w-6
    elseif rel >= win.w - 8 and rel <= win.w - 6 then
      M.minimize(win)
    -- Resto da barra: inicia o arraste (botão esquerdo)
    elseif button == 0 then
      dragging = { win = win, dx = rel, dy = ly }
    end
    return true
  end

  -- Borda: só traz para frente
  if rel == 0 or rel == win.w - 1 or ly == win.h - 1 then
    return true
  end

  -- Conteúdo: coordenadas locais do interior
  if win.app.touch then
    win.app.touch(win, rel, ly, button)
  end
  return true
end

-- Movimento com o botão pressionado. Retorna true se a janela mudou de lugar.
function M.drag(x, y)
  if not dragging then return false end
  local win = dragging.win
  local nx, ny = clampPos(win, x - dragging.dx, y - dragging.dy)
  if nx ~= win.x or ny ~= win.y then
    win.x, win.y = nx, ny
    return true
  end
  return false
end

-- Fim do arraste (evento "drop")
function M.drop()
  dragging = nil
end

-- Rolagem do mouse sobre uma janela
function M.scroll(x, y, delta)
  local win = hitWindow(x, y)
  if win and win.app.scroll then
    win.app.scroll(win, x - win.x, y - win.y, delta)
    return true
  end
  return false
end

-- Teclas vão só para a janela em foco
function M.key(char, code)
  if focused and focused.app.key then
    focused.app.key(focused, char, code)
    return true
  end
  return false
end

-- Chamado a cada ciclo do desktop. Retorna true se algum app pediu redesenho.
function M.tick()
  local changed = false
  for _, win in ipairs(windows) do
    if win.app.tick and win.app.tick(win) then
      changed = true
    end
  end
  return changed
end

return M
