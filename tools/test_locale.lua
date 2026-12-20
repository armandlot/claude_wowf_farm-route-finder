-- Vérifie les traductions : mêmes clés que l'anglais, et mêmes marqueurs de format (%d, %s, %g, %.1f...)
-- dans le même ordre. Usage : lua5.1 tools/test_locale.lua
local ns = {}
_G.GetLocale = function() return "enUS" end
assert(loadfile("FarmRouteFinder/Locale.lua"))("FarmRouteFinder", ns)
local T = ns.LocaleTables
local function specs(s)
  local out = {}
  for sp in s:gsub("%%%%", ""):gmatch("%%[%-%d%.]*[dsgf]") do out[#out + 1] = sp:sub(-1) end
  return table.concat(out, ",")
end
local fails = 0
for lang, t in pairs(T) do
  if lang ~= "enUS" then
    local missing = {}
    for k, v in pairs(T.enUS) do
      if t[k] == nil then
        -- DROPDOWN et SET peuvent rester en anglais (mêmes textes)
        if k ~= "DROPDOWN" and k ~= "SET" then missing[#missing + 1] = k end
      elseif specs(t[k]) ~= specs(v) then
        fails = fails + 1
        print(string.format("FAIL %s.%s : format %q au lieu de %q", lang, k, specs(t[k]), specs(v)))
      end
    end
    for k in pairs(t) do if T.enUS[k] == nil then fails = fails + 1; print("FAIL " .. lang .. "." .. k .. " : clé inconnue") end end
    if #missing > 0 then fails = fails + 1; print("FAIL " .. lang .. " : manque " .. table.concat(missing, ", ")) end
    -- l'attribution d'Umbral Market doit rester telle quelle
    if not t.UMBRAL:find("Data by Umbral Market", 1, true) then fails = fails + 1; print("FAIL " .. lang .. ".UMBRAL") end
  end
end
print(fails == 0 and "TRADUCTIONS OK" or (fails .. " ÉCHEC(S)"))
os.exit(fails == 0 and 0 or 1)
