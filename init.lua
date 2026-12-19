-- /kolibri/init.lua
-- Ponto de entrada da Fase 1. Rode no OpenOS com:  /kolibri/init.lua

package.path = "/kolibri/?.lua;/kolibri/?/init.lua;" .. package.path

local component = require("component")
local event = require("event")

if not component.isAvailable("gpu") then
  io.stderr:write("KolibriOS: nenhuma GPU encontrada.\n")
  return
end

local gpu = component.gpu

-- Guarda o estado do terminal para restaurar ao sair
local oldW, oldH = gpu.getResolution()
local oldBg = gpu.getBackground()
local oldFg = gpu.getForeground()

local function restore()
  gpu.setResolution(oldW, oldH)
  gpu.setBackground(oldBg)
  gpu.setForeground(oldFg)
  local w, h = gpu.getResolution()
  gpu.fill(1, 1, w, h, " ")
end

local ok, err = xpcall(function()
  local boot = require("boot")
  local klog = require("klog")

  local settings = boot.run(gpu)
  klog.run(gpu, settings)

  local w, h = gpu.getResolution()
  gpu.setBackground(0x000000)
  gpu.setForeground(0xFFFFFF)
  gpu.fill(1, 1, w, h, " ")
  gpu.set(3, 3, "Fase 1 concluída: boot e log do kernel funcionando.")
  gpu.set(3, 4, "Próxima etapa: desktop, ícones, taskbar e menu de contexto.")
  gpu.set(3, 6, "Pressione qualquer tecla para voltar ao OpenOS...")
  event.pull("key_down")
end, debug.traceback)

restore()

if not ok then
  io.stderr:write(tostring(err) .. "\n")
end
