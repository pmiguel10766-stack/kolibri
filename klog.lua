-- /kolibri/klog.lua
-- Log de inicialização do "kernel": fundo preto, linhas aparecendo uma a uma.
-- Usa dados reais do OpenComputers (memória, filesystems, teclado, resolução).

local component = require("component")
local computer = require("computer")

local M = {}

local BLACK = 0x000000
local GREY = 0xC0C0C0

M.lines = {}  -- histórico completo (base para um futuro painel de debug)

local function countOf(kind)
  local n = 0
  for _ in component.list(kind) do n = n + 1 end
  return n
end

-- Monta a lista de linhas com seus atrasos
local function buildLog(w, h)
  local items = {}
  local function add(text, delay)
    items[#items + 1] = { text = text, delay = delay or 0.08 }
  end

  local fsAddrs = {}
  for addr in component.list("filesystem") do
    fsAddrs[#fsAddrs + 1] = addr
  end

  add("Setting OS task")
  add("Initialize IRQ")
  add("Initialize PIC")
  add("Initialize system V86 machine")
  add("Initialize system timer (IRQ0)")
  add("Initialize ramdisk")
  add("Try to initialize APIC")
  add("APIC not found")  -- OpenComputers não expõe APIC
  add("Search floppy drives")
  add(string.format("  %d filesystem component(s) found", #fsAddrs))
  add("Search partitions on disk devices")
  for _, addr in ipairs(fsAddrs) do
    local ok, total = pcall(function()
      return component.proxy(addr).spaceTotal()
    end)
    local kb = (ok and total) and math.floor(total / 1024) or 0
    add(string.format("  %s  %d KB", addr:sub(1, 8), kb), 0.05)
  end
  add("Initialize system directory /sys")
  add(string.format(
    "Determining amount of memory %d KB total, %d KB free",
    math.floor(computer.totalMemory() / 1024),
    math.floor(computer.freeMemory() / 1024)
  ))
  add("Setting window defaults")
  add(string.format("Calculating background %dx%d", w, h))
  add("CPU frequency: not exposed by OpenComputers", 0.12)
  add("Setting mouse")
  add(string.format("  keyboard: %s", countOf("keyboard") > 0 and "detected" or "none"), 0.05)

  return items
end

-- Redesenha a área visível do log
local function render(gpu, view, w, h)
  gpu.setBackground(BLACK)
  gpu.setForeground(GREY)
  gpu.fill(1, 1, w, h, " ")
  for i, line in ipairs(view) do
    gpu.set(2, i + 1, line:sub(1, w - 2))
  end
end

-- Grava a linha em arquivo quando a opção [c] está ligada
local function appendToFile(line)
  local f = io.open("/kolibri/klog.txt", "a")
  if f then
    f:write(line, "\n")
    f:close()
  end
end

-- Mostra o log animado. Recebe a gpu e as opções da tela de boot.
function M.run(gpu, settings)
  local w, h = gpu.getResolution()
  local maxLines = h - 2
  local view = {}

  for _, item in ipairs(buildLog(w, h)) do
    view[#view + 1] = item.text
    if #view > maxLines then
      table.remove(view, 1)
    end
    M.lines[#M.lines + 1] = item.text

    if settings and settings.debug_echo then
      appendToFile(item.text)
    end

    render(gpu, view, w, h)
    os.sleep(item.delay)
  end

  os.sleep(0.8)
end

return M
