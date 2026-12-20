-- Charge les fichiers Lua de ForeverDB hors du jeu, dans un environnement vide (bac à sable).
-- Usage : local FDB = dofile("tools/fdb_load.lua")(chemin_du_dossier_ForeverDB [, avecFull])
return function(dir, full)
  local env = { ForeverDB = {} }
  local function loadToc(folder, toc)
    for line in io.lines(folder .. "/" .. toc) do
      local f = line:match("^([%w_]+%.lua)%s*$")
      if f and not f:find("_API") then
        local chunk = assert(loadfile(folder .. "/" .. f))
        setfenv(chunk, env)
        chunk()
      end
    end
  end
  loadToc(dir .. "/ForeverDB", "ForeverDB.toc")
  if full then
    -- ForeverDB_Full remplit la globale ForeverDBFull
    loadToc(dir .. "/ForeverDB_Full", "ForeverDB_Full.toc")
  end
  return env.ForeverDB, env
end
