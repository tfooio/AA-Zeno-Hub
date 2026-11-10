-- Compile check for loader.lua and every src/*.lua (syntax only; nothing runs). From the repo root:
--   lune run tools/check
-- lune is pinned in rokit.toml (already installed on this machine). Exit code 1 when a file does not compile.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local files = { "loader.lua" }
for _, name in fs.readDir("src") do
	if name:match("%.lua$") then table.insert(files, "src/" .. name) end
end
table.sort(files)

local bad = 0
for _, path in files do
	local ok, err = pcall(luau.compile, fs.readFile(path))
	if not ok then
		bad += 1
		print("FAIL " .. path .. ": " .. tostring(err))
	end
end
print(("%d files checked, %d failed"):format(#files, bad))
process.exit(bad == 0 and 0 or 1)
