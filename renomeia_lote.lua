-- renomeia_lote.lua
-- Renomeador em lote simples em Lua
-- Uso: lua renomeia_lote.lua [opções]
-- Opções:
--   --dir PATH         Diretório (padrão: .)
--   --prefix TEXT      Adiciona prefixo ao nome do arquivo (antes do nome)
--   --suffix TEXT      Adiciona sufixo ao nome do arquivo (antes da extensão)
--   --replace A:B      Substitui A por B no nome do arquivo (aplica ao nome, não à extensão)
--   --numbering S:P:pos Numeração: start S (int), padding P (int), pos "prefix" ou "suffix" (padrão: suffix)
--   --pattern GLOB     Apenas arquivos que batam com o wildcard (* ?)
--   --recursive        Processa recursivamente
--   --dry-run          Mostra as mudanças sem renomear
--   --overwrite        Sobrescreve arquivos destino existentes
--   --help             Mostra esta ajuda
-- Exemplos:
--   lua renomeia_lote.lua --prefix "IMG_" --dir "C:\Fotos" --dry-run
--   lua renomeia_lote.lua --replace "vacation:ferias" --pattern "*.jpg"

local lfs_ok, lfs = pcall(require, "lfs") -- opcional

local function usage()
    print("renomeia_lote.lua - Renomeador em lote (simples)")
    print("Opções:")
    print("  --dir PATH         Diretório (padrão: .)")
    print("  --prefix TEXT      Adiciona prefixo ao nome do arquivo (antes do nome)")
    print("  --suffix TEXT      Adiciona sufixo ao nome do arquivo (antes da extensão)")
    print("  --replace A:B      Substitui A por B no nome do arquivo (aplica ao nome, não à extensão)")
    print("  --numbering S:P:pos Numeração: start S (int), padding P (int), pos 'prefix' ou 'suffix'")
    print("  --pattern GLOB     Apenas arquivos que batam com o wildcard (* ?)")
    print("  --recursive        Processa recursivamente")
    print("  --dry-run          Mostra as mudanças sem renomear")
    print("  --overwrite        Sobrescreve arquivos destino existentes")
    print("  --help             Mostra esta ajuda")
    os.exit(0)
end

-- Parsers simples
local args = { ... }
local opts = { dir = ".", prefix = "", suffix = "", replace = nil, numbering = nil, pattern = nil, recursive = false, dry = false, overwrite = false }

local i = 1
while i <= #args do
    local a = args[i]
    if a == "--dir" then
        opts.dir = args[i + 1]; i = i + 2
    elseif a == "--prefix" then
        opts.prefix = args[i + 1]; i = i + 2
    elseif a == "--suffix" then
        opts.suffix = args[i + 1]; i = i + 2
    elseif a == "--replace" then
        opts.replace = args[i + 1]; i = i + 2
    elseif a == "--numbering" then
        opts.numbering = args[i + 1]; i = i + 2
    elseif a == "--pattern" then
        opts.pattern = args[i + 1]; i = i + 2
    elseif a == "--recursive" then
        opts.recursive = true; i = i + 1
    elseif a == "--dry-run" then
        opts.dry = true; i = i + 1
    elseif a == "--overwrite" then
        opts.overwrite = true; i = i + 1
    elseif a == "--help" or a == "-h" then
        usage()
    else
        print("Argumento desconhecido: " .. a)
        usage()
    end
end

-- util
local function split_path(path)
    local dir, name = path:match("^(.*)[/\\](.-)$")
    if not dir then
        dir = "."; name = path
    end
    return dir, name
end

local function get_ext(filename)
    return filename:match("%.([^.]+)$") or ""
end

local function without_ext(filename)
    local ext = filename:match("(.*)%.%w+$")
    if ext then return ext else return filename end
end

-- Converte wildcard (*, ?) para pattern de Lua
local function wildcard_to_pattern(w)
    if not w then return nil end
    local p = w:gsub("([%%%^%$%(%)%%.%+%-%[%]{}])", "%%%1")
    p = p:gsub("%*", ".*"):gsub("%?", ".")
    return "^" .. p .. "$"
end

local pattern = wildcard_to_pattern(opts.pattern)

-- List files (usa lfs se disponível, senão usa comando do SO)
local function list_files(dir, recursive)
    local files = {}
    if lfs_ok then
        local function walk(d)
            for entry in lfs.dir(d) do
                if entry ~= "." and entry ~= ".." then
                    local full = d .. package.config:sub(1, 1) .. entry
                    local attr = lfs.attributes(full)
                    if attr and attr.mode == "file" then
                        table.insert(files, full)
                    elseif attr and attr.mode == "directory" and recursive then
                        walk(full)
                    end
                end
            end
        end
        walk(dir)
    else
        local is_windows = package.config:sub(1, 1) == '\\'
        local cmd
        if is_windows then
            if recursive then
                cmd = string.format('dir /B /A:-D /S "%s"', dir)
            else
                cmd = string.format('dir /B /A:-D "%s"', dir)
            end
        else
            if recursive then
                cmd = string.format('find "%s" -type f', dir)
            else
                cmd = string.format('ls -1 "%s"', dir)
            end
        end
        local p = io.popen(cmd)
        if p then
            for line in p:lines() do
                line = line:gsub("\r", "")
                if line ~= "" then table.insert(files, line) end
            end
            p:close()
        end
    end
    return files
end

local files = list_files(opts.dir, opts.recursive)

local function apply_rules(filename, counter)
    local dir, name = split_path(filename)
    local ext = get_ext(name)
    local base = without_ext(name)

    -- filtrar por pattern
    if pattern and not base:match(pattern) and not name:match(pattern) then
        return nil -- não corresponde
    end

    -- replace
    if opts.replace then
        local from, to = opts.replace:match("^(.-):(.*)$")
        if from then
            base = base:gsub(from, to)
        end
    end

    -- numbering
    if opts.numbering and counter then
        local s, p, pos = opts.numbering:match("^(%d+):(%d+):(%a+)$")
        s = tonumber(s); p = tonumber(p);
        if s and p and pos then
            local num = s + (counter - 1)
            local fmt = string.format("%%0%dd", p)
            local numstr = string.format(fmt, num)
            if pos == "prefix" then
                base = numstr .. base
            else
                base = base .. numstr
            end
        end
    end

    -- prefix/suffix
    base = opts.prefix .. base .. opts.suffix

    local newname = ext ~= "" and (base .. "." .. ext) or base
    local newpath = dir .. package.config:sub(1, 1) .. newname
    if newpath == filename then return nil end
    return newpath
end

-- Processamento
local changed, skipped, errors = 0, 0, 0
local counter = 1
for _, f in ipairs(files) do
    local newf = apply_rules(f, counter)
    if newf then
        local exists = io.open(newf, "r") and true or false
        if exists and not opts.overwrite then
            print("Pulando (destino existe): " .. f .. " -> " .. newf)
            skipped = skipped + 1
        else
            if opts.dry then
                print(string.format("DRY: %s -> %s", f, newf))
                changed = changed + 1
            else
                local ok, err = os.rename(f, newf)
                if ok then
                    print(string.format("Renomeado: %s -> %s", f, newf))
                    changed = changed + 1
                else
                    print(string.format("Erro renomeando %s: %s", f, err or "erro desconhecido"))
                    errors = errors + 1
                end
            end
        end
        counter = counter + 1
    end
end

print("--- Resumo ---")
print("Total de arquivos inspecionados: " .. #files)
print("Alterados: " .. changed .. ", Pulados: " .. skipped .. ", Erros: " .. errors)

-- Fim
