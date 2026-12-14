-- Offline check of src/funnel.lua on a saved Survival map: lune run tools/survival-sim/funnel_test <surv_map.json>
-- Prints the entries / path length before and after the planned walls, and the time it took.
local fs, serde, process = require("@lune/fs"), require("@lune/serde"), require("@lune/process")
local Funnel = require("../../src/funnel")
local d = serde.decode("json", fs.readFile(process.args[1]))
local attrs = { _cover = d._cover, _walls = d._walls, _open_doors = d._open_doors, base = { d._base_centre[1], d._base_centre[3] } }
local t0 = os.clock()
local m = Funnel.map(attrs)
local before = Funnel.evaluate(m)
print(("grid %dx%d, one solve %.3f s"):format(m.W, m.H, os.clock() - t0))
assert(before.unreachable == 0, "a door is cut off on the bare map")
-- Spots: the game's grid, outside the base box, not on cover or another wall (stands in for arena_wall_spot_ok offline).
local spots = {}
for gx = -6, 6 do
    for gz = -6, 6 do
        for _, along in { "x", "z" } do
            local r = Funnel.wallRect(m, along, gx, gz)
            local cx, cz = (r[1] + r[3]) / 2 - m.ox, (r[2] + r[4]) / 2 - m.oz
            if math.abs(cx) < 20 and math.abs(cz) < 20 then continue end
            local free = true
            for _, k in Funnel.cellsOf(m, { r[1] + 1, r[2] + 1, r[3] - 1, r[4] - 1 }) do if m.block[k] > 0 then free = false break end end
            if free then table.insert(spots, { along = along, gx = gx, gz = gz }) end
        end
    end
end
t0 = os.clock()
local chosen, first, last = Funnel.plan(m, spots, 6)
print(("%d spots, plan %.1f s"):format(#spots, os.clock() - t0))
print(("before: entries %d, path length %d"):format(first.entries, first.length))
print(("after %d walls: entries %d, path length %d, cut off %d"):format(#chosen, last.entries, last.length, last.unreachable))
for _, s in chosen do print("  wall", s.along, s.gx, s.gz) end
assert(last.unreachable == 0 and Funnel.score(last) >= Funnel.score(first), "the plan made things worse")
