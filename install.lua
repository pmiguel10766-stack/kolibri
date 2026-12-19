-- /install.lua
-- Instalador do KolibriOS para OpenComputers (OpenOS).
-- Baixa os arquivos listados em files.txt a partir do GitHub (raw),
-- valida a sintaxe dos .lua e só grava em disco se todos baixarem bem.
--
-- Uso no OpenOS:  lua install.lua

-- >>> Troque pelo endereço do seu repositório (pasta que contém files.txt) <<<
local BASE_URL = "https://raw.githubusercontent.com/SEU_USUARIO/SEU_REPO/main/kolibri/"

local DEST = "/kolibri/"

local component = require("component")
local fs = require("filesystem")
local internet = require("internet")

-- Baixa uma URL e devolve o conteúdo ou (nil, motivo)
local function fetch(url)
  local ok, result = pcall(function()
    local chunks = {}
    for chunk in internet.request(url) do
      chunks[#chunks + 1] = chunk
    end
    return table.concat(chunks)
  end)
  if not ok then
    return nil, tostring(result)
  end
  if result == "" then
    return nil, "resposta vazia"
  end
  return result
end

if not component.isAvailable("internet") then
  print("Placa de internet (Internet Card) não encontrada.")
  return
end

print("Baixando lista de arquivos...")
local list, err = fetch(BASE_URL .. "files.txt")
if not list then
  print("Erro ao baixar files.txt: " .. tostring(err))
  print("Confira BASE_URL no topo deste arquivo.")
  return
end

local paths = {}
for line in list:gmatch("[^\r\n]+") do
  local path = line:match("^%s*(.-)%s*$")
  if path ~= "" and path:sub(1, 1) ~= "#" then
    paths[#paths + 1] = path
  end
end

-- 1) Baixa e valida tudo antes de gravar
local contents, failed = {}, {}
for _, path in ipairs(paths) do
  io.write("Baixando " .. path .. " ... ")
  local data, e = fetch(BASE_URL .. path)
  if not data then
    print("FALHOU (" .. tostring(e) .. ")")
    failed[#failed + 1] = path
  else
    local problem
    if path:match("%.lua$") then
      local fn, perr = load(data, "=" .. path)
      if not fn then problem = perr end
    end
    if problem then
      print("ERRO DE SINTAXE: " .. problem)
      failed[#failed + 1] = path
    else
      print("ok")
      contents[#contents + 1] = { path = path, data = data }
    end
  end
end

if #failed > 0 then
  print("Instalação cancelada. Arquivos com problema: " .. table.concat(failed, ", "))
  return
end

-- 2) Cria as pastas e grava os arquivos
fs.makeDirectory(DEST)
fs.makeDirectory(DEST .. "gui")
fs.makeDirectory(DEST .. "apps")

for _, item in ipairs(contents) do
  local full = DEST .. item.path
  local dir = full:match("^(.*)/[^/]+$")
  if dir then fs.makeDirectory(dir) end

  local f, werr = io.open(full, "w")
  if not f then
    print("Não consegui gravar " .. full .. ": " .. tostring(werr))
    return
  end
  f:write(item.data)
  f:close()
end

print(string.format("Concluído: %d arquivos instalados em %s", #contents, DEST))
print("Para rodar: /kolibri/init.lua")
