--[[
    WifiFirmwareForLinux.lua -- dump the 3DS Wi-Fi (AR6014G) firmware from
    SysNAND and install it for 3DS Linux, all inside GodMode9.

    1. finds the NWM system module (title 00040130/00002d02) on SysNAND
    2. extracts its decompressed ExeFS .code (GodMode9 decrypts it)
    3. carves the Xtensa firmware blocks out of the .code (same method as
       Cyano3DS' nwm-extract.py: GBATEK "3DS Files - Module NWM" literal pool)
    4. writes stub_data.bin, stub_code.bin, main_type4.bin, database.bin to
       0:/linux/firmware/ath6k/AR6002/nwm/

    Only reads NAND. Writes to 0:/gm9/out/wifi (work files) and 0:/linux/firmware.
    Run: HOME -> "Lua scripts..." (put this file in 0:/gm9/luascripts), or
    select the file -> "Execute Lua script". Needs GodMode9 v2.2.0 or newer.

    Based on Cyano3DS' DumpNWMWifi.lua and nwm-extract.py (Apache-2.0).
]]

local WORKDIR = "0:/gm9/out/wifi"
local FWDIR   = "0:/linux/firmware/ath6k/AR6002/nwm"
local NWM_TID = "00040130/00002d02"

local MAIN_DST     = 0x00524C00
local MAGIC_3ED    = 0x000003ED
local DATABASE_DST = 0x0053FE18
local STUBCODE_DST = 0x00527000
local KNOWN = { stub_data = 0x38, stub_code = 0x316, database = 0x1E8 }
local INSTALL = { "stub_data", "stub_code", "main_type4", "database" }

local log = {}
local function note(s)
    print(s)
    log[#log + 1] = s
end

local function fail(s)
    note("ERROR: " .. s)
    pcall(fs.write_file, WORKDIR .. "/log.txt", 0, table.concat(log, "\n") .. "\n")
    ui.echo(table.concat(log, "\n") .. "\n \nFailed - nothing was installed.")
    error(s, 0)
end

-- little-endian u32 at 0-based offset, nil if out of range
local function u32(buf, off)
    if off < 0 or off + 4 > #buf then return nil end
    return (string.unpack("<I4", buf, off + 1))
end

local function pair(buf, a_off, b_off)
    local a, b = u32(buf, a_off), u32(buf, b_off)
    if not a or not b or a == 0 or b == 0 then return nil end
    local lo, hi = math.min(a, b), math.max(a, b)
    if hi == lo then return nil end
    return { lo, hi }
end

local function parse_newer(buf, p)
    if u32(buf, p + 4) ~= MAGIC_3ED then return nil end
    local b = {}
    b.main_type1 = pair(buf, p + 0x08, p + 0x0C)
    b.main_type4 = pair(buf, p + 0x10, p + 0x14)
    b.main_type5 = pair(buf, p + 0x18, p + 0x1C)
    if u32(buf, p + 0x28) == DATABASE_DST then
        b.database = pair(buf, p + 0x20, p + 0x24)
    end
    if u32(buf, p + 0x34) == STUBCODE_DST then
        b.stub_code = pair(buf, p + 0x2C, p + 0x30)
        b.stub_data = pair(buf, p + 0x38, p + 0x3C)
    end
    return b
end

local function parse_older(buf, p)
    if u32(buf, p + 0x1C) ~= MAGIC_3ED then return nil end
    local b = {}
    b.main_type5 = pair(buf, p + 0x04, p + 0x08)
    if u32(buf, p + 0x0C) == DATABASE_DST then
        b.database = pair(buf, p + 0x10, p + 0x14)
        if u32(buf, p + 0x18) == STUBCODE_DST then
            b.stub_code = pair(buf, p + 0x1C, p + 0x20)
            b.stub_data = pair(buf, p + 0x24, p + 0x28)
        end
        b.main_type1 = pair(buf, p + 0x38, p + 0x3C)
        b.main_type4 = pair(buf, p + 0x40, p + 0x44)
    else
        b.main_type1 = pair(buf, p + 0x0C, p + 0x10)
        b.main_type4 = pair(buf, p + 0x14, p + 0x18)
    end
    return b
end

local function score(blocks, buflen, base)
    local good, total = 0, 0
    for _, r in pairs(blocks) do
        local s, e = r[1] - base, r[2] - base
        if s >= 0 and s < e and e <= buflen then
            good = good + 1
            total = total + (e - s)
        end
    end
    for name, size in pairs(KNOWN) do
        local r = blocks[name]
        if r and r[2] - r[1] == size then good = good + 3 end
    end
    return good, total
end

-- Same search as nwm-extract.py: every 4-aligned MAIN_DST word is a pool
-- candidate; pick the (pool, layout, code base) that maps the blocks best.
local function carve(buf)
    local needle = string.pack("<I4", MAIN_DST)
    local bases = { 0x10000, 0x100000, 0x0, 0x8000, 0x20000 }
    local parsers = { { parse_newer, "newer" }, { parse_older, "older" } }
    local best, best_key
    local pos = 1
    while true do
        local s = string.find(buf, needle, pos, true)
        if not s then break end
        local p = s - 1
        if p % 4 == 0 then
            for _, pr in ipairs(parsers) do
                local blocks = pr[1](buf, p)
                if blocks then
                    for bi, base in ipairs(bases) do
                        local sc, total = score(blocks, #buf, base)
                        local key = { sc, total, -bi }
                        local better = not best_key
                            or key[1] > best_key[1]
                            or (key[1] == best_key[1] and key[2] > best_key[2])
                            or (key[1] == best_key[1] and key[2] == best_key[2] and key[3] > best_key[3])
                        if better then
                            best_key = key
                            best = { base = base, pool = p, layout = pr[2], blocks = blocks }
                        end
                    end
                end
            end
        end
        pos = s + 1
    end
    return best
end

-- --- main ----------------------------------------------------------------

ui.echo("WifiFirmwareForLinux\n \nDumps the Wi-Fi firmware from SysNAND\nand installs it to\n" ..
        FWDIR .. "\n \nNAND is only read.\nPress (A) to start.")

pcall(fs.mkdir, WORKDIR)
note("GodMode9 " .. tostring(GM9VER))

local contentdir = "1:/title/" .. NWM_TID .. "/content"
if not fs.is_dir(contentdir) then
    fail("NWM module not found at " .. contentdir)
end

local app
for _, e in ipairs(fs.list_dir(contentdir)) do
    if e.type == "file" and string.lower(string.sub(e.name, -4)) == ".app" then
        app = contentdir .. "/" .. e.name
        break
    end
end
if not app then fail("no .app in " .. contentdir) end
note("module : " .. app)

local code = WORKDIR .. "/nwm.code"
pcall(fs.remove, code)
local ok, err = pcall(title.extract_code, app, code)
if not ok then
    -- some GodMode9 versions can't extract straight from NAND: copy first
    note("extract from NAND failed (" .. tostring(err) .. "), trying SD copy")
    local copy = WORKDIR .. "/nwm.app"
    local okc, errc = pcall(fs.copy, app, copy, { no_cancel = true, overwrite = true, silent = true })
    if not okc then fail("copy failed: " .. tostring(errc)) end
    ok, err = pcall(title.extract_code, copy, code)
    if not ok then fail("extract failed: " .. tostring(err)) end
end

local size = fs.stat(code).size
note("code   : " .. tostring(size) .. " bytes")
local buf = fs.read_file(code, 0, size)

local res = carve(buf)
if not res then fail("firmware pool not found in the .code") end
note(string.format("pool   : 0x%x (%s), base 0x%x", res.pool, res.layout, res.base))

-- validate before writing anything
local data = {}
for _, name in ipairs(INSTALL) do
    local r = res.blocks[name]
    if not r then fail(name .. " not found") end
    local s, e = r[1] - res.base, r[2] - res.base
    if not (s >= 0 and s < e and e <= #buf) then fail(name .. " outside the file") end
    if KNOWN[name] and e - s ~= KNOWN[name] then
        fail(string.format("%s is %d bytes, expected %d", name, e - s, KNOWN[name]))
    end
    data[name] = string.sub(buf, s + 1, e)
end

fs.mkdir(FWDIR)
for _, name in ipairs(INSTALL) do
    local path = FWDIR .. "/" .. name .. ".bin"
    pcall(fs.remove, path)
    fs.write_file(path, 0, data[name])
    if fs.stat(path).size ~= #data[name] then fail("short write: " .. path) end
    note(string.format("wrote  : %s.bin (%d bytes)", name, #data[name]))
end

pcall(fs.write_file, WORKDIR .. "/log.txt", 0, table.concat(log, "\n") .. "\n")
ui.echo(table.concat(log, "\n") .. "\n \nDone. Wi-Fi firmware installed for Linux.")
