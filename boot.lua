-- /kolibri/boot.lua
-- Tela de boot no estilo KolibriOS: fundo azul, borda dupla, opções por teclado
-- e progresso "Loading diskette". Retorna M.settings com as opções escolhidas.

local event = require("event")
local computer = require("computer")
local buffer = require("gui.buffer")

local M = {}

local BLUE = 0x0000AA
local WHITE = 0xFFFFFF
local YELLOW = 0xFFFF55
local BAR_W = 40
local LOAD_SECONDS = 2.5

M.settings = {
  videomode = "",                 -- [a] preenchido em run()
  bios_disks = false,             -- [b] Add disks visible by BIOS
  debug_echo = false,             -- [c] Duplicate debug output to the screen
  launcher = true,                -- [d] Start LAUNCHER after kernel is loaded
  floppy = "real floppy",         -- [e] Floppy image
}

local function onoff(v)
  return v and "on" or "off"
end

-- Teclas que alteram opções (a = modo de vídeo é só exibido nesta fase)
local TOGGLES = {
  b = function(s) s.bios_disks = not s.bios_disks end,
  c = function(s) s.debug_echo = not s.debug_echo end,
  d = function(s) s.launcher = not s.launcher end,
  e = function(s)
    s.floppy = (s.floppy == "real floppy") and "image" or "real floppy"
  end,
}

-- Desenha tudo que não muda durante o progresso
local function drawStatic(buf, w, h, info)
  local s = M.settings
  buf:clear(WHITE, BLUE)
  buf:box(1, 1, w, h, "double", WHITE, BLUE)

  -- Cabeçalho na borda superior
  buf:text(3, 1, " APM 1.2 ", WHITE, BLUE)
  local svn = " SVN 3825 "
  buf:text(w - #svn - 2, 1, svn, WHITE, BLUE)

  -- Linha de versão
  buf:text(3, 3, "Kolibri OS  version 0.7.7.0+", WHITE, BLUE)
  local build = "[dev-build, OpenComputers]"
  buf:text(w - #build - 2, 3, build, WHITE, BLUE)

  -- Separador ligado às bordas
  buf:set(1, 4, "╠", WHITE, BLUE)
  buf:fill(2, 4, w - 2, 1, "═", WHITE, BLUE)
  buf:set(w, 4, "╣", WHITE, BLUE)

  -- Informações de vídeo
  buf:text(3, 6, info.video, WHITE, BLUE)
  buf:text(3, 7, "Loading KolibriOS...", WHITE, BLUE)

  -- Menu de opções
  buf:text(3, 9, "Current settings:", WHITE, BLUE)
  buf:text(3, 10, "  [a] Videomode: " .. info.mode, WHITE, BLUE)
  buf:text(3, 11, "  [b] Add disks visible by BIOS: " .. onoff(s.bios_disks), WHITE, BLUE)
  buf:text(3, 12, "  [c] Duplicate debug output to the screen: " .. onoff(s.debug_echo), WHITE, BLUE)
  buf:text(3, 13, "  [d] Start LAUNCHER after kernel is loaded: " .. onoff(s.launcher), WHITE, BLUE)
  buf:text(3, 14, "  [e] Floppy image: " .. s.floppy, WHITE, BLUE)

  -- Rodapé
  buf:text(3, h - 1, "KolibriOS comes with ABSOLUTELY NO WARRANTY. See file COPYING for details", WHITE, BLUE)
end

-- Desenha só a área de progresso (rápido, chamado a cada frame)
local function drawProgress(buf, w, p)
  buf:fill(3, 16, w - 4, 3, " ", WHITE, BLUE)
  buf:text(3, 16, string.format("Loading diskette: %3d %%", p), WHITE, BLUE)
  local filled = math.floor(BAR_W * p / 100)
  buf:fill(3, 17, BAR_W, 1, "░", WHITE, BLUE)
  if filled > 0 then
    buf:fill(3, 17, filled, 1, "█", YELLOW, BLUE)
  end
end

-- Trata uma tecla. Retorna true se alterou alguma opção.
local function handleKey(char)
  if not char or char < 1 or char > 255 then return false end
  local fn = TOGGLES[string.char(char):lower()]
  if fn then
    fn(M.settings)
    return true
  end
  return false
end

-- Executa a tela de boot. Recebe o componente gpu.
function M.run(gpu)
  local maxW, maxH = gpu.maxResolution()
  gpu.setResolution(maxW, maxH)
  local w, h = gpu.getResolution()
  local depth = gpu.maxDepth()
  local tier = depth >= 8 and 3 or (depth >= 4 and 2 or 1)

  local info = {
    video = string.format("OpenComputers VBE / GPU Tier %d", tier),
    mode = string.format("%dx%d, %d colors", w, h, 1 << depth),
  }
  M.settings.videomode = info.mode

  local buf = buffer.new(w, h)
  drawStatic(buf, w, h, info)
  drawProgress(buf, w, 0)
  buf:flush(gpu)

  -- Progresso de 0 a 100% em LOAD_SECONDS, aceitando teclas durante a espera
  local start = computer.uptime()
  for p = 0, 100 do
    drawProgress(buf, w, p)
    buf:flush(gpu)

    local target = start + LOAD_SECONDS * p / 100
    while computer.uptime() < target do
      local name, _, char = event.pull(target - computer.uptime(), "key_down")
      if name and handleKey(char) then
        drawStatic(buf, w, h, info)
        drawProgress(buf, w, p)
        buf:flush(gpu)
      end
    end
  end

  os.sleep(0.5)
  return M.settings
end

return M
