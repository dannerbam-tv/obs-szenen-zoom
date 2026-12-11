--[[
  OBS Szenen-Zoom  –  Zoomen, Drehen, Verschieben und Verzerren per Hotkey / Stream Deck
  -------------------------------------------------------------------------------------
  Installation:  OBS > Werkzeuge > Skripte > "+" > diese Datei wählen

  Prinzip:
   - Bis zu 5 Ziele: jeweils eine Szene und eine Quelle darin
     (z.B. eine verschachtelte Szene, Kamera oder Bildschirmaufnahme).
   - Jedes Ziel hat 8 eigene Presets (Zoom, Verzerrung, Drehung, Verschiebung).
   - Preset-Werte können per Klick aus der aktuellen Ansicht übernommen werden:
     Quelle in OBS mit der Maus hinziehen/drehen/skalieren > "Ansicht übernehmen".
   - Perspektive (3D-Kippen) und Maske (abgerundete Ecken / Kreis / Rahmen) über den
     Filter "Szenen-Zoom Effekt". Benötigt das Plugin "Shader Filter" (obs-shaderfilter).
   - Die Hotkeys "Preset 1..8" wirken auf das Ziel der gerade laufenden Szene,
     d.h. eine Stream-Deck-Taste pro Preset genügt für alle Szenen.
]]

obs = obslua
local bit = require("bit")

local NUM_TARGETS = 5
local NUM_PRESETS = 8
local VALUE_KEYS = { "zoom", "sx", "sy", "rot", "x", "y", "tx", "ty", "fov" }
-- Masken-Werte: Kürzel im Skript -> Einstellung im Shader
local MASK_KEYS = { mw = "mask_w", mh = "mask_h", mx = "mask_x", my = "mask_y", mr = "radius" }
local MASK_DEFAULTS = { mw = 100, mh = 100, mx = 0, my = 0, mr = 40 }
local FILTER_ID = "shader_filter"                  -- Plugin "Shader Filter" (obs-shaderfilter)
local FILTER_NAME = "Szenen-Zoom Effekt"
local OLD_FILTER_NAME = "Perspektive (Szenen-Zoom)"  -- alter Lua-Filter, wird entfernt

local S = {
    duration = 500, step_duration = 200, easing = "inout", toggle = true,
    zoom_step = 0.25, rot_step = 15, move_step = 100, tilt_step = 10,
}
local targets = {}      -- [i] = { scene, source, presets = { [j] = {zoom,sx,sy,rot,x,y,dur} } }
local states = {}       -- Zustand je Ziel ("Szene|Quelle")
local hotkeys = {}
local my_settings = nil

local function copy(t)
    local c = {}
    for _, k in ipairs(VALUE_KEYS) do c[k] = t[k] end
    return c
end
local function reset_state()
    return { zoom = 1, sx = 1, sy = 1, rot = 0, x = 0, y = 0, tx = 0, ty = 0, fov = 60 }
end
local function pk(i, j, name) return "t" .. i .. "_p" .. j .. "_" .. name end

-- Verzerrung in % (0 = normal) + Spiegeln  <->  Skalierungsfaktor (1 = normal)
local MIN_FACTOR = 0.05
local function to_factor(percent, mirror)
    local f = 1 + percent / 100
    if f < MIN_FACTOR then f = MIN_FACTOR end
    return mirror and -f or f
end
local function safe_factor(f)
    if f == nil or f ~= f then return 1 end           -- nil / NaN
    if math.abs(f) < MIN_FACTOR then return (f < 0) and -MIN_FACTOR or MIN_FACTOR end
    return f
end

----------------------------------------------------------------------------
-- Effekt-Filter: Perspektive + Maske
-- Läuft im Plugin "Shader Filter" (obs-shaderfilter von Exeldro), nicht in Lua.
----------------------------------------------------------------------------
local SHADER_VERSION = 1
local SHADER = [==[
// Szenen-Zoom Effekt: Maske (abgerundet / Kreis, Rahmen) + Perspektive
uniform float tilt_x<
    string label = "Perspektive: kippen oben/unten (°)";
    string widget_type = "slider";
    float minimum = -85.0;
    float maximum = 85.0;
    float step = 0.5;
> = 0.0;
uniform float tilt_y<
    string label = "Perspektive: kippen links/rechts (°)";
    string widget_type = "slider";
    float minimum = -85.0;
    float maximum = 85.0;
    float step = 0.5;
> = 0.0;
uniform float fov<
    string label = "Perspektive-Stärke (Blickwinkel °)";
    string widget_type = "slider";
    float minimum = 5.0;
    float maximum = 150.0;
    float step = 1.0;
> = 60.0;
uniform bool fit<
    string label = "Perspektive einpassen (nichts abschneiden)";
> = true;
uniform bool mask_on<
    string label = "Maske aktiv";
> = false;
uniform bool mask_ellipse<
    string label = "Maske als Kreis / Ellipse";
> = false;
uniform float mask_w<
    string label = "Masken-Breite (%)";
    string widget_type = "slider";
    float minimum = 1.0;
    float maximum = 100.0;
    float step = 0.5;
> = 100.0;
uniform float mask_h<
    string label = "Masken-Höhe (%)";
    string widget_type = "slider";
    float minimum = 1.0;
    float maximum = 100.0;
    float step = 0.5;
> = 100.0;
uniform float mask_x<
    string label = "Maske verschieben X (%)";
    string widget_type = "slider";
    float minimum = -50.0;
    float maximum = 50.0;
    float step = 0.5;
> = 0.0;
uniform float mask_y<
    string label = "Maske verschieben Y (%)";
    string widget_type = "slider";
    float minimum = -50.0;
    float maximum = 50.0;
    float step = 0.5;
> = 0.0;
uniform float radius<
    string label = "Eckenradius (px)";
    string widget_type = "slider";
    float minimum = 0.0;
    float maximum = 1000.0;
    float step = 1.0;
> = 40.0;
uniform float feather<
    string label = "Weiche Kante (px)";
    string widget_type = "slider";
    float minimum = 0.0;
    float maximum = 200.0;
    float step = 0.5;
> = 1.0;
uniform float border<
    string label = "Rahmen-Breite (px)";
    string widget_type = "slider";
    float minimum = 0.0;
    float maximum = 200.0;
    float step = 0.5;
> = 0.0;
uniform float4 border_color<
    string label = "Rahmen-Farbe";
> = {1.0, 1.0, 1.0, 1.0};

float3 sz_rot_y(float3 v, float c, float s)
{
    return float3(v.x * c - v.z * s, v.y, v.x * s + v.z * c);
}

float3 sz_rot_x(float3 v, float c, float s)
{
    return float3(v.x, v.y * c + v.z * s, v.z * c - v.y * s);
}

float sz_corner(float X, float Y, float focal, float a, float cx, float sx, float cy, float sy)
{
    float x = X * cy + Y * sx * sy;
    float y = Y * cx;
    float z = Y * sx * cy - X * sy;
    float den = max(z + focal, focal * 0.05);
    return max(abs(focal * x / den) / (a * 0.5), abs(focal * y / den) / 0.5);
}

float2 sz_mask(float2 px)
{
    float2 c = (float2(0.5, 0.5) + float2(mask_x, mask_y) / 100.0) * uv_size;
    float2 hs = max(float2(mask_w, mask_h) / 100.0 * uv_size * 0.5, float2(1.0, 1.0));
    float d = 0.0;
    if (mask_ellipse) {
        d = (length((px - c) / hs) - 1.0) * min(hs.x, hs.y);
    } else {
        float r = clamp(radius, 0.0, min(hs.x, hs.y));
        float2 q = abs(px - c) - (hs - float2(r, r));
        d = length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;
    }
    float f = max(feather, 0.5);
    float alpha = 1.0 - smoothstep(-f, f, d);
    float b = 0.0;
    if (border > 0.0)
        b = smoothstep(-border - f, -border + f, d);
    return float2(alpha, b);
}

float4 mainImage(VertData v_in) : TARGET
{
    float a = uv_size.x / max(uv_size.y, 1.0);
    float2 uv = v_in.uv;

    if (tilt_x != 0.0 || tilt_y != 0.0) {
        float focal = 0.5 / tan(radians(clamp(fov, 1.0, 170.0)) * 0.5);
        float cx = cos(radians(tilt_x));
        float sx = sin(radians(tilt_x));
        float cy = cos(radians(tilt_y));
        float sy = sin(radians(tilt_y));
        float k = 1.0;
        if (fit) {
            k = max(k, sz_corner(-a * 0.5, -0.5, focal, a, cx, sx, cy, sy));
            k = max(k, sz_corner( a * 0.5, -0.5, focal, a, cx, sx, cy, sy));
            k = max(k, sz_corner(-a * 0.5,  0.5, focal, a, cx, sx, cy, sy));
            k = max(k, sz_corner( a * 0.5,  0.5, focal, a, cx, sx, cy, sy));
            k = min(k, 10.0);
        }
        float2 p = (uv - float2(0.5, 0.5)) * float2(a, 1.0) * k;
        float3 o = float3(0.0, 0.0, -focal);
        float3 d = float3(p.x, p.y, focal);
        o = sz_rot_x(sz_rot_y(o, cy, sy), cx, sx);
        d = sz_rot_x(sz_rot_y(d, cy, sy), cx, sx);
        if (abs(d.z) < 0.00001)
            return float4(0.0, 0.0, 0.0, 0.0);
        float t = -o.z / d.z;
        if (t <= 0.0)
            return float4(0.0, 0.0, 0.0, 0.0);
        uv = (o.xy + t * d.xy) / float2(a, 1.0) + float2(0.5, 0.5);
    }

    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0)
        return float4(0.0, 0.0, 0.0, 0.0);

    float4 col = image.Sample(textureSampler, uv);
    if (mask_on) {
        float2 m = sz_mask(uv * uv_size);
        col.rgb = lerp(col.rgb, border_color.rgb, m.y * border_color.a);
        col.a = col.a * m.x;
    }
    return col;
}
]==]

local function shaderfilter_available()
    return obs.obs_source_get_display_name(FILTER_ID) ~= nil
end

-- Vorhandenen Effekt-Filter der Quelle suchen (ohne Nebenwirkungen). Aufrufer gibt frei.
local function find_filter(tg)
    if tg == nil or tg.source == "" then return nil end
    local src = obs.obs_get_source_by_name(tg.source)
    if src == nil then return nil end
    local f = obs.obs_source_get_filter_by_name(src, FILTER_NAME)
    obs.obs_source_release(src)
    return f
end

-- Effekt-Filter sicherstellen: alten Lua-Filter entfernen, veralteten Shader erneuern,
-- bei Bedarf neu anlegen. NICHT aus dem Animations-Timer aufrufen. Aufrufer gibt frei.
local function ensure_filter(tg)
    if tg == nil or tg.source == "" then return nil end
    local src = obs.obs_get_source_by_name(tg.source)
    if src == nil then return nil end

    local old = obs.obs_source_get_filter_by_name(src, OLD_FILTER_NAME)
    if old ~= nil then
        obs.obs_source_filter_remove(src, old)
        obs.obs_source_release(old)
    end

    local f = obs.obs_source_get_filter_by_name(src, FILTER_NAME)
    local keep = nil
    if f ~= nil then
        local d = obs.obs_source_get_settings(f)
        if obs.obs_data_get_int(d, "sz_version") ~= SHADER_VERSION then
            keep = obs.obs_data_create()
            obs.obs_data_apply(keep, d)   -- Masken-Einstellungen behalten
            obs.obs_source_filter_remove(src, f)
            obs.obs_source_release(f)
            f = nil
        end
        obs.obs_data_release(d)
    end

    if f == nil then
        if not shaderfilter_available() then
            obs.script_log(obs.LOG_WARNING,
                "Szenen-Zoom: Plugin 'Shader Filter' (obs-shaderfilter) fehlt – Perspektive/Maske nicht möglich")
        else
            local d = keep or obs.obs_data_create()
            obs.obs_data_set_bool(d, "from_file", false)
            obs.obs_data_set_bool(d, "override_entire_effect", false)
            obs.obs_data_set_string(d, "shader_text", SHADER)
            obs.obs_data_set_int(d, "sz_version", SHADER_VERSION)
            f = obs.obs_source_create(FILTER_ID, FILTER_NAME, d, nil)
            obs.obs_data_release(d)
            keep = nil
            if f ~= nil then obs.obs_source_filter_add(src, f) end
        end
    end
    if keep ~= nil then obs.obs_data_release(keep) end
    obs.obs_source_release(src)
    return f
end

-- Alten Lua-Filter (frühere Skript-Version) von allen Ziel-Quellen entfernen
local function cleanup_old_filters()
    for _, tg in ipairs(targets) do
        if tg.source ~= "" then
            local src = obs.obs_get_source_by_name(tg.source)
            if src ~= nil then
                local old = obs.obs_source_get_filter_by_name(src, OLD_FILTER_NAME)
                if old ~= nil then
                    obs.obs_source_filter_remove(src, old)
                    obs.obs_source_release(old)
                    obs.script_log(obs.LOG_INFO, "Szenen-Zoom: alten Filter von '" .. tg.source .. "' entfernt")
                end
                obs.obs_source_release(src)
            end
        end
    end
end

local function apply_perspective(tg, t, in_timer)
    local f
    if in_timer then
        f = find_filter(tg)
    elseif (t.tx or 0) ~= 0 or (t.ty or 0) ~= 0 then
        f = ensure_filter(tg)
    else
        f = find_filter(tg)
    end
    if f == nil then return end
    local d = obs.obs_data_create()
    obs.obs_data_set_double(d, "tilt_x", t.tx or 0)
    obs.obs_data_set_double(d, "tilt_y", t.ty or 0)
    obs.obs_data_set_double(d, "fov", t.fov or 60)
    obs.obs_source_update(f, d)
    obs.obs_data_release(d)
    obs.obs_source_release(f)
end

local function read_perspective(tg, t)
    t.tx, t.ty, t.fov = 0, 0, 60
    local f = find_filter(tg)
    if f == nil then return end
    local d = obs.obs_source_get_settings(f)
    t.tx  = obs.obs_data_get_double(d, "tilt_x")
    t.ty  = obs.obs_data_get_double(d, "tilt_y")
    t.fov = obs.obs_data_get_double(d, "fov")
    if t.fov <= 0 then t.fov = 60 end
    obs.obs_data_release(d)
    obs.obs_source_release(f)
end

-- Aktuelle Maske aus dem Effekt-Filter lesen (ohne Filter: Standardwerte, aus)
local function read_mask(tg)
    local m = { on_end = false }
    for k, v in pairs(MASK_DEFAULTS) do m[k] = v end
    local f = find_filter(tg)
    if f == nil then return m end
    local d = obs.obs_source_get_settings(f)
    for k, key in pairs(MASK_KEYS) do m[k] = obs.obs_data_get_double(d, key) end
    m.on_end = obs.obs_data_get_bool(d, "mask_on")
    obs.obs_data_release(d)
    obs.obs_source_release(f)
    return m
end

-- Maske in den Effekt-Filter schreiben (Filter muss schon existieren)
local function write_mask(tg, m, on)
    local f = find_filter(tg)
    if f == nil then return end
    local d = obs.obs_data_create()
    for k, key in pairs(MASK_KEYS) do obs.obs_data_set_double(d, key, m[k]) end
    obs.obs_data_set_bool(d, "mask_on", on)
    obs.obs_source_update(f, d)
    obs.obs_data_release(d)
    obs.obs_source_release(f)
end

----------------------------------------------------------------------------
-- Zugriff auf das Szenen-Element
----------------------------------------------------------------------------
local function with_item(tg, fn)
    if tg == nil or tg.scene == "" or tg.source == "" then return end
    local scene_src = obs.obs_get_source_by_name(tg.scene)
    if scene_src == nil then return end
    local scene = obs.obs_scene_from_source(scene_src)
    if scene ~= nil then
        local item = obs.obs_scene_find_source_recursive(scene, tg.source)
        if item ~= nil then fn(item) end
    end
    obs.obs_source_release(scene_src)
end

local function geometry(item)
    local ovi = obs.obs_video_info()
    obs.obs_get_video_info(ovi)
    local cw, ch = ovi.base_width, ovi.base_height
    local src = obs.obs_sceneitem_get_source(item)
    local sw, sh = obs.obs_source_get_width(src), obs.obs_source_get_height(src)
    if sw == 0 or sh == 0 then return nil end
    -- Zoom 1.0 = Quelle passt genau in die Leinwand
    return math.min(cw / sw, ch / sh), sw, sh, cw, ch
end

local function apply(tg, t, in_timer)
    with_item(tg, function(item)
        local base, _, _, cw, ch = geometry(item)
        if base == nil then return end

        obs.obs_sceneitem_set_bounds_type(item, obs.OBS_BOUNDS_NONE)
        obs.obs_sceneitem_set_alignment(item, 0) -- Mitte = Dreh-/Zoompunkt

        local pos = obs.vec2()
        pos.x = cw / 2 + t.x
        pos.y = ch / 2 + t.y
        obs.obs_sceneitem_set_pos(item, pos)

        local zoom = math.max(MIN_FACTOR, t.zoom or 1)
        local sc = obs.vec2()
        sc.x = base * zoom * safe_factor(t.sx)
        sc.y = base * zoom * safe_factor(t.sy)
        obs.obs_sceneitem_set_scale(item, sc)

        obs.obs_sceneitem_set_rot(item, t.rot)
    end)
    apply_perspective(tg, t, in_timer)
end

-- Aktuelle Ansicht des Elements (auch von Hand verschoben) in Preset-Werte umrechnen
local function read_transform(tg)
    local result = nil
    with_item(tg, function(item)
        local base, sw, sh, cw, ch = geometry(item)
        if base == nil then return end

        local pos = obs.vec2();   obs.obs_sceneitem_get_pos(item, pos)
        local scale = obs.vec2(); obs.obs_sceneitem_get_scale(item, scale)
        local rot = obs.obs_sceneitem_get_rot(item)
        local align = obs.obs_sceneitem_get_alignment(item)

        local W, H, fx, fy, sx, sy
        if obs.obs_sceneitem_get_bounds_type(item) ~= obs.OBS_BOUNDS_NONE then
            local b = obs.vec2(); obs.obs_sceneitem_get_bounds(item, b)
            W, H, fx, fy = b.x, b.y, 1, 1
            if obs.obs_sceneitem_get_bounds_type(item) == obs.OBS_BOUNDS_STRETCH then
                sx, sy = b.x / sw, b.y / sh
            else
                local s = math.min(b.x / sw, b.y / sh)
                sx, sy = s, s
            end
        else
            W, H, fx, fy = sw, sh, scale.x, scale.y
            sx, sy = scale.x, scale.y
        end

        -- Ankerpunkt laut Ausrichtung -> Mittelpunkt der Quelle
        local ox = (bit.band(align, 1) ~= 0) and 0 or ((bit.band(align, 2) ~= 0) and W or W / 2)
        local oy = (bit.band(align, 4) ~= 0) and 0 or ((bit.band(align, 8) ~= 0) and H or H / 2)
        local dx, dy = (W / 2 - ox) * fx, (H / 2 - oy) * fy
        local r = math.rad(rot)
        local cx = pos.x + dx * math.cos(r) - dy * math.sin(r)
        local cy = pos.y + dx * math.sin(r) + dy * math.cos(r)

        local tsx, tsy = sx / base, sy / base
        local zoom = math.min(math.abs(tsx), math.abs(tsy))
        if zoom < MIN_FACTOR then
            -- Quelle war auf (fast) 0 geschrumpft: als normal behandeln
            zoom, tsx, tsy = 1, 1, 1
        end
        while rot > 180 do rot = rot - 360 end
        while rot < -180 do rot = rot + 360 end

        result = { zoom = zoom, sx = tsx / zoom, sy = tsy / zoom, rot = rot,
                   x = cx - cw / 2, y = cy - ch / 2 }
    end)
    if result ~= nil then read_perspective(tg, result) end
    return result
end

----------------------------------------------------------------------------
-- Animation
----------------------------------------------------------------------------
local function ease(p)
    if S.easing == "linear" then return p end
    if S.easing == "out" then return 1 - (1 - p) ^ 3 end
    if p < 0.5 then return 4 * p * p * p end
    return 1 - ((-2 * p + 2) ^ 3) / 2
end

local timer_running = false

local function tick()
    local now = obs.os_gettime_ns()
    local any = false
    for _, st in pairs(states) do
        local anim = st.anim
        if anim ~= nil then
            local p = (now - anim.start) / (anim.dur * 1000000)
            if p > 1 then p = 1 end
            local e = ease(p)
            local t = {}
            for _, k in ipairs(VALUE_KEYS) do
                t[k] = anim.from[k] + (anim.to[k] - anim.from[k]) * e
            end
            st.current = t
            local ok, err = pcall(apply, st.target, t, true)
            if ok and anim.mask ~= nil then
                local m = {}
                for k in pairs(MASK_KEYS) do
                    m[k] = anim.mask.from[k] + (anim.mask.to[k] - anim.mask.from[k]) * e
                end
                st.cur_mask = m
                -- Während der Animation sichtbar, am Ende gewünschter Zustand
                local on = true
                if p >= 1 then on = anim.mask.to.on_end end
                ok, err = pcall(write_mask, st.target, m, on)
            end
            if not ok then
                obs.script_log(obs.LOG_WARNING, "Szenen-Zoom: Animation abgebrochen: " .. tostring(err))
                st.anim = nil
            elseif p >= 1 then
                st.anim = nil
            else
                any = true
            end
        end
    end
    if not any then
        timer_running = false
        obs.remove_current_callback()
    end
end

local function get_state(tg)
    local key = tg.scene .. "|" .. tg.source
    local st = states[key]
    if st == nil then
        st = { current = reset_state(), anim = nil, active_preset = nil }
        states[key] = st
    end
    st.target = tg
    return st
end

-- Startpunkt: laufende Animation, sonst die echte (evtl. von Hand geänderte) Lage
local function live_state(st)
    if st.anim ~= nil then return copy(st.current) end
    return read_transform(st.target) or copy(st.current)
end

-- mask (optional): Ziel-Maske { mw, mh, mx, my, mr, on_end }
local function animate_to(st, target, dur, mask)
    -- Effekt-Filter vorab anlegen (nicht im Animations-Timer)
    if mask ~= nil or (target.tx or 0) ~= 0 or (target.ty or 0) ~= 0 then
        local f = ensure_filter(st.target)
        if f ~= nil then obs.obs_source_release(f) end
    end
    local mask_anim = nil
    if mask ~= nil then
        local from = (st.anim ~= nil and st.anim.mask ~= nil and st.cur_mask) or read_mask(st.target)
        mask_anim = { from = from, to = mask }
    end
    if dur <= 0 then
        st.anim = nil
        st.current = copy(target)
        apply(st.target, st.current)
        if mask ~= nil then write_mask(st.target, mask, mask.on_end) end
        return
    end
    st.anim = { from = live_state(st), to = copy(target), start = obs.os_gettime_ns(), dur = dur,
                mask = mask_anim }
    if not timer_running then
        timer_running = true
        obs.timer_add(tick, 16)
    end
end

-- Ziele, die zur aktuell laufenden (Programm-)Szene gehören
local function active_states()
    local result = {}
    local cur = obs.obs_frontend_get_current_scene()
    if cur == nil then return result end
    local name = obs.obs_source_get_name(cur)
    obs.obs_source_release(cur)
    for _, tg in ipairs(targets) do
        if tg.scene == name and tg.source ~= "" then
            table.insert(result, get_state(tg))
        end
    end
    return result
end

----------------------------------------------------------------------------
-- Aktionen
----------------------------------------------------------------------------
local function preset_on(st, n)
    local p = st.target.presets[n]
    if p == nil then return end
    if S.toggle and st.active_preset == n then
        st.active_preset = nil
        animate_to(st, reset_state(), p.dur, st.mask_before)
        st.mask_before = nil
    else
        st.active_preset = n
        local m = nil
        if p.mask_use then
            -- Maske vor dem ersten Masken-Preset merken, um sie später wiederherzustellen
            if st.mask_before == nil then st.mask_before = read_mask(st.target) end
            m = { on_end = true }
            for k in pairs(MASK_KEYS) do m[k] = p[k] end
        end
        animate_to(st, p, p.dur, m)
    end
end

local function go_preset(n)
    for _, st in ipairs(active_states()) do preset_on(st, n) end
end

local function reset_on(st)
    st.active_preset = nil
    animate_to(st, reset_state(), S.duration, st.mask_before)
    st.mask_before = nil
end

local function go_reset()
    for _, st in ipairs(active_states()) do reset_on(st) end
end

local function reset_all()
    for _, tg in ipairs(targets) do
        if tg.scene ~= "" and tg.source ~= "" then reset_on(get_state(tg)) end
    end
end

local function step(fn)
    for _, st in ipairs(active_states()) do
        st.active_preset = nil
        local t = (st.anim ~= nil) and copy(st.anim.to) or live_state(st)
        fn(t)
        if t.zoom < 0.05 then t.zoom = 0.05 end
        animate_to(st, t, S.step_duration)
    end
end

local ACTIONS = {
    { "szenen_zoom_reset",     "Szenen-Zoom: Zurücksetzen",       go_reset },
    { "szenen_zoom_reset_all", "Szenen-Zoom: Alle zurücksetzen",  reset_all },
    { "szenen_zoom_in",        "Szenen-Zoom: Zoom +",             function() step(function(t) t.zoom = t.zoom + S.zoom_step end) end },
    { "szenen_zoom_out",       "Szenen-Zoom: Zoom -",             function() step(function(t) t.zoom = t.zoom - S.zoom_step end) end },
    { "szenen_zoom_rot_left",  "Szenen-Zoom: Drehen links",       function() step(function(t) t.rot = t.rot - S.rot_step end) end },
    { "szenen_zoom_rot_right", "Szenen-Zoom: Drehen rechts",      function() step(function(t) t.rot = t.rot + S.rot_step end) end },
    { "szenen_zoom_left",      "Szenen-Zoom: Verschieben links",  function() step(function(t) t.x = t.x - S.move_step end) end },
    { "szenen_zoom_right",     "Szenen-Zoom: Verschieben rechts", function() step(function(t) t.x = t.x + S.move_step end) end },
    { "szenen_zoom_up",        "Szenen-Zoom: Verschieben hoch",   function() step(function(t) t.y = t.y - S.move_step end) end },
    { "szenen_zoom_down",      "Szenen-Zoom: Verschieben runter", function() step(function(t) t.y = t.y + S.move_step end) end },
    { "szenen_zoom_tilt_up",   "Szenen-Zoom: Perspektive kippen oben",   function() step(function(t) t.tx = math.min(85, t.tx + S.tilt_step) end) end },
    { "szenen_zoom_tilt_down", "Szenen-Zoom: Perspektive kippen unten",  function() step(function(t) t.tx = math.max(-85, t.tx - S.tilt_step) end) end },
    { "szenen_zoom_tilt_left", "Szenen-Zoom: Perspektive kippen links",  function() step(function(t) t.ty = math.max(-85, t.ty - S.tilt_step) end) end },
    { "szenen_zoom_tilt_right","Szenen-Zoom: Perspektive kippen rechts", function() step(function(t) t.ty = math.min(85, t.ty + S.tilt_step) end) end },
}
-- Preset j für die gerade laufende Szene
for j = 1, NUM_PRESETS do
    table.insert(ACTIONS, { "szenen_zoom_preset_" .. j, "Szenen-Zoom: Preset " .. j .. " (laufende Szene)",
        function() go_preset(j) end })
end

-- Feste Hotkeys je Ziel: wirken immer auf dieses Ziel, egal welche Szene läuft
local function target_ready(i)
    local tg = targets[i]
    return tg ~= nil and tg.scene ~= "" and tg.source ~= ""
end
for i = 1, NUM_TARGETS do
    for j = 1, NUM_PRESETS do
        table.insert(ACTIONS, { "szenen_zoom_t" .. i .. "_preset_" .. j,
            "Szenen-Zoom: Ziel " .. i .. " – Preset " .. j,
            function() if target_ready(i) then preset_on(get_state(targets[i]), j) end end })
    end
    table.insert(ACTIONS, { "szenen_zoom_t" .. i .. "_reset",
        "Szenen-Zoom: Ziel " .. i .. " – Zurücksetzen",
        function() if target_ready(i) then reset_on(get_state(targets[i])) end end })
end

-- Button "Ansicht übernehmen": aktuelle Lage in Preset j von Ziel i schreiben
local function capture(i, j)
    local tg = targets[i]
    local t = read_transform(tg)
    if t == nil or my_settings == nil then
        obs.script_log(obs.LOG_WARNING, "Szenen-Zoom: Ziel " .. i .. " nicht gefunden (Szene/Quelle prüfen)")
        return false
    end
    obs.obs_data_set_double(my_settings, pk(i, j, "zoom"), t.zoom)
    obs.obs_data_set_double(my_settings, pk(i, j, "stx"), (math.abs(t.sx) - 1) * 100)
    obs.obs_data_set_double(my_settings, pk(i, j, "sty"), (math.abs(t.sy) - 1) * 100)
    obs.obs_data_set_bool(my_settings, pk(i, j, "mirx"), t.sx < 0)
    obs.obs_data_set_bool(my_settings, pk(i, j, "miry"), t.sy < 0)
    obs.obs_data_set_double(my_settings, pk(i, j, "rot"), t.rot)
    obs.obs_data_set_int(my_settings, pk(i, j, "x"), math.floor(t.x + 0.5))
    obs.obs_data_set_int(my_settings, pk(i, j, "y"), math.floor(t.y + 0.5))
    obs.obs_data_set_double(my_settings, pk(i, j, "tx"), t.tx)
    obs.obs_data_set_double(my_settings, pk(i, j, "ty"), t.ty)
    obs.obs_data_set_double(my_settings, pk(i, j, "fov"), t.fov)
    local m = read_mask(tg)
    obs.obs_data_set_bool(my_settings, pk(i, j, "mask_use"), m.on_end)
    if m.on_end then
        for k in pairs(MASK_KEYS) do obs.obs_data_set_double(my_settings, pk(i, j, k), m[k]) end
    end
    script_update(my_settings)

    local st = get_state(targets[i])
    st.anim = nil
    st.current = t
    st.active_preset = j
    st.mask_before = nil
    apply(targets[i], t) -- auf Mitte-Ausrichtung umstellen, sieht identisch aus
    return true          -- Eigenschaften-Fenster neu anzeigen
end

----------------------------------------------------------------------------
-- OBS-Skript-Schnittstelle
----------------------------------------------------------------------------
function script_description()
    return [[<h3>Szenen-Zoom</h3>
Zoomen, Verzerren, Drehen und Verschieben – animiert, per Hotkey oder Stream Deck.<br>
1. Oben ein Ziel (1–5) auswählen, Szene + Quelle darin eintragen.<br>
2. 8 Presets einstellen – oder die Quelle in OBS mit der Maus hinziehen
   und <b>„Ansicht übernehmen“</b> klicken.<br>
   Perspektive: Regler im Preset, oder im Filter „Szenen-Zoom Effekt“
   einstellen und dann übernehmen.<br>
   Maske (runde Ecken, Kreis, Rahmen): beim Ziel „Effekt-Filter anlegen“ klicken,
   dann im Filter „Szenen-Zoom Effekt“ der Quelle einstellen.<br>
   Benötigt das Plugin <b>Shader Filter</b> (obs-shaderfilter).<br>
3. <b>Einstellungen &gt; Hotkeys</b> → „Szenen-Zoom“ Tasten zuweisen:<br>
   „Ziel X – Preset Y“ wirkt immer auf genau dieses Ziel (5 × 8 Hotkeys).<br>
   „Preset Y (laufende Szene)“ wirkt auf das Ziel der gerade laufenden Szene.<br>
4. Am Stream Deck dieselbe Tastenkombination per <i>System &gt; Hotkey</i> auslösen.]]
end

function script_defaults(settings)
    obs.obs_data_set_default_int(settings, "edit_target", 1)
    obs.obs_data_set_default_int(settings, "duration", 500)
    obs.obs_data_set_default_int(settings, "step_duration", 200)
    obs.obs_data_set_default_string(settings, "easing", "inout")
    obs.obs_data_set_default_bool(settings, "toggle", true)
    obs.obs_data_set_default_double(settings, "zoom_step", 0.25)
    obs.obs_data_set_default_double(settings, "rot_step", 15)
    obs.obs_data_set_default_int(settings, "move_step", 100)
    obs.obs_data_set_default_double(settings, "tilt_step", 10)
    for i = 1, NUM_TARGETS do
        for j = 1, NUM_PRESETS do
            obs.obs_data_set_default_double(settings, pk(i, j, "zoom"), 1 + j * 0.25)
            obs.obs_data_set_default_double(settings, pk(i, j, "stx"), 0)
            obs.obs_data_set_default_double(settings, pk(i, j, "sty"), 0)
            obs.obs_data_set_default_bool(settings, pk(i, j, "mirx"), false)
            obs.obs_data_set_default_bool(settings, pk(i, j, "miry"), false)
            obs.obs_data_set_default_double(settings, pk(i, j, "rot"), 0)
            obs.obs_data_set_default_int(settings, pk(i, j, "x"), 0)
            obs.obs_data_set_default_int(settings, pk(i, j, "y"), 0)
            obs.obs_data_set_default_int(settings, pk(i, j, "dur"), 500)
            obs.obs_data_set_default_double(settings, pk(i, j, "tx"), 0)
            obs.obs_data_set_default_double(settings, pk(i, j, "ty"), 0)
            obs.obs_data_set_default_double(settings, pk(i, j, "fov"), 60)
            obs.obs_data_set_default_bool(settings, pk(i, j, "mask_use"), false)
            for k, v in pairs(MASK_DEFAULTS) do
                obs.obs_data_set_default_double(settings, pk(i, j, k), v)
            end
            obs.obs_data_set_default_bool(settings, pk(i, j, "open"), false)
        end
    end
end

function script_update(settings)
    my_settings = settings
    S.duration      = obs.obs_data_get_int(settings, "duration")
    S.step_duration = obs.obs_data_get_int(settings, "step_duration")
    S.easing        = obs.obs_data_get_string(settings, "easing")
    S.toggle        = obs.obs_data_get_bool(settings, "toggle")
    S.zoom_step     = obs.obs_data_get_double(settings, "zoom_step")
    S.rot_step      = obs.obs_data_get_double(settings, "rot_step")
    S.move_step     = obs.obs_data_get_int(settings, "move_step")
    S.tilt_step     = obs.obs_data_get_double(settings, "tilt_step")

    targets = {}
    for i = 1, NUM_TARGETS do
        local tg = {
            scene   = obs.obs_data_get_string(settings, "t" .. i .. "_scene"),
            source  = obs.obs_data_get_string(settings, "t" .. i .. "_source"),
            presets = {},
        }
        for j = 1, NUM_PRESETS do
            tg.presets[j] = {
                zoom = math.max(MIN_FACTOR, obs.obs_data_get_double(settings, pk(i, j, "zoom"))),
                sx   = to_factor(obs.obs_data_get_double(settings, pk(i, j, "stx")),
                                 obs.obs_data_get_bool(settings, pk(i, j, "mirx"))),
                sy   = to_factor(obs.obs_data_get_double(settings, pk(i, j, "sty")),
                                 obs.obs_data_get_bool(settings, pk(i, j, "miry"))),
                rot  = obs.obs_data_get_double(settings, pk(i, j, "rot")),
                x    = obs.obs_data_get_int(settings, pk(i, j, "x")),
                y    = obs.obs_data_get_int(settings, pk(i, j, "y")),
                dur  = obs.obs_data_get_int(settings, pk(i, j, "dur")),
                tx   = obs.obs_data_get_double(settings, pk(i, j, "tx")),
                ty   = obs.obs_data_get_double(settings, pk(i, j, "ty")),
                fov  = obs.obs_data_get_double(settings, pk(i, j, "fov")),
                mask_use = obs.obs_data_get_bool(settings, pk(i, j, "mask_use")),
            }
            for k in pairs(MASK_KEYS) do
                tg.presets[j][k] = obs.obs_data_get_double(settings, pk(i, j, k))
            end
        end
        targets[i] = tg
    end
end

-- Nur die Felder des ausgewählten Ziels anzeigen
local function update_visibility(props, settings)
    local sel = obs.obs_data_get_int(settings, "edit_target")
    for i = 1, NUM_TARGETS do
        obs.obs_property_set_visible(obs.obs_properties_get(props, "t" .. i .. "_group"), i == sel)
        obs.obs_property_set_visible(obs.obs_properties_get(props, "t" .. i .. "_fold"), i == sel)
        for j = 1, NUM_PRESETS do
            local open = obs.obs_data_get_bool(settings, pk(i, j, "open"))
            obs.obs_property_set_visible(obs.obs_properties_get(props, pk(i, j, "open")), i == sel)
            obs.obs_property_set_visible(obs.obs_properties_get(props, pk(i, j, "group")), i == sel and open)
        end
    end
end

function script_properties()
    local props = obs.obs_properties_create()

    -- Namenslisten einsammeln
    local scene_names = obs.obs_frontend_get_scene_names() or {}
    local source_names = {}
    for _, n in ipairs(scene_names) do table.insert(source_names, n) end
    local sources = obs.obs_enum_sources()
    if sources ~= nil then
        for _, src in ipairs(sources) do table.insert(source_names, obs.obs_source_get_name(src)) end
        obs.source_list_release(sources)
    end

    if not shaderfilter_available() and obs.OBS_TEXT_INFO ~= nil then
        obs.obs_properties_add_text(props, "sf_missing",
            "⚠ Plugin „Shader Filter“ (obs-shaderfilter) nicht installiert – Perspektive und Maske sind aus.",
            obs.OBS_TEXT_INFO)
    end

    -- Allgemein
    local el = obs.obs_properties_add_list(props, "easing", "Bewegung",
        obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(el, "Weich (ein/aus)", "inout")
    obs.obs_property_list_add_string(el, "Abbremsen", "out")
    obs.obs_property_list_add_string(el, "Linear", "linear")
    obs.obs_properties_add_bool(props, "toggle", "Preset erneut drücken = zurücksetzen")
    obs.obs_properties_add_int(props, "duration", "Dauer Zurücksetzen (ms)", 0, 10000, 50)

    local g = obs.obs_properties_create()
    obs.obs_properties_add_int(g, "step_duration", "Dauer pro Schritt (ms)", 0, 5000, 50)
    obs.obs_properties_add_float(g, "zoom_step", "Zoom-Schritt", 0.01, 5, 0.05)
    obs.obs_properties_add_float(g, "rot_step", "Dreh-Schritt (°)", 0.5, 180, 0.5)
    obs.obs_properties_add_int(g, "move_step", "Verschiebe-Schritt (px)", 1, 2000, 10)
    obs.obs_properties_add_float(g, "tilt_step", "Perspektive-Schritt (°)", 0.5, 45, 0.5)
    obs.obs_properties_add_group(props, "steps", "Einzelschritte (Zoom, Drehen, Verschieben, Perspektive)",
        obs.OBS_GROUP_NORMAL, g)

    obs.obs_properties_add_button(props, "reset_btn", "Laufende Szene zurücksetzen",
        function() go_reset(); return false end)
    obs.obs_properties_add_button(props, "reset_all_btn", "Alle Ziele zurücksetzen",
        function() reset_all(); return false end)

    -- Auswahl, welches Ziel bearbeitet wird
    local sel = obs.obs_properties_add_list(props, "edit_target", "Ziel bearbeiten",
        obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_INT)
    for i = 1, NUM_TARGETS do
        local tg = targets[i]
        local label = "Ziel " .. i
        if tg ~= nil and tg.scene ~= "" then label = label .. "  (" .. tg.scene .. ")" end
        obs.obs_property_list_add_int(sel, label, i)
    end
    obs.obs_property_set_modified_callback(sel, function(p, _, settings)
        update_visibility(p, settings)
        return true
    end)

    for i = 1, NUM_TARGETS do
        local tgrp = obs.obs_properties_create()
        local sl = obs.obs_properties_add_list(tgrp, "t" .. i .. "_scene", "Szene",
            obs.OBS_COMBO_TYPE_EDITABLE, obs.OBS_COMBO_FORMAT_STRING)
        obs.obs_property_list_add_string(sl, "", "")
        for _, n in ipairs(scene_names) do obs.obs_property_list_add_string(sl, n, n) end
        local ql = obs.obs_properties_add_list(tgrp, "t" .. i .. "_source", "Quelle darin",
            obs.OBS_COMBO_TYPE_EDITABLE, obs.OBS_COMBO_FORMAT_STRING)
        obs.obs_property_list_add_string(ql, "", "")
        for _, n in ipairs(source_names) do obs.obs_property_list_add_string(ql, n, n) end
        obs.obs_properties_add_button(tgrp, "t" .. i .. "_fx", "Effekt-Filter (Perspektive + Maske) an Quelle anlegen",
            function()
                local f = ensure_filter(targets[i])
                if f ~= nil then obs.obs_source_release(f) end
                return false
            end)
        obs.obs_properties_add_group(props, "t" .. i .. "_group", "Ziel " .. i, obs.OBS_GROUP_NORMAL, tgrp)

        -- Alle Presets dieses Ziels auf-/zuklappen
        local fold = obs.obs_properties_create()
        local function set_all(open)
            return function(p)
                if my_settings == nil then return false end
                for j = 1, NUM_PRESETS do obs.obs_data_set_bool(my_settings, pk(i, j, "open"), open) end
                update_visibility(p, my_settings)
                return true
            end
        end
        obs.obs_properties_add_button(fold, "t" .. i .. "_open_all", "▼ Alle Presets aufklappen", set_all(true))
        obs.obs_properties_add_button(fold, "t" .. i .. "_close_all", "▲ Alle Presets zuklappen", set_all(false))
        obs.obs_properties_add_group(props, "t" .. i .. "_fold", "Presets von Ziel " .. i, obs.OBS_GROUP_NORMAL, fold)

        for j = 1, NUM_PRESETS do
            local op = obs.obs_properties_add_bool(props, pk(i, j, "open"), "▸ Preset " .. j .. " aufklappen")
            obs.obs_property_set_modified_callback(op, function(p, _, settings)
                update_visibility(p, settings)
                return true
            end)
            local pg = obs.obs_properties_create()
            obs.obs_properties_add_button(pg, pk(i, j, "capture"), "📍 Aktuelle Ansicht übernehmen",
                function() return capture(i, j) end)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "zoom"), "Zoom (1 = normal)", 0.05, 10, 0.01)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "stx"), "Verzerren Breite (%, 0 = normal)", -90, 400, 1)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "sty"), "Verzerren Höhe (%, 0 = normal)", -90, 400, 1)
            obs.obs_properties_add_bool(pg, pk(i, j, "mirx"), "Horizontal spiegeln")
            obs.obs_properties_add_bool(pg, pk(i, j, "miry"), "Vertikal spiegeln")
            obs.obs_properties_add_float_slider(pg, pk(i, j, "rot"), "Drehung (°)", -360, 360, 0.5)
            obs.obs_properties_add_int(pg, pk(i, j, "x"), "Verschiebung X (px)", -10000, 10000, 10)
            obs.obs_properties_add_int(pg, pk(i, j, "y"), "Verschiebung Y (px)", -10000, 10000, 10)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "tx"), "Perspektive kippen oben/unten (°)", -85, 85, 0.5)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "ty"), "Perspektive kippen links/rechts (°)", -85, 85, 0.5)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "fov"), "Perspektive-Stärke (Blickwinkel °)", 5, 150, 1)
            obs.obs_properties_add_bool(pg, pk(i, j, "mask_use"), "Maske in diesem Preset ändern")
            obs.obs_properties_add_float_slider(pg, pk(i, j, "mw"), "Masken-Breite (%)", 1, 100, 0.5)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "mh"), "Masken-Höhe (%)", 1, 100, 0.5)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "mx"), "Maske verschieben X (%)", -50, 50, 0.5)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "my"), "Maske verschieben Y (%)", -50, 50, 0.5)
            obs.obs_properties_add_float_slider(pg, pk(i, j, "mr"), "Eckenradius (px)", 0, 1000, 1)
            obs.obs_properties_add_int(pg, pk(i, j, "dur"), "Dauer (ms)", 0, 10000, 50)
            obs.obs_properties_add_button(pg, pk(i, j, "test"), "▶ Preset " .. j .. " testen",
                function()
                    if targets[i] then preset_on(get_state(targets[i]), j) end
                    return false
                end)
            obs.obs_properties_add_group(props, pk(i, j, "group"), "Ziel " .. i .. " – Preset " .. j,
                obs.OBS_GROUP_NORMAL, pg)
        end
    end

    if my_settings ~= nil then update_visibility(props, my_settings) end
    return props
end

function script_load(settings)
    my_settings = settings
    script_update(settings)
    cleanup_old_filters()
    obs.obs_frontend_add_event_callback(function(event)
        if event == obs.OBS_FRONTEND_EVENT_FINISHED_LOADING
            or event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CHANGED then
            cleanup_old_filters()
        end
    end)
    for _, a in ipairs(ACTIONS) do
        local name, desc, fn = a[1], a[2], a[3]
        local id = obs.obs_hotkey_register_frontend(name, desc, function(pressed)
            if pressed then fn() end
        end)
        local arr = obs.obs_data_get_array(settings, name)
        obs.obs_hotkey_load(id, arr)
        obs.obs_data_array_release(arr)
        hotkeys[name] = id
    end
end

function script_save(settings)
    for name, id in pairs(hotkeys) do
        local arr = obs.obs_hotkey_save(id)
        obs.obs_data_set_array(settings, name, arr)
        obs.obs_data_array_release(arr)
    end
end

function script_unload()
    obs.timer_remove(tick)
    timer_running = false
end
