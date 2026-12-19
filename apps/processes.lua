-- /kolibri/apps/processes.lua
-- App "Processes" (teste do wm.lua): lista as janelas abertas, mostra a
-- memória real do OpenComputers e permite fechar a janela selecionada.
--
-- Uso: wm.open(require("apps.processes").window())

local computer = require("computer")
local wm = require("gui.wm")

local M = {}

local C = {
  black = 0x000000,
  white = 0xFFFFFF,
  bg = 0xC0C0C0,
  sel = 0x0000AA,
}

local LIST_TOP = 7                       -- primeira linha da lista (local)
local KILL_TEXT = " [ Fechar janela ] "  -- botão na última linha do interior

local function kb(n)
  return math.floor(n / 1024)
end

local function stateOf(win)
  if win.minimized then return "minimizada" end
  if wm.focused() == win then return "em foco" end
  return "segundo plano"
end

local function killSelected(win)
  local list = wm.list()
  local target = list[win.state.sel or 0]
  if target then
    wm.close(target)
  end
end

local function onOpen(win)
  win.state.sel = 1
end

local function draw(win, c)
  c.fill(1, 1, c.width, c.height, " ", C.black, C.bg)

  -- Memória (valores reais do computador)
  local total, free = computer.totalMemory(), computer.freeMemory()
  local used = total - free
  local pct = math.floor(used * 100 / total)

  c.text(1, 1, string.format("Memória total: %d KB", kb(total)), C.black, C.bg)
  c.text(1, 2, string.format("Em uso: %d KB (%d%%)", kb(used), pct), C.black, C.bg)
  c.text(1, 3, string.format("Livre: %d KB", kb(free)), C.black, C.bg)

  -- Barra de uso
  local barW = c.width - 2
  local filled = math.floor(barW * pct / 100)
  c.set(1, 4, "[", C.black, C.bg)
  c.fill(2, 4, barW, 1, "░", C.black, C.bg)
  c.fill(2, 4, filled, 1, "█", C.sel, C.bg)
  c.set(barW + 2, 4, "]", C.black, C.bg)

  -- Lista de janelas
  c.text(1, 6, "ID  Janela               Estado", C.black, C.bg)

  local list = wm.list()
  local maxRows = c.height - LIST_TOP - 1   -- sobra uma linha para o botão
  if win.state.sel and win.state.sel > #list then
    win.state.sel = #list
  end

  for i = 1, math.min(#list, maxRows) do
    local w = list[i]
    local row = LIST_TOP + i - 1
    local fg, bg = C.black, C.bg
    if win.state.sel == i then
      fg, bg = C.white, C.sel
    end
    c.fill(1, row, c.width, 1, " ", fg, bg)
    local name = w.title:sub(1, 18)
    c.text(1, row, string.format("%-3d %-18s %s", w.id, name, stateOf(w)), fg, bg)
  end

  -- Botão fechar
  c.text(1, c.height, KILL_TEXT, C.white, C.sel)
end

local function touch(win, lx, ly, button)
  if button ~= 0 then return end

  local maxRows = (win.h - 2) - LIST_TOP - 1
  if ly >= LIST_TOP and ly < LIST_TOP + maxRows then
    local i = ly - LIST_TOP + 1
    if i <= #wm.list() then
      win.state.sel = i
    end
  end

  -- Clique no botão "Fechar janela"
  if ly == win.h - 2 and lx >= 1 and lx <= #KILL_TEXT then
    killSelected(win)
  end
end

local function key(win, char, code)
  local n = #wm.list()
  if code == 200 then         -- seta para cima
    win.state.sel = math.max(1, (win.state.sel or 1) - 1)
  elseif code == 208 then     -- seta para baixo
    win.state.sel = math.min(n, (win.state.sel or 1) + 1)
  elseif code == 211 then     -- Delete: fecha a selecionada
    killSelected(win)
  end
end

-- Pede redesenho só quando a memória ou a lista de janelas mudou
local function tick(win)
  local focusedId = wm.focused() and wm.focused().id or 0
  local stamp = computer.freeMemory() .. ":" .. #wm.list() .. ":" .. focusedId
  if stamp ~= win.state.stamp then
    win.state.stamp = stamp
    return true
  end
  return false
end

function M.window()
  return {
    title = "Processes",
    w = 46,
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
