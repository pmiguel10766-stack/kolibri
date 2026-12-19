-- /kolibri/desktop.lua
-- Fase 2: papel de parede em gradiente (meio-blocos), ícones nas laterais,
-- barra de tarefas, menu Start, menu de contexto e loop de eventos.
-- Usa o double buffer de /kolibri/gui/buffer.lua.

local event = require("event")
local computer = require("computer")
local buffer = require("gui.buffer")

local M = {}

local UPPER = "▀"
local CELL_W, CELL_H = 11, 4      -- tamanho de cada célula de ícone
local DOUBLE_CLICK = 0.5          -- segundos
local TOAST_TIME = 2.5            -- segundos de aviso na tela

local C = {
  white = 0xFFFFFF,
  black = 0x000000,
  taskbar = 0xC0C0C0,
  menuBtn = 0x2E9E2E,
  blue = 0x0000AA,
  lang = 0xA0A0A0,
  menuBg = 0xC0C0C0,
  toastBg = 0x202020,
}

-- Papéis de parede: cantos em RGB, interpolados bilinearmente
local WALLPAPERS = {
  { name = "Oliva",  tl = 0x3E8C7E, tr = 0x8A8C3C, bl = 0x4E8A5E, br = 0x3F7F8F },
  { name = "Oceano", tl = 0x1F4E7A, tr = 0x2F7AA0, bl = 0x18325C, br = 0x3F9AB0 },
  { name = "Areia",  tl = 0xB98B4B, tr = 0x8F6B3A, bl = 0xC9A66B, br = 0x6E5A3A },
}

local ICON_COLORS = {
  0x3A6EA5, 0xC0392B, 0x2E8B57, 0xB8860B,
  0x7B4EA3, 0x1A8C8C, 0xD35400, 0x566573,
}

-- Grupos de ícones: lado (left/right), topo/base (top/bottom) e colunas
local GROUPS = {
  { cols = 3, x = "left",  y = "top",    items = { "KFM", "EOLITE", "SHELL", "TINYPAD", "CALC", "ANIMAGE" } },
  { cols = 2, x = "right", y = "top",    items = { "MTDBG", "BOARD", "FASM", "DOCPACK" } },
  { cols = 2, x = "left",  y = "bottom", items = { "PIPES", "XONIX", "FLOOD-IT", "SUDOKU" } },
  { cols = 2, x = "right", y = "bottom", items = { "SNAKE", "MINE", "PONG", "15" } },
}

local START_ITEMS = { "Shell", "Processes", "Background", "Redraw", "Reboot", "Exit to OpenOS" }
local CONTEXT_ITEMS = {
  "Processes", "Themes", "Background", "Device setup", "Shell",
  "Redraw", "Snap to Grid", "Unfix the icons", "Add",
}

-- Estado
local gpu, buf
local W, H
local cache = { c = {}, f = {}, b = {} }  -- papel de parede pré-calculado
local icons = {}
local selected, lastIcon, lastIconTime
local wallIndex = 1
local snap = false
local lang = "En"
local menu = nil                 -- { items, x, y, w, h }
local toast = nil                -- { text, untilT }
local running = true
local lastMinute = ""
local TB = {}                    -- áreas clicáveis da barra de tarefas

-- ---------------------------------------------------------------------------
-- Utilidades
-- ---------------------------------------------------------------------------

local function bilerp(p, u, v)
  local top = buffer.mix(p.tl, p.tr, u)
  local bottom = buffer.mix(p.bl, p.br, u)
  return buffer.mix(top, bottom, v)
end

local function colorFor(name)
  local sum = 0
  for k = 1, #name do sum = sum + name:byte(k) end
  return ICON_COLORS[sum % #ICON_COLORS + 1]
end

local function clockString()
  return os.date("%H:%M")
end

local function showToast(text)
  toast = { text = text, untilT = computer.uptime() + TOAST_TIME }
end

-- ---------------------------------------------------------------------------
-- Papel de parede (calculado uma vez e guardado em cache)
-- ---------------------------------------------------------------------------

local function buildWallpaper()
  local p = WALLPAPERS[wallIndex]
  local dh = H - 1                       -- linhas do desktop (sem a barra)
  local pix = math.max(1, 2 * dh - 1)    -- total de "pixels" verticais - 1
  local uw = math.max(1, W - 1)
  for y = 1, dh do
    local vt = (2 * (y - 1)) / pix       -- pixel de cima da célula
    local vb = (2 * (y - 1) + 1) / pix   -- pixel de baixo da célula
    local base = (y - 1) * W
    for x = 1, W do
      local u = (x - 1) / uw
      local i = base + x
      cache.c[i] = UPPER
      cache.f[i] = bilerp(p, u, vt)
      cache.b[i] = bilerp(p, u, vb)
    end
  end
end

-- ---------------------------------------------------------------------------
-- Ícones
-- ---------------------------------------------------------------------------

local function computeIcons()
  icons = {}
  for _, g in ipairs(GROUPS) do
    local rows = math.ceil(#g.items / g.cols)
    local gridW, gridH = g.cols * CELL_W, rows * CELL_H
    local x0 = (g.x == "left") and 2 or (W - gridW)
    local y0 = (g.y == "top") and 2 or (H - gridH)
    for i, name in ipairs(g.items) do
      local col = (i - 1) % g.cols
      local row = (i - 1) // g.cols
      icons[#icons + 1] = {
        name = name,
        x = x0 + col * CELL_W,
        y = y0 + row * CELL_H,
        color = colorFor(name),
      }
    end
  end
end

local function iconAt(x, y)
  for _, ic in ipairs(icons) do
    if x >= ic.x and x < ic.x + CELL_W and y >= ic.y and y <= ic.y + 2 then
      return ic
    end
  end
  return nil
end

local function drawIcon(ic, isSel)
  -- Placeholder: bloco colorido 6x2 com a primeira letra
  local bx = ic.x + 2
  buf:fill(bx, ic.y, 6, 2, " ", C.white, ic.color)
  buf:set(bx + 2, ic.y, ic.name:sub(1, 1), C.white, ic.color)

  -- Rótulo centralizado logo abaixo
  local label = ic.name
  local lx = ic.x + math.floor((CELL_W - #label) / 2)
  local ly = ic.y + 2
  if isSel then
    buf:fill(ic.x, ly, CELL_W, 1, " ", C.white, C.blue)
    buf:text(lx, ly, label, C.white, C.blue)
  else
    -- Mantém o fundo do papel de parede atrás do texto
    for k = 1, #label do
      local x = lx + k - 1
      buf:set(x, ly, label:sub(k, k), C.white, cache.b[(ly - 1) * W + x])
    end
  end
end

-- ---------------------------------------------------------------------------
-- Barra de tarefas
-- ---------------------------------------------------------------------------

local function drawTaskbar()
  local y = H
  buf:fill(1, y, W, 1, " ", C.black, C.taskbar)

  -- Botão Menu (verde, à esquerda)
  TB.menu1, TB.menu2 = 2, 7
  buf:text(TB.menu1, y, " Menu ", C.white, C.menuBtn)

  -- Setas de redimensionar (decorativo)
  buf:text(9, y, " ^v ", C.white, C.blue)

  -- Relógio (azul, à direita)
  local clk = " " .. clockString() .. " "
  local clkX = W - #clk + 1
  buf:text(clkX, y, clk, C.white, C.blue)
  TB.clock1, TB.clock2 = clkX, W

  -- Seletor de idioma, à esquerda do relógio
  local langX = clkX - 5
  buf:text(langX, y, " " .. lang .. " ", C.black, C.lang)
  TB.lang1, TB.lang2 = langX, langX + 3
end

-- ---------------------------------------------------------------------------
-- Menus
-- ---------------------------------------------------------------------------

local function openMenu(items, x, y)
  local mw = 0
  for _, s in ipairs(items) do mw = math.max(mw, #s) end
  mw = mw + 4
  local mh = #items + 2
  x = math.max(1, math.min(x, W - mw + 1))
  y = math.max(1, math.min(y, H - mh))   -- a borda inferior fica acima da barra
  menu = { items = items, x = x, y = y, w = mw, h = mh }
end

local function drawMenu()
  local m = menu
  buf:fill(m.x, m.y, m.w, m.h, " ", C.black, C.menuBg)
  buf:box(m.x, m.y, m.w, m.h, "single", C.black, C.menuBg)
  for i, label in ipairs(m.items) do
    buf:text(m.x + 2, m.y + i, label, C.black, C.menuBg)
  end
end

-- ---------------------------------------------------------------------------
-- Ações dos menus
-- ---------------------------------------------------------------------------

local function pending(name)
  return function()
    showToast(name .. ": disponível na Fase 3")
  end
end

local ACTIONS = {}
for _, n in ipairs({ "Shell", "Processes", "Themes", "Device setup", "Unfix the icons", "Add" }) do
  ACTIONS[n] = pending(n)
end

ACTIONS["Background"] = function()
  wallIndex = wallIndex % #WALLPAPERS + 1
  buildWallpaper()
  showToast("Papel de parede: " .. WALLPAPERS[wallIndex].name)
end

ACTIONS["Redraw"] = function()
  buf:invalidate()   -- próximo flush reenvia a tela inteira
end

ACTIONS["Snap to Grid"] = function()
  snap = not snap
  showToast("Snap to grid: " .. (snap and "on" or "off"))
end

ACTIONS["Reboot"] = function()
  computer.shutdown(true)
end

ACTIONS["Exit to OpenOS"] = function()
  running = false
end

-- ---------------------------------------------------------------------------
-- Desenho
-- ---------------------------------------------------------------------------

local function drawToast()
  local tw = #toast.text + 4
  local x = math.max(1, math.floor((W - tw) / 2) + 1)
  local y = H - 2
  buf:fill(x, y, tw, 1, " ", C.white, C.toastBg)
  buf:text(x + 2, y, toast.text, C.white, C.toastBg)
end

-- Redesenha a tela inteira no buffer e envia só o que mudou para a GPU
local function render()
  local n = (H - 1) * W
  local cc, cf, cb = cache.c, cache.f, cache.b
  local bc, bf, bb = buf.chars, buf.fg, buf.bg
  for i = 1, n do
    bc[i] = cc[i]
    bf[i] = cf[i]
    bb[i] = cb[i]
  end
  for y = 1, H do buf.dirty[y] = true end

  for _, ic in ipairs(icons) do
    drawIcon(ic, ic == selected)
  end
  drawTaskbar()
  if toast then drawToast() end
  if menu then drawMenu() end

  buf:flush(gpu)
end

-- ---------------------------------------------------------------------------
-- Entrada
-- ---------------------------------------------------------------------------

local function onTouch(x, y, button)
  -- Botão direito: menu de contexto na área vazia
  if button == 1 then
    if y < H and not iconAt(x, y) then
      openMenu(CONTEXT_ITEMS, x, y)
    end
    render()
    return
  end

  -- Botão esquerdo com menu aberto: executa o item (se houver) e fecha
  if menu then
    local i = y - menu.y
    local item
    if x >= menu.x and x < menu.x + menu.w and i >= 1 and i <= #menu.items then
      item = menu.items[i]
    end
    menu = nil
    if item then
      (ACTIONS[item] or pending(item))()
    end
    render()
    return
  end

  -- Barra de tarefas
  if y == H then
    if x >= TB.menu1 and x <= TB.menu2 then
      openMenu(START_ITEMS, 1, H)
    elseif x >= TB.lang1 and x <= TB.lang2 then
      lang = (lang == "En") and "Pt" or "En"
    elseif x >= TB.clock1 and x <= TB.clock2 then
      showToast(os.date("%d/%m/%Y  %H:%M:%S"))
    end
    render()
    return
  end

  -- Ícones: clique simples seleciona, duplo clique avisa
  local ic = iconAt(x, y)
  if ic then
    local now = computer.uptime()
    if lastIcon == ic and (now - lastIconTime) <= DOUBLE_CLICK then
      showToast(ic.name .. ": disponível na Fase 3")
      lastIcon = nil
    else
      lastIcon = ic
      lastIconTime = now
    end
    selected = ic
  else
    selected = nil
    lastIcon = nil
  end
  render()
end

local function onKey(char, code)
  -- Esc: fecha o menu aberto ou sai do desktop
  if code == 1 then
    if menu then
      menu = nil
      render()
    else
      running = false
    end
    return
  end
  -- Ctrl+C: sai do desktop
  if char == 3 then
    running = false
  end
end

-- Loop principal. Recebe a gpu já configurada na resolução máxima.
function M.run(g)
  gpu = g
  W, H = gpu.getResolution()
  buf = buffer.new(W, H)

  computeIcons()
  buildWallpaper()
  lastMinute = clockString()
  render()

  while running do
    local name, _, a, b, c = event.pull(1)
    if name == "touch" then
      onTouch(a, b, c)
    elseif name == "key_down" then
      onKey(a, b)
    end

    -- Atualiza o relógio quando o minuto muda
    local nowMin = clockString()
    if nowMin ~= lastMinute then
      lastMinute = nowMin
      render()
    end

    -- Remove o aviso temporário quando expira
    if toast and computer.uptime() >= toast.untilT then
      toast = nil
      render()
    end
  end
end

return M
