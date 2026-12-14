addon.name    = 'GearMaster';
addon.author  = 'Holyfreaky';
addon.version = '1.0.5';
addon.desc    = 'In-game equipment set builder for Ashita v4.';
addon.link    = 'https://www.ashitaxi.com/';

require('common');

local imgui = require('imgui');
local json  = require('json');

-- Optional Direct3D8 PNG icon experiment. Failure never prevents addon startup.
local gm_png_ffi, gm_png_d3d, gm_png_device, gm_png_C;
local gm_png_textures = {};
local gm_png_attempted = {};
local gm_png_available = false;
local gm_png_status = 'D3D8 module or device unavailable';
do
    local ok, ffi_mod, d3d_mod = pcall(function()
        return require('ffi'), require('d3d8');
    end);
    if ok and ffi_mod and d3d_mod then
        local dev_ok, dev = pcall(d3d_mod.get_device);
        if dev_ok and dev ~= nil then
            gm_png_ffi, gm_png_d3d, gm_png_device, gm_png_C = ffi_mod, d3d_mod, dev, ffi_mod.C;
            gm_png_available = true;
            gm_png_status = 'D3D8 available; PNG not yet attempted';
        end
    end
end

local function gm_png_get(slot)
    if not gm_png_available then return nil; end
    local key = tostring(slot or 'Main'):lower();
    if gm_png_attempted[key] then return gm_png_textures[key]; end
    gm_png_attempted[key] = true;
    local ok, texture = pcall(function()
        local path = AshitaCore:GetInstallPath() .. '\\addons\\GearMaster\\assets\\icons\\' .. key .. '.png';
        if not ashita.fs.exists(path) then gm_png_status = 'PNG missing: ' .. path; return nil; end
        local ptr = gm_png_ffi.new('IDirect3DTexture8*[1]');
        local hr = gm_png_C.D3DXCreateTextureFromFileA(gm_png_device, path, ptr);
        if hr ~= gm_png_C.S_OK then gm_png_status = 'D3DX load failed: ' .. tostring(hr); return nil; end
        return gm_png_d3d.gc_safe_release(gm_png_ffi.cast('IDirect3DTexture8*', ptr[0]));
    end);
    if ok then gm_png_textures[key] = texture;
        if texture ~= nil then gm_png_status = 'Texture loaded: ' .. key; end
    else gm_png_status = 'PNG error: ' .. tostring(texture); end
    return gm_png_textures[key];
end

-- FFXI resource item icons (Ashita v4 / D3D8). Cache one texture per item id.
-- Uses the same D3DX in-memory texture path as Ashita's EquipMon addon.
local gm_item_textures, gm_item_attempted = {}, {};
local gm_item_icon_status = 'Waiting for first item icon';
local function gm_item_texture(itemid)
    itemid = tonumber(itemid);
    if not gm_png_available or not itemid or itemid <= 0 or itemid >= 65535 then return nil; end
    if gm_item_attempted[itemid] then return gm_item_textures[itemid]; end
    gm_item_attempted[itemid] = true;
    local ok, tex = pcall(function()
        local res = AshitaCore:GetResourceManager():GetItemById(itemid);
        if res == nil or res.Bitmap == nil or tonumber(res.ImageSize or 0) <= 0 then return nil; end
        local ptr = gm_png_ffi.new('IDirect3DTexture8*[1]');
        local hr = gm_png_C.D3DXCreateTextureFromFileInMemoryEx(
            gm_png_device, res.Bitmap, res.ImageSize,
            0xFFFFFFFF, 0xFFFFFFFF, 1, 0,
            gm_png_C.D3DFMT_A8R8G8B8, gm_png_C.D3DPOOL_MANAGED,
            gm_png_C.D3DX_DEFAULT, gm_png_C.D3DX_DEFAULT,
            0xFF000000, nil, nil, ptr);
        if hr ~= gm_png_C.S_OK or ptr[0] == nil then return nil; end
        return gm_png_d3d.gc_safe_release(gm_png_ffi.cast('IDirect3DTexture8*', ptr[0]));
    end);
    if ok and tex ~= nil then
        gm_item_textures[itemid] = tex;
        gm_item_icon_status = 'FFXI item texture loaded: ' .. tostring(itemid);
    else
        gm_item_icon_status = 'FFXI icon fallback: ' .. tostring(itemid);
    end
    return gm_item_textures[itemid];
end

-- 0.6.54: isolated frame diagnostics. The 0.6.53 loader accidentally
-- looked for assets/icons/frame/*.png instead of assets/frame/*.png.
local gm_frame_textures = {};
local gm_frame_load_status = {};
local gm_frame_test_status = 'Frame diagnostic: pending';
local function gm_frame_get(name)
    if gm_frame_load_status[name] ~= nil then return gm_frame_textures[name]; end
    if not gm_png_available then
        gm_frame_load_status[name] = 'D3D8 unavailable';
        return nil;
    end
    local path = AshitaCore:GetInstallPath() .. '\\addons\\GearMaster\\assets\\frame\\' .. name .. '.png';
    local ok, result = pcall(function()
        if not ashita.fs.exists(path) then return nil, 'file missing'; end
        local ptr = gm_png_ffi.new('IDirect3DTexture8*[1]');
        local hr = gm_png_C.D3DXCreateTextureFromFileA(gm_png_device, path, ptr);
        if hr ~= gm_png_C.S_OK then return nil, 'D3DX HRESULT ' .. tostring(hr); end
        if ptr[0] == nil then return nil, 'null texture'; end
        return gm_png_d3d.gc_safe_release(gm_png_ffi.cast('IDirect3DTexture8*', ptr[0]));
    end);
    if ok and result ~= nil then
        gm_frame_textures[name] = result;
        gm_frame_load_status[name] = 'loaded';
    else
        gm_frame_load_status[name] = ok and 'load returned nil' or ('error: ' .. tostring(result));
    end
    return gm_frame_textures[name];
end

-- 0.6.55: Render corner images after the normal UI, restoring the cursor
-- after each image. No extra vertical layout space is reserved.
local function gm_vec2(a, b)
    if type(a) == 'number' and type(b) == 'number' then return a, b; end
    if a ~= nil then
        local ok, x, y = pcall(function() return a.x or a[1], a.y or a[2]; end);
        if ok and type(x) == 'number' and type(y) == 'number' then return x, y; end
    end
    return nil, nil;
end

-- Decorative frame images are draw-list overlays. They never submit ImGui
-- items or reposition the cursor, preventing parent-boundary assertions.
local function gm_frame_render()
    local names = {'top_left', 'top_right', 'bottom_left', 'bottom_right'};
    local loaded, drawn = 0, 0;
    for _, name in ipairs(names) do
        if gm_frame_get(name) ~= nil then loaded = loaded + 1; end
    end
    local ok, px, py, sx, sy = pcall(function()
        local wx, wy = gm_vec2(imgui.GetWindowPos());
        local ww, wh = gm_vec2(imgui.GetWindowSize());
        return wx, wy, ww, wh;
    end);
    if not ok or not px or not sx then
        gm_frame_test_status = 'Frame: coordinates unavailable'; return;
    end
    local icon_size, edge = 48, 5;
    local left, right = px + edge, px + sx - icon_size - edge;
    local top, bottom = py + 25, py + sy - icon_size - edge;
    local coords = {
        top_left = {left, top}, top_right = {right, top},
        bottom_left = {left, bottom}, bottom_right = {right, bottom}
    };
    for _, name in ipairs(names) do
        local tex = gm_frame_textures[name];
        if tex then
            local success = pcall(function()
                local dl = imgui.GetWindowDrawList();
                local id = tonumber(gm_png_ffi.cast('uint32_t', tex));
                assert(dl ~= nil and id ~= nil);
                local x, y = coords[name][1], coords[name][2];
                dl:AddImage(id, {x, y}, {x + icon_size, y + icon_size});
            end);
            if success then drawn = drawn + 1; end
        end
    end
    gm_frame_test_status = 'Frame corners: '..drawn..'/4 drawn; textures '..loaded..'/4';
end

-- 0.6.66: four scalable transparent PNG rails for the outer window.
-- Draw only; no ImGui items, cursor changes or new scroll areas.
local function gm_fantasy_png_window_rails()
    pcall(function()
        local x,y = gm_vec2(imgui.GetWindowPos());
        local w,h = gm_vec2(imgui.GetWindowSize());
        if not x or not y or not w or not h then return; end
        local dl = imgui.GetWindowDrawList();
        if not dl then return; end
        local rails = {
            {'top_rail',x+64,y+23,x+w-64,y+35},
            {'bottom_rail',x+64,y+h-18,x+w-64,y+h-6},
            {'left_rail',x+4,y+73,x+16,y+h-54},
            {'right_rail',x+w-16,y+73,x+w-4,y+h-54}
        };
        for _,r in ipairs(rails) do
            local tex = gm_frame_get(r[1]);
            if tex then
                local id = tonumber(gm_png_ffi.cast('uint32_t',tex));
                if id then dl:AddImage(id,{r[2],r[3]},{r[4],r[5]}); end
            end
        end
    end);
end

-- 0.6.62: subtle, purely decorative header filigree. This draws in screen
-- coordinates and never submits ImGui widgets or moves the layout cursor.
-- The four working PNG corner assets remain unchanged.
local function gm_fantasy_header_decoration()
    pcall(function()
        local wx, wy = gm_vec2(imgui.GetWindowPos());
        local ww, wh = gm_vec2(imgui.GetWindowSize());
        if not wx or not wy or not ww or ww < 400 then return; end
        local dl = imgui.GetWindowDrawList();
        if not dl then return; end
        local gold, gold_dim, blue = 0xFF5ABCEB, 0xFF326C9B, 0xFFE9B868;
        local center = wx + ww * 0.5;
        local y = wy + 29;
        -- Thin, restrained top ornament with an eight-point blue gemstone.
        dl:AddLine({wx+62, y}, {center-28, y}, gold_dim, 1.0);
        dl:AddLine({center+28, y}, {wx+ww-62, y}, gold_dim, 1.0);
        dl:AddLine({center-12, y}, {center, y-11}, gold, 1.5);
        dl:AddLine({center, y-11}, {center+12, y}, gold, 1.5);
        dl:AddLine({center+12, y}, {center, y+11}, gold, 1.5);
        dl:AddLine({center, y+11}, {center-12, y}, gold, 1.5);
        dl:AddLine({center, y-7}, {center+7, y}, blue, 2.0);
        dl:AddLine({center+7, y}, {center, y+7}, blue, 2.0);
        dl:AddLine({center, y+7}, {center-7, y}, blue, 2.0);
        dl:AddLine({center-7, y}, {center, y-7}, blue, 2.0);
        dl:AddLine({center-22, y-4}, {center-15, y}, gold_dim, 1.0);
        dl:AddLine({center+15, y}, {center+22, y-4}, gold_dim, 1.0);
    end);
end

-- Decorative gold corner accents for the two fixed content panels.
-- DrawList-only: does not create items, move cursors, or change scrolling.
local function gm_fantasy_panel_ornaments()
    pcall(function()
        local x, y = gm_vec2(imgui.GetWindowPos());
        local w, h = gm_vec2(imgui.GetWindowSize());
        if not x or not y or not w or not h or w < 160 or h < 140 then return; end
        local dl = imgui.GetWindowDrawList();
        if not dl then return; end
        local gold, dim = 0xFF73C9F5, 0xFF387EBA;
        local inset, reach = 6, 23;
        local l, r, t, b = x + inset, x + w - inset, y + inset, y + h - inset;
        -- Top and bottom corners; leave the central content area untouched.
        dl:AddLine({l,t+reach},{l,t},gold,1.3);
        dl:AddLine({l,t},{l+reach,t},gold,1.3);
        dl:AddLine({r-reach,t},{r,t},gold,1.3);
        dl:AddLine({r,t},{r,t+reach},gold,1.3);
        dl:AddLine({l,b-reach},{l,b},gold,1.3);
        dl:AddLine({l,b},{l+reach,b},gold,1.3);
        dl:AddLine({r-reach,b},{r,b},gold,1.3);
        dl:AddLine({r,b},{r,b-reach},gold,1.3);
        -- Fine ornamental underlines, kept short so text remains readable.
        dl:AddLine({l+reach+5,t},{l+60,t},dim,1.0);
        dl:AddLine({r-60,t},{r-reach-5,t},dim,1.0);
        -- Fine second contour and centered gold jewel (no texture stretching).
        dl:AddLine({l+3,t+reach},{l+3,b-reach},dim,0.8);
        dl:AddLine({r-3,t+reach},{r-3,b-reach},dim,0.8);
        dl:AddLine({l+reach,t+3},{r-reach,t+3},dim,0.8);
        dl:AddLine({l+reach,b-3},{r-reach,b-3},dim,0.8);
        local cx = (l+r)*0.5;
        dl:AddLine({cx-7,t+11},{cx,t+5},gold,1.2);
        dl:AddLine({cx,t+5},{cx+7,t+11},gold,1.2);
        dl:AddLine({cx+7,t+11},{cx,t+17},gold,1.2);
        dl:AddLine({cx,t+17},{cx-7,t+11},gold,1.2);
    end);
end

-- Draw the loaded PNG *inside* the last Selectable's rectangle.
-- Capture the rectangle before submitting Image; Image becomes the last ImGui item.
-- Preserve cursor position so the icon does not affect the catalog layout.
-- Catalog icons use ordinary inline ImGui.Image widgets.


local inventory = AshitaCore:GetMemoryManager():GetInventory();
local resources = AshitaCore:GetResourceManager();

local state = {
    open = { true },
    visible = false,
    activePage = 'Set Maker',
    selectedItem = nil,
    selectedSet = 'TP',
    selectedSlot = 'Main',
    selectedCategory = 'TP',
    selectedJob = 'Any',
    pendingDelete = nil,
    newSetName = { '', },
    newSetNameSize = 64,
    search = { '', },
    searchSize = 128,
    items = {},
    sets = {},
    actions = {},
    actionName = { '', },
    actionNameSize = 96,
    actionType = 'Weaponskill',
    spellPhase = 'Precast',
    spellPrecastSet = '',
    spellMidcastSet = '',
    spellRuleScope = 'Specific spell',
    spellRuleGroup = 'Enfeebling Magic',
    actionRuleScope = 'Specific action',
    buffIdInput = { '0' },
    actionLookup = { '' },
    buffLookup = { '' },
    buffRuleSet = '',
    buffRuleJob = 'Any',
    buffRules = {},
    lastBuffCheck = 0,
    buffStateKey = '',
    buffDiagnostic = 'Not checked',
    actionSet = '',
    status = 'Ready',
    lastScan = 0,
    autoEquip = false,
    activeJob = 'Unknown',
    lastAction = 'None',
    defaults = {},
    lastCombat = nil,
    lastJob = nil,
    pendingAction = nil,
    lastDefault = nil,
    lastDefaultEquip = 0,
    returnStatus = 'No action pending',
    dataLoaded = false,
    saveBlocked = false,
    pendingRestore = nil,
    backupNotice = '',
    spellDebug = 'No spell packets yet',
    filterSlotItems = { true },
    filterJobItems = { false },
    overlayVisible = true,
    equipmentIconMode = 'FFXI item icons',
    tpCandidate = '',
    overlayEdit = false,
    overlayEditStarting = false,
    overlayVisibleInput = { true },
    overlaySettings = { x = 24, y = 180, size = 1.0, color = { 0.90, 0.74, 0.46, 1.0 } },
};

local slots = {
    'Main', 'Sub', 'Range', 'Ammo',
    'Head', 'Body', 'Hands', 'Legs', 'Feet',
    'Neck', 'Waist', 'Ear1', 'Ear2', 'Ring1', 'Ring2', 'Back',
};

-- Ashita equipment slot ids (0-15), matching the visible set slot names above.
local equipped_slot_map = {
    [0] = 'Main', [1] = 'Sub', [2] = 'Range', [3] = 'Ammo',
    [4] = 'Head', [5] = 'Body', [6] = 'Hands', [7] = 'Legs',
    [8] = 'Feet', [9] = 'Neck', [10] = 'Waist', [11] = 'Ear1',
    [12] = 'Ear2', [13] = 'Ring1', [14] = 'Ring2', [15] = 'Back',
};

local categories = { 'Standard', 'Weaponskills', 'Precast', 'Midcast', 'Abilities', 'Other' };
local function display_category(category)
    local aliases = {
        TP = 'Standard', Idle = 'Standard', Weaponskill = 'Weaponskills',
        ['Job Ability'] = 'Abilities', ['Fast Cast'] = 'Precast',
        Cure = 'Midcast', ['Elemental Magic'] = 'Midcast',
        ['Enhancing Magic'] = 'Midcast', Custom = 'Other',
    };
    return aliases[category] or category or 'Other';
end
local slot_grid = {
    { 'Main', 'Sub', 'Range', 'Ammo' },
    { 'Head', 'Neck', 'Ear1', 'Ear2' },
    { 'Body', 'Hands', 'Ring1', 'Ring2' },
    { 'Back', 'Waist', 'Legs', 'Feet' },
};
local slot_index = {};
for index, slot in ipairs(slots) do slot_index[slot] = index - 1; end

local jobs = {
    'Any', 'WAR', 'MNK', 'WHM', 'BLM', 'RDM', 'THF', 'PLD', 'DRK',
    'BST', 'BRD', 'RNG', 'SAM', 'NIN', 'DRG', 'SMN', 'BLU', 'COR',
    'PUP', 'DNC', 'SCH', 'GEO', 'RUN'
};

-- Inventory and Wardrobe 1-8 container IDs used by Ashita v4.
local containers = {
    { id = 0,  name = 'Inventory' },
    { id = 8,  name = 'Wardrobe 1' },
    { id = 10, name = 'Wardrobe 2' },
    { id = 11, name = 'Wardrobe 3' },
    { id = 12, name = 'Wardrobe 4' },
    { id = 13, name = 'Wardrobe 5' },
    { id = 14, name = 'Wardrobe 6' },
    { id = 15, name = 'Wardrobe 7' },
    { id = 16, name = 'Wardrobe 8' },
};

-- Render an ImGui mouse pointer only while the GearMaster window is open.
-- Preserve the prior global setting so other addons are not changed permanently.
local cursor_previous = nil;
local function update_menu_cursor(visible)
    local ok, io = pcall(function() return imgui.GetIO(); end);
    if not ok or io == nil then return; end
    pcall(function()
        if visible then
            if cursor_previous == nil then cursor_previous = io.MouseDrawCursor; end
            io.MouseDrawCursor = true;
        elseif cursor_previous ~= nil then
            io.MouseDrawCursor = cursor_previous;
            cursor_previous = nil;
        end
    end);
end

-- v1.0.2: isolate each character profile in data/<character>/.
-- Keep the previous flat files intact during migration. Do not mix profiles.
local gm_character = nil;
-- A party name can remain cached on the character selection screen.
-- Require a valid player server ID before accepting a character as logged in.
local function gm_has_live_character()
    -- Party data may remain cached after logout.  Require an actual in-world
    -- entity for party member 0, not merely a remembered server ID.
    local ok, live = pcall(function()
        local memory = AshitaCore:GetMemoryManager();
        local party = memory:GetParty();
        local entity = memory:GetEntity();
        if not party or not entity then return false; end

        local server_id = party:GetMemberServerId(0);
        local target_index = party:GetMemberTargetIndex(0);
        local party_name = party:GetMemberName(0);
        if type(server_id) ~= 'number' or server_id <= 0
            or type(target_index) ~= 'number' or target_index <= 0
            or type(party_name) ~= 'string' or party_name == '' then
            return false;
        end

        local entity_name = entity:GetName(target_index);
        if type(entity_name) ~= 'string' or entity_name == ''
            or entity_name:lower() ~= party_name:lower() then
            return false;
        end
        -- Some Ashita builds expose entity server IDs.  If available, they
        -- must agree with the party record; otherwise fail closed on mismatch.
        local id_ok, entity_id = pcall(function()
            return entity:GetServerId(target_index);
        end);
        if id_ok and type(entity_id) == 'number' and entity_id > 0
            and entity_id ~= server_id then
            return false;
        end
        return true;
    end);
    return ok and live == true;
end
local function gm_detect_character()
    if not gm_has_live_character() then return nil; end
    local name = nil;
    pcall(function()
        local party = AshitaCore:GetMemoryManager():GetParty();
        if party ~= nil then name = party:GetMemberName(0); end
    end);
    if type(name) ~= 'string' or name == '' then
        pcall(function()
            local entity = AshitaCore:GetMemoryManager():GetEntity();
            local target = AshitaCore:GetMemoryManager():GetParty():GetMemberTargetIndex(0);
            if entity and target then name = entity:GetName(target); end
        end);
    end
    if type(name) ~= 'string' then return nil; end
    name = name:match('^%s*(.-)%s*$');
    if not name:match('^[%a][%a%d_%-]*$') then return nil; end
    return name:lower();
end
local function gm_data_root()
    return addon.path .. 'data\\';
end
local function gm_profile_dir()
    if not gm_character then return nil; end
    return gm_data_root() .. gm_character .. '\\';
end
local function data_path()
    local dir = gm_profile_dir();
    return dir and (dir .. 'sets.json') or nil;
end
local function overlay_settings_path()
    local dir = gm_profile_dir();
    return dir and (dir .. 'overlay.json') or nil;
end
local function gm_make_directory(path)
    local ok, exists = pcall(function() return ashita.fs.exists(path); end);
    if ok and exists then return true; end
    -- Ashita builds vary; try its filesystem API, then Windows CRT via FFI.
    pcall(function() if ashita.fs.create_directory then ashita.fs.create_directory(path); end end);
    pcall(function()
        local ffi = require('ffi');
        ffi.cdef('int _mkdir(const char *dirname);');
        ffi.C._mkdir(path);
    end);
    local verified, result = pcall(function() return ashita.fs.exists(path); end);
    return verified and result == true;
end
local function gm_prepare_profile()
    if not gm_character then return false; end
    if not gm_make_directory(gm_data_root()) or not gm_make_directory(gm_profile_dir()) then
        state.status = 'Cannot create character data directory; saving disabled.';
        return false;
    end
    -- Copy old flat-profile data into the new location without deleting originals.
    -- Never overwrite existing files; copy all backup generations as well.
    local migrations = {
        { gm_data_root() .. gm_character .. '_sets.json', data_path() },
        { gm_data_root() .. gm_character .. '_overlay.json', overlay_settings_path() },
    };
    for _, pair in ipairs(migrations) do
        local suffixes = { '' };
        if pair[2] == data_path() then
            suffixes = { '', '.bak', '.bak2', '.bak3', '.bak4', '.bak5', '.pre-restore' };
        end
        for _, suffix in ipairs(suffixes) do
            local old, new = pair[1] .. suffix, pair[2] .. suffix;
            local input = io.open(old, 'rb');
            if input then
                local content = input:read('*a'); input:close();
                local existing = io.open(new, 'rb');
                if existing then existing:close(); else
                    local out = io.open(new, 'wb');
                    if not out then state.status = 'Migration failed: cannot write character profile.'; return false; end
                    local wrote, closed = out:write(content), nil;
                    closed = out:close();
                    local check = io.open(new, 'rb');
                    local confirmed = check and check:read('*a');
                    if check then check:close(); end
                    if not wrote or not closed or confirmed ~= content then
                        state.status = 'Migration verification failed; original files retained.';
                        return false;
                    end
                end
            end
        end
    end
    return true;
end
local function clamp_number(value, minimum, maximum, fallback)
    if type(value) ~= 'number' or value ~= value then return fallback; end
    return math.max(minimum, math.min(maximum, value));
end

local function load_overlay_settings()
    local path = overlay_settings_path();
    if not path then return; end
    local f = io.open(path, 'rb');
    if not f then return; end
    local raw = f:read('*a'); f:close();
    local ok, settings = pcall(json.decode, raw);
    if not ok or type(settings) ~= 'table' then return; end
    local o = state.overlaySettings;
    o.x = clamp_number(settings.x, 0, 10000, o.x);
    o.y = clamp_number(settings.y, 0, 10000, o.y);
    o.size = clamp_number(settings.size, 0.6, 2.5, o.size);
    if type(settings.color) == 'table' then
        for i = 1, 4 do
            o.color[i] = clamp_number(settings.color[i], 0, 1, o.color[i]);
        end
    end
    if type(settings.visible) == 'boolean' then state.overlayVisible = settings.visible; end
    if settings.equipmentIconMode == 'Slot symbols' or settings.equipmentIconMode == 'FFXI item icons' then
        state.equipmentIconMode = settings.equipmentIconMode;
    end
end

local function save_overlay_settings()
    local settings = state.overlaySettings;
    local ok, payload = pcall(json.encode, {
        x = settings.x, y = settings.y, size = settings.size,
        color = settings.color, visible = state.overlayVisible,
        equipmentIconMode = state.equipmentIconMode,
    });
    if not ok or type(payload) ~= 'string' then
        state.status = 'Could not encode overlay settings.'; return false;
    end
    local path = overlay_settings_path();
    if not path then state.status = 'Character not identified; overlay save blocked.'; return false; end
    if not gm_prepare_profile() then return false; end
    local tmp = path .. '.tmp';
    local f = io.open(tmp, 'wb');
    if not f then state.status = 'Could not open overlay settings file.'; return false; end
    local written = f:write(payload);
    local closed = f:close();
    if not written or not closed then state.status = 'Could not write overlay settings.'; return false; end
    local old = io.open(path, 'rb');
    local previous = nil;
    if old then previous = old:read('*a'); old:close(); end
    local verify = io.open(tmp, 'rb');
    local staged = verify and verify:read('*a');
    if verify then verify:close(); end
    if staged ~= payload then
        state.status = 'Overlay settings verification failed; edits remain visible but unsaved.'; return false;
    end
    if previous ~= nil and not os.remove(path) then
        state.status = 'Could not replace overlay settings; original retained.'; return false;
    end
    if not os.rename(tmp, path) then
        local recovered = false;
        if previous ~= nil then
            local restore = io.open(path, 'wb');
            if restore then local wrote = restore:write(previous); local closed = restore:close(); recovered = wrote ~= nil and closed ~= nil; end
        end
        state.status = recovered and 'Overlay save failed; previous settings restored.'
            or 'CRITICAL: overlay save failed; check overlay.json and overlay.json.tmp.';
        return false;
    end
    state.status = 'Overlay options saved.';
    return true;
end

local overlay_palettes = {
    { name = 'Gold', rgba = { 0.90, 0.74, 0.46, 1.0 } },
    { name = 'White', rgba = { 1.0, 1.0, 1.0, 1.0 } },
    { name = 'Cyan', rgba = { 0.45, 0.87, 1.0, 1.0 } },
    { name = 'Green', rgba = { 0.47, 0.93, 0.57, 1.0 } },
    { name = 'Red', rgba = { 1.0, 0.42, 0.42, 1.0 } },
};

local function draw_overlay_options()
    local o = state.overlaySettings;
    imgui.Text('OVERLAY OPTIONS');
    imgui.TextWrapped('Customize the text-only TP status overlay. These options are saved separately from your equipment sets.');
    state.overlayVisibleInput[1] = state.overlayVisible;
    if imgui.Checkbox('Show overlay', state.overlayVisibleInput) then
        state.overlayVisible = state.overlayVisibleInput[1];
        save_overlay_settings();
    end
    imgui.Separator();
    imgui.Text('Text color:');
    for i, palette in ipairs(overlay_palettes) do
        if imgui.Button(palette.name .. '##overlaycolor') then
            for channel = 1, 4 do o.color[channel] = palette.rgba[channel]; end
            save_overlay_settings();
        end
        if i < #overlay_palettes then imgui.SameLine(); end
    end
    imgui.Text('Fine-tune RGB (each click changes by 5%):');
    local channels = { 'Red', 'Green', 'Blue' };
    for i, channel in ipairs(channels) do
        imgui.Text(('%s: %d%%'):format(channel, math.floor(o.color[i] * 100 + 0.5)));
        imgui.SameLine();
        if imgui.Button('-##overlay_' .. channel) then
            o.color[i] = clamp_number(o.color[i] - 0.05, 0, 1, o.color[i]);
            save_overlay_settings();
        end
        imgui.SameLine();
        if imgui.Button('+##overlay_' .. channel) then
            o.color[i] = clamp_number(o.color[i] + 0.05, 0, 1, o.color[i]);
            save_overlay_settings();
        end
    end
    imgui.Separator();
    imgui.Text(('Text size: %d%%'):format(math.floor(o.size * 100 + 0.5)));
    if imgui.Button('Smaller##overlay') then
        o.size = clamp_number(o.size - 0.1, 0.6, 2.5, o.size);
        save_overlay_settings();
    end
    imgui.SameLine();
    if imgui.Button('Larger##overlay') then
        o.size = clamp_number(o.size + 0.1, 0.6, 2.5, o.size);
        save_overlay_settings();
    end
    imgui.Separator();
    imgui.Text(('Position: X %d  /  Y %d'):format(o.x, o.y));
    if imgui.Button('Left##overlay') then o.x = math.max(0, o.x - 10); save_overlay_settings(); end
    imgui.SameLine();
    if imgui.Button('Right##overlay') then o.x = o.x + 10; save_overlay_settings(); end
    imgui.SameLine();
    if imgui.Button('Up##overlay') then o.y = math.max(0, o.y - 10); save_overlay_settings(); end
    imgui.SameLine();
    if imgui.Button('Down##overlay') then o.y = o.y + 10; save_overlay_settings(); end
    imgui.Separator();
    if imgui.Button(state.overlayEdit and 'Finish moving overlay' or 'Move overlay with mouse') then
        state.overlayEdit = not state.overlayEdit;
        if not state.overlayVisible then state.overlayVisible = true; end
        if state.overlayEdit then
            -- Place the drag window at the stored position only when edit mode starts.
            state.overlayEditStarting = true;
        else
            state.overlayEditStarting = false;
            -- The latest position was recorded during the preceding render frame.
            save_overlay_settings();
        end
    end
    if state.overlayEdit then
        imgui.TextWrapped('Drag the temporary overlay box to the desired position, then click Finish moving overlay.');
    else
        imgui.TextWrapped('The overlay is click-through during normal gameplay. Enable move mode to reposition it.');
    end
    if imgui.Button('Reset overlay defaults') then
        o.x, o.y, o.size = 24, 180, 1.0;
        o.color = { 0.90, 0.74, 0.46, 1.0 };
        state.overlayEdit = false;
        state.overlayEditStarting = false;
        save_overlay_settings();
    end
end

-- File safety: verify JSON before replacing data, and retain multiple backups.
local function read_file(path)
    local f = io.open(path, 'rb');
    if not f then return nil; end
    local content = f:read('*a'); f:close();
    return content;
end

local function write_file(path, content)
    local f = io.open(path, 'wb');
    if not f then return false; end
    local ok = f:write(content);
    local closed = f:close();
    return ok ~= nil and closed ~= nil;
end

local function validate_data(raw)
    if type(raw) ~= 'string' or raw == '' then return nil, 'Empty data'; end
    local ok, decoded = pcall(json.decode, raw);
    if not ok or type(decoded) ~= 'table' then return nil, 'Invalid JSON'; end
    local sets, actions, defaults;
    if decoded.sets ~= nil then
        sets = decoded.sets; actions = decoded.actions or {}; defaults = decoded.defaults or {};
    else
        sets = decoded; actions = {}; defaults = {};
    end
    if type(sets) ~= 'table' or type(actions) ~= 'table' or type(defaults) ~= 'table' then
        return nil, 'Invalid data structure';
    end
    for name, set in pairs(sets) do
        if type(name) ~= 'string' or type(set) ~= 'table' then
            return nil, 'Invalid set entry';
        end
    end
    if decoded.buffRules ~= nil and type(decoded.buffRules) ~= 'table' then return nil, 'Invalid buff rules'; end
    return { sets = sets, actions = actions, defaults = defaults, buffRules = decoded.buffRules or {} };
end

local function count_sets(sets)
    local n = 0;
    for _ in pairs(sets) do n = n + 1; end
    return n;
end

local function copy_verified(source, target)
    local raw = read_file(source);
    if not raw or not validate_data(raw) then return false; end
    return write_file(target, raw) and read_file(target) == raw;
end

-- .bak is the most recent prior version; .bak2 .. .bak5 are older.
local function rotate_backups(path)
    for i = 5, 2, -1 do
        local from = path .. (i == 2 and '.bak' or ('.bak' .. tostring(i - 1)));
        local to = path .. '.bak' .. tostring(i);
        if read_file(from) then
            if not copy_verified(from, to) then return false; end
        end
    end
    return copy_verified(path, path .. '.bak');
end

-- Rotate from the verified pre-save snapshot, not the newly saved file.
local function rotate_backups_from_pending(path, pending)
    local raw = read_file(pending);
    if not raw or not validate_data(raw) then return false; end
    for i = 5, 2, -1 do
        local from = path .. (i == 2 and '.bak' or ('.bak' .. tostring(i - 1)));
        local to = path .. '.bak' .. tostring(i);
        if read_file(from) and not copy_verified(from, to) then return false; end
    end
    return copy_verified(pending, path .. '.bak');
end

local function load_sets()
    if not gm_character then return; end
    if not gm_prepare_profile() then state.saveBlocked = true; return; end
    local raw = read_file(data_path());
    if raw == nil then
        state.dataLoaded = true;
        return;
    end
    local decoded, err = validate_data(raw);
    if not decoded then
        state.saveBlocked = true;
        -- The profile is identified even though its sets are unreadable.
        -- Permit the backup manager to offer recovery, never normal saves.
        state.dataLoaded = true;
        state.status = 'ERROR: sets.json invalid (' .. tostring(err) .. '). Restore backup.';
        return;
    end
    state.sets = decoded.sets;
    state.actions = decoded.actions;
    state.defaults = decoded.defaults;
    state.buffRules = decoded.buffRules or {};
    state.dataLoaded = true;
end

local function save_sets()
    if not gm_has_live_character() or gm_detect_character() ~= gm_character then
        state.status = 'Saving blocked: waiting for character login.';
        return false;
    end
    if not gm_character or state.saveBlocked or not state.dataLoaded then
        state.status = 'Saving blocked: restore a valid backup first.';
        return false;
    end
    local path = data_path();
    if not path then state.status = 'Character not identified; saving blocked.'; return false; end
    if not gm_prepare_profile() then return false; end
    local ok, payload = pcall(json.encode, { sets = state.sets, actions = state.actions, defaults = state.defaults, buffRules = state.buffRules });
    if not ok or not validate_data(payload) then
        state.status = 'Saving blocked: generated JSON is invalid.';
        return false;
    end
    local previous = read_file(path);
    if previous ~= nil and not validate_data(previous) then
        state.saveBlocked = true;
        state.status = 'Saving blocked: on-disk sets.json changed or is corrupt.';
        return false;
    end
    -- Stage and verify new data BEFORE touching backup history.
    local temp = path .. '.tmp';
    if not write_file(temp, payload) or read_file(temp) ~= payload then
        state.status = 'Temporary file verification failed; save cancelled.';
        return false;
    end
    -- Preserve the previous version independently until rotation completes.
    local pending = path .. '.bak.pending';
    if previous ~= nil and read_file(pending) ~= nil then
        state.status = 'Unresolved sets.json.bak.pending exists; recover or archive it before saving.';
        return false;
    end
    if previous ~= nil and (not write_file(pending, previous) or read_file(pending) ~= previous) then
        state.status = 'Could not stage previous version; save cancelled.';
        return false;
    end
    -- Windows cannot rename over an existing file.
    if previous ~= nil and not os.remove(path) then
        state.status = 'Could not replace sets.json; original preserved.';
        return false;
    end
    if not os.rename(temp, path) then
        local recovered = previous == nil or (write_file(path, previous) and read_file(path) == previous);
        state.status = recovered and 'Save failed; original sets.json recovered. Changes remain unsaved.'
            or 'CRITICAL: save failed and original recovery failed; check sets.json.bak and sets.json.tmp.';
        return false;
    end
    if previous ~= nil then
        -- Rotation only begins after the new sets.json is safely in place.
        -- Keep .bak.pending if rotation fails, for manual recovery.
        if not rotate_backups_from_pending(path, pending) then
            state.status = 'Sets saved, but backup rotation failed; keep sets.json.bak.pending.';
            return false;
        end
        os.remove(pending);
    end
    state.status = 'Saved ' .. count_sets(state.sets) .. ' sets. Previous versions: .bak to .bak5.';
    return true;
end

-- For UI actions that intentionally keep unsaved edits visible for retry.
local function gm_save_or_warn()
    if save_sets() then return true; end
    state.status = 'NOT SAVED: ' .. tostring(state.status) .. ' (edits remain in memory; retry Save sets).';
    return false;
end

local function restore_backup(suffix)
    if not gm_has_live_character() or gm_detect_character() ~= gm_character then
        state.status = 'Restore blocked: waiting for character login.';
        return false;
    end
    local path = data_path();
    if not path then return false; end
    local raw = read_file(path .. suffix);
    local decoded = raw and validate_data(raw);
    if not decoded then
        state.status = 'Restore cancelled: selected backup missing or invalid.';
        return false;
    end
    local original = read_file(path);
    if original ~= nil then
        -- Emergency copy is not part of the rotating history.
        if not write_file(path .. '.pre-restore', original) then
            state.status = 'Restore blocked: could not save pre-restore copy.';
            return false;
        end
    end
    local temp = path .. '.restore.tmp';
    if not write_file(temp, raw) or read_file(temp) ~= raw then
        state.status = 'Restore blocked: temporary file verification failed.';
        return false;
    end
    if original ~= nil and not os.remove(path) then
        state.status = 'Restore blocked: cannot replace current file.';
        return false;
    end
    if not os.rename(temp, path) then
        local recovered = original == nil or (write_file(path, original) and read_file(path) == original);
        state.status = recovered and 'Restore failed; original sets.json recovered.'
            or 'CRITICAL: restore failed; check sets.json.pre-restore and sets.json.restore.tmp.';
        return false;
    end
    state.sets, state.actions, state.defaults, state.buffRules = decoded.sets, decoded.actions, decoded.defaults, decoded.buffRules or {};
    state.libraryDraft, state.libraryDraftName, state.libraryEditSlot = nil, nil, nil;
    state.libraryPendingExit, state.libraryPendingSwitch, state.libraryShowUnsaved = nil, nil, false;
    state.pendingDelete, state.selectedItem, state.lastDefault = nil, nil, nil;
    state.saveBlocked = false;
    state.dataLoaded = true;
    state.selectedSet = 'TP';
    state.pendingDelete = nil;
    state.pendingAction = nil;
    state.lastDefault = nil;
    state.status = 'Restored ' .. count_sets(state.sets) .. ' sets from ' .. suffix .. '.';
    return true;
end

local function draw_backup_manager()
    imgui.Text('BACKUPS & RECOVERY');
    imgui.TextWrapped('Every successful save keeps up to five previous versions. Restore replaces sets, action rules, buff rules and job defaults.');
    imgui.Text('Current sets: ' .. count_sets(state.sets));
    if state.saveBlocked then
        imgui.TextWrapped('WARNING: saving is blocked because the data file could not be loaded safely.');
    end
    local path = data_path();
    -- Never expose restore/create controls for a cached profile during logout.
    if not gm_has_live_character() or not gm_character or gm_detect_character() ~= gm_character
        or not path or not state.dataLoaded then
        imgui.TextWrapped('Waiting for character login. Backup creation and restoration are disabled.');
        return;
    end
    for i = 1, 5 do
        local suffix = (i == 1) and '.bak' or ('.bak' .. tostring(i));
        local raw = read_file(path .. suffix);
        local decoded = raw and validate_data(raw);
        if decoded then
            imgui.Text(('%s - %d sets'):format(suffix, count_sets(decoded.sets)));
            imgui.SameLine();
            if state.pendingRestore == suffix then
                if imgui.Button('Confirm restore##' .. suffix) then
                    restore_backup(suffix);
                    state.pendingRestore = nil;
                end
                imgui.SameLine();
                if imgui.Button('Cancel##restore' .. suffix) then state.pendingRestore = nil; end
            else
                if imgui.Button('Restore##' .. suffix) then state.pendingRestore = suffix; end
            end
        elseif raw then
            imgui.Text(suffix .. ' - invalid (cannot restore)');
        end
    end
    -- If a save completed but rotation failed, the prior valid version
    -- remains available here rather than silently disappearing.
    local pendingRaw = read_file(path .. '.bak.pending');
    if pendingRaw and validate_data(pendingRaw) then
        imgui.Text('.bak.pending - previous version (recovery)');
        imgui.SameLine();
        if state.pendingRestore == '.bak.pending' then
            if imgui.Button('Confirm restore##pending') then
                restore_backup('.bak.pending'); state.pendingRestore = nil;
            end
            imgui.SameLine();
            if imgui.Button('Cancel##pending') then state.pendingRestore = nil; end
        elseif imgui.Button('Restore##pending') then state.pendingRestore = '.bak.pending'; end
    end
    if read_file(path .. '.pre-restore') then
        local decoded = validate_data(read_file(path .. '.pre-restore'));
        if decoded then
            imgui.Text(('.pre-restore - %d sets'):format(count_sets(decoded.sets)));
            imgui.SameLine();
            if state.pendingRestore == '.pre-restore' then
                if imgui.Button('Confirm restore##pre') then
                    restore_backup('.pre-restore'); state.pendingRestore = nil;
                end
                imgui.SameLine();
                if imgui.Button('Cancel##pre') then state.pendingRestore = nil; end
            elseif imgui.Button('Restore##pre') then state.pendingRestore = '.pre-restore'; end
        end
    end
    if not state.saveBlocked and imgui.Button('Create backup now') then
        -- Re-check at click time as logout can occur between UI frames.
        if not gm_has_live_character() or gm_detect_character() ~= gm_character then
            state.status = 'Backup blocked: waiting for character login.';
            return;
        end
        local raw = read_file(path);
        if raw and validate_data(raw) and rotate_backups(path) then
            state.status = 'Manual backup created.';
        else
            state.status = 'Backup not created: no valid saved file found.';
        end
    end
    imgui.TextWrapped('Emergency copy: data\\<character>\\sets.json.pre-restore. Keep an external backup too.');
end

local function item_name(id)
    local res = resources:GetItemById(id);
    if (res == nil or res.Name == nil) then return ('Item #%d'):format(id); end
    return res.Name[1] or ('Item #%d'):format(id);
end

-- Diagnostic: retain raw per-instance augment bytes without guessing their meaning.
local function gm_extra_hex(entry)
    if entry == nil then return nil; end
    local ok, value = pcall(function() return entry.Extra; end);
    if not ok or value == nil then return nil; end
    if type(value) == 'string' then
        return (value:gsub('.', function(c) return string.format('%02X', string.byte(c)); end));
    end
    local parts = {};
    for i = 0, 23 do
        local good, byte = pcall(function() return value[i]; end);
        if not good or byte == nil then break; end
        parts[#parts + 1] = string.format('%02X', tonumber(byte) or 0);
    end
    if #parts == 0 then return nil; end
    return table.concat(parts, ' ');
end

-- Universal augment decoder: FFXI basic augment records use 11-bit IDs and
-- 5-bit values. The client Extra field is per item instance (not per item ID).
-- Unknown IDs are intentionally not assigned a guessed stat name.
-- Packer 1.15b definitions embedded for standalone installation.
-- Source: ThornyFFXI/Packer (GPL-3.0), augments.xml.
local gm_augment_definitions = { [0] = {}, [1] = {} };
gm_augment_definitions[0][1] = { { stat = 'HP', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][2] = { { stat = 'HP', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][3] = { { stat = 'HP', offset = 65, multiplier = 1, percent = false } };
gm_augment_definitions[0][4] = { { stat = 'HP', offset = 97, multiplier = 1, percent = false } };
gm_augment_definitions[0][5] = { { stat = 'HP', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][6] = { { stat = 'HP', offset = 33, multiplier = -1, percent = false } };
gm_augment_definitions[0][7] = { { stat = 'HP', offset = 65, multiplier = -1, percent = false } };
gm_augment_definitions[0][8] = { { stat = 'HP', offset = 97, multiplier = -1, percent = false } };
gm_augment_definitions[0][9] = { { stat = 'MP', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][10] = { { stat = 'MP', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][11] = { { stat = 'MP', offset = 65, multiplier = 1, percent = false } };
gm_augment_definitions[0][12] = { { stat = 'MP', offset = 97, multiplier = 1, percent = false } };
gm_augment_definitions[0][13] = { { stat = 'MP', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][14] = { { stat = 'MP', offset = 33, multiplier = -1, percent = false } };
gm_augment_definitions[0][15] = { { stat = 'MP', offset = 65, multiplier = -1, percent = false } };
gm_augment_definitions[0][16] = { { stat = 'MP', offset = 97, multiplier = -1, percent = false } };
gm_augment_definitions[0][17] = { { stat = 'HP', offset = 1, multiplier = 1, percent = false }, { stat = 'MP', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][18] = { { stat = 'HP', offset = 33, multiplier = 1, percent = false }, { stat = 'MP', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][19] = { { stat = 'HP', offset = 1, multiplier = 1, percent = false }, { stat = 'MP', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][20] = { { stat = 'HP', offset = 33, multiplier = 1, percent = false }, { stat = 'MP', offset = 33, multiplier = -1, percent = false } };
gm_augment_definitions[0][21] = { { stat = 'HP', offset = 1, multiplier = -1, percent = false }, { stat = 'MP', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][22] = { { stat = 'HP', offset = 33, multiplier = -1, percent = false }, { stat = 'MP', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][23] = { { stat = 'Accuracy', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][24] = { { stat = 'Accuracy', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][25] = { { stat = 'Attack', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][26] = { { stat = 'Attack', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][27] = { { stat = 'Rng.Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][28] = { { stat = 'Rng.Acc.', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][29] = { { stat = 'Rng.Atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][30] = { { stat = 'Rng.Atk.', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][31] = { { stat = 'Evasion', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][32] = { { stat = 'Evasion', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][33] = { { stat = 'DEF', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][34] = { { stat = 'DEF', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][35] = { { stat = 'Mag. Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][36] = { { stat = 'Mag. Acc.', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][37] = { { stat = 'Mag. Evasion', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][38] = { { stat = 'Mag. Evasion', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][39] = { { stat = 'Enmity', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][40] = { { stat = 'Enmity', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][41] = { { stat = 'Crit.hit rate', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][42] = { { stat = 'Enemy crit. hit rate ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][43] = { { stat = '\'Charm\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][44] = { { stat = '\'Store TP\'', offset = 1, multiplier = 1, percent = false }, { stat = '\'Subtle Blow\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][45] = { { stat = 'DMG:', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][46] = { { stat = 'DMG:', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][47] = { { stat = 'Delay:', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][48] = { { stat = 'Delay:', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][49] = { { stat = 'Haste', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][50] = { { stat = '\'Slow\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][51] = { { stat = 'HP recovered while healing ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][52] = { { stat = 'MP recovered while healing ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][53] = { { stat = 'Spell interruption rate down ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][54] = { { stat = 'Phys. dmg. taken ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][55] = { { stat = 'Magic dmg. taken ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][56] = { { stat = 'Breath dmg. taken ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][57] = { { stat = 'Magic crit. hit rate ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][58] = { { stat = '\'Mag.Def.Bns.\'', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][59] = { { stat = 'Latent effect: \'Regain\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][60] = { { stat = 'Latent effect: \'Refresh\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][61] = { { stat = 'Occ. inc. resist. to stat. ailments ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][62] = { { stat = 'Accuracy', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][63] = { { stat = 'Rng.Acc.', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][64] = { { stat = 'Mag. Acc.', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][65] = { { stat = 'Attack', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][66] = { { stat = 'Rng.Atk.', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][67] = { { stat = 'All Songs', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][68] = { { stat = 'Accuracy', offset = 1, multiplier = 1, percent = false }, { stat = 'Attack', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][69] = { { stat = 'Rng.Acc.', offset = 1, multiplier = 1, percent = false }, { stat = 'Rng.Atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][70] = { { stat = 'Mag. Acc.', offset = 1, multiplier = 1, percent = false }, { stat = '\'Mag. Atk. Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][71] = { { stat = 'Damage taken', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][74] = { { stat = 'Cap. Point', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][75] = { { stat = 'Cap. Point', offset = 33, multiplier = 1, percent = true } };
gm_augment_definitions[0][76] = { { stat = 'DMG:', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][77] = { { stat = 'Delay:', offset = 33, multiplier = -1, percent = true } };
gm_augment_definitions[0][78] = { { stat = 'HP', offset = 1, multiplier = 2, percent = false } };
gm_augment_definitions[0][79] = { { stat = 'HP', offset = 1, multiplier = 3, percent = false } };
gm_augment_definitions[0][80] = { { stat = 'Mag. Acc.', offset = 1, multiplier = 1, percent = false }, { stat = 'Magic Damage', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][81] = { { stat = 'Evasion', offset = 1, multiplier = 1, percent = false }, { stat = 'Mag. Evasion', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][82] = { { stat = 'MP', offset = 1, multiplier = 2, percent = false } };
gm_augment_definitions[0][83] = { { stat = 'MP', offset = 1, multiplier = 3, percent = false } };
gm_augment_definitions[0][96] = { { stat = 'Pet: Accuracy', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: Rng. Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][97] = { { stat = 'Pet: Attack', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: Rng.Atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][98] = { { stat = 'Pet: Evasion', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][99] = { { stat = 'Pet: DEF', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][100] = { { stat = 'Pet: Mag. Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][101] = { { stat = 'Pet: \'Mag. Atk. Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][102] = { { stat = 'Pet: Crit.hit rate ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][103] = { { stat = 'Pet: Enemy crit. hit rate ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][104] = { { stat = 'Pet: Enmity', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][105] = { { stat = 'Pet: Enmity', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][106] = { { stat = 'Pet: Accuracy', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: Rng. Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][107] = { { stat = 'Pet: Attack', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: Rng.Atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][108] = { { stat = 'Pet: Mag. Acc.', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: \'Mag. Atk. Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][109] = { { stat = 'Pet: \'Dbl.Atk.\'', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: Crit.hit rate ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][110] = { { stat = 'Pet: \'Regen\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][111] = { { stat = 'Pet: Haste', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][112] = { { stat = 'Pet: Damage taken ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][113] = { { stat = 'Pet: Rng.Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][114] = { { stat = 'Pet: Rng.Atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][115] = { { stat = 'Pet: \'Store TP\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][116] = { { stat = 'Pet: \'Subtle Blow\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][117] = { { stat = 'Pet: Mag. Evasion', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][118] = { { stat = 'Pet: Phys. dmg. taken ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][119] = { { stat = 'Pet: \'Mag.Def.Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][120] = { { stat = 'Avatar: \'Mag. Atk. Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][121] = { { stat = 'Pet: Breath', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][122] = { { stat = 'Pet: TP Bonus', offset = 1, multiplier = 20, percent = false } };
gm_augment_definitions[0][123] = { { stat = 'Pet: \'Dbl. Atk.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][124] = { { stat = 'Pet: Acc.', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: R.Acc.', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: Atk.', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: R.Atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][125] = { { stat = 'Pet: M.Acc.', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: M.Dmg.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][126] = { { stat = 'Pet: Magic Damage', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][127] = { { stat = 'Pet: Magic dmg. taken ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][133] = { { stat = '\'Mag. Atk. Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][134] = { { stat = '\'Mag.Def.Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][137] = { { stat = '\'Regen\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][138] = { { stat = '\'Refresh\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][139] = { { stat = '\'Rapid Shot\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][140] = { { stat = '\'Fast Cast\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][141] = { { stat = '\'Conserve MP\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][142] = { { stat = '\'Store TP\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][143] = { { stat = '\'Dbl.Atk.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][144] = { { stat = '\'Triple Atk.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][145] = { { stat = '\'Counter\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][146] = { { stat = '\'Dual Wield\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][147] = { { stat = '\'Treasure Hunter\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][148] = { { stat = '\'Gilfinder\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][151] = { { stat = '\'Martial Arts\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][153] = { { stat = '\'Shield Mastery\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][176] = { { stat = '\'Resist Sleep\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][177] = { { stat = '\'Resist Poison\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][178] = { { stat = '\'Resist Paralyze\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][179] = { { stat = '\'Resist Blind\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][180] = { { stat = '\'Resist Silence\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][181] = { { stat = '\'Resist Petrify\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][182] = { { stat = '\'Resist Virus\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][183] = { { stat = '\'Resist Curse\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][184] = { { stat = '\'Resist Stun\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][185] = { { stat = '\'Resist Bind\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][186] = { { stat = '\'Resist Gravity\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][187] = { { stat = '\'Resist Slow\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][188] = { { stat = '\'Resist Charm\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][194] = { { stat = '\'Kick Attacks\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][195] = { { stat = '\'Subtle Blow\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][198] = { { stat = '\'Zanshin\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][211] = { { stat = '\'Snapshot\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][212] = { { stat = '\'Recycle\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][215] = { { stat = '\'Ninja tool expertise\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][233] = { { stat = '\'Blood Boon\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][237] = { { stat = '\'Occult Acumen\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][257] = { { stat = 'Hand-to-Hand skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][258] = { { stat = 'Dagger skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][259] = { { stat = 'Sword skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][260] = { { stat = 'Great Sword skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][261] = { { stat = 'Axe skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][262] = { { stat = 'Great Axe skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][263] = { { stat = 'Scythe skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][264] = { { stat = 'Polearm skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][265] = { { stat = 'Katana skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][266] = { { stat = 'Great Katana skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][267] = { { stat = 'Club skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][268] = { { stat = 'Staff skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][278] = { { stat = 'Melee skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][279] = { { stat = 'Ranged skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][280] = { { stat = 'Magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][281] = { { stat = 'Archery skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][282] = { { stat = 'Marksmanship skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][283] = { { stat = 'Throwing skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][286] = { { stat = 'Shield skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][288] = { { stat = 'Divine magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][289] = { { stat = 'Healing magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][290] = { { stat = 'Enha.mag. skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][291] = { { stat = 'Enfb.mag. skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][292] = { { stat = 'Elem. magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][293] = { { stat = 'Dark magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][294] = { { stat = 'Summoning magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][295] = { { stat = 'Ninjutsu skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][296] = { { stat = 'Singing skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][297] = { { stat = 'String instrument skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][298] = { { stat = 'Wind instrument skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][299] = { { stat = 'Blue Magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][300] = { { stat = 'Geomancy Skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][301] = { { stat = 'Handbell Skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][320] = { { stat = '\'Blood Pact\' ability delay ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][321] = { { stat = '\'Avatar perpetuation cost\' ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][322] = { { stat = 'Song spellcasting time ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][323] = { { stat = '\'Cure\' spellcasting time ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[0][324] = { { stat = '\'Call Beast\' ability delay ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][325] = { { stat = '\'Quick Draw\' ability delay ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][326] = { { stat = 'Weapon Skill Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][327] = { { stat = 'Weapon skill damage ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][328] = { { stat = 'Crit. hit damage ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][329] = { { stat = '\'Cure\' potency ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][330] = { { stat = '\'Waltz\' potency ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][331] = { { stat = '\'Waltz\' ability delay ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][332] = { { stat = 'Sklchn.dmg.', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][333] = { { stat = '\'Conserve TP\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][334] = { { stat = 'Magic burst dmg.', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][335] = { { stat = 'Mag. crit. hit dmg. ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][336] = { { stat = '\'Sic\' and \'Ready\' ability delay ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][337] = { { stat = 'Song recast delay ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][338] = { { stat = '\'Barrage\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][339] = { { stat = '\'Elemental Siphon\'', offset = 1, multiplier = 5, percent = false } };
gm_augment_definitions[0][340] = { { stat = '\'Phantom Roll\' ability delay ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][341] = { { stat = '\'Repair\' potency ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][342] = { { stat = '\'Waltz\' TP cost ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][343] = { { stat = '\'Drain\' and \'Aspir\' potency ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][350] = { { stat = 'Occ. maximizes magic accuracy ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][351] = { { stat = 'Occ. quickens spellcasting ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][352] = { { stat = 'Occ. grants dmg. bonus based on TP ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][353] = { { stat = 'TP Bonus ', offset = 1, multiplier = 50, percent = false } };
gm_augment_definitions[0][354] = { { stat = 'Quadruple Attack ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][356] = { { stat = 'Potency of \'Cure\' effect received', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][360] = { { stat = 'Save TP ', offset = 1, multiplier = 10, percent = false } };
gm_augment_definitions[0][362] = { { stat = 'Magic Damage ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][363] = { { stat = 'Chance of successful block ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][366] = { { stat = 'Blood Pact ab. del. II ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][368] = { { stat = 'Phalanx ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][369] = { { stat = 'Blood Pact Dmg.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][370] = { { stat = '\'Rev. Flourish\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][371] = { { stat = '\'Regen\' potency', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][372] = { { stat = '\'Embolden\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][512] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][513] = { { stat = 'DEX', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][514] = { { stat = 'VIT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][515] = { { stat = 'AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][516] = { { stat = 'INT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][517] = { { stat = 'MND', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][518] = { { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][519] = { { stat = 'STR', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][520] = { { stat = 'DEX', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][521] = { { stat = 'VIT', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][522] = { { stat = 'AGI', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][523] = { { stat = 'INT', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][524] = { { stat = 'MND', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][525] = { { stat = 'CHR', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][526] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'DEX', offset = 1, multiplier = -0.5, percent = false }, { stat = 'VIT', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][527] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'DEX', offset = 1, multiplier = -0.5, percent = false }, { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][528] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'VIT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][529] = { { stat = 'STR', offset = 1, multiplier = -0.5, percent = false }, { stat = 'DEX', offset = 1, multiplier = 1, percent = false }, { stat = 'VIT', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][530] = { { stat = 'STR', offset = 1, multiplier = -0.5, percent = false }, { stat = 'DEX', offset = 1, multiplier = 1, percent = false }, { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][531] = { { stat = 'DEX', offset = 1, multiplier = 1, percent = false }, { stat = 'VIT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][532] = { { stat = 'STR', offset = 1, multiplier = -0.5, percent = false }, { stat = 'DEX', offset = 1, multiplier = -0.5, percent = false }, { stat = 'VIT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][533] = { { stat = 'STR', offset = 1, multiplier = -0.5, percent = false }, { stat = 'VIT', offset = 1, multiplier = 1, percent = false }, { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][534] = { { stat = 'DEX', offset = 1, multiplier = -0.5, percent = false }, { stat = 'VIT', offset = 1, multiplier = 1, percent = false }, { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][535] = { { stat = 'STR', offset = 1, multiplier = -0.5, percent = false }, { stat = 'DEX', offset = 1, multiplier = -0.5, percent = false }, { stat = 'AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][536] = { { stat = 'STR', offset = 1, multiplier = -0.5, percent = false }, { stat = 'VIT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][537] = { { stat = 'DEX', offset = 1, multiplier = -0.5, percent = false }, { stat = 'VIT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][538] = { { stat = 'AGI', offset = 1, multiplier = 1, percent = false }, { stat = 'INT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'MND', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][539] = { { stat = 'AGI', offset = 1, multiplier = 1, percent = false }, { stat = 'INT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'CHR', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][540] = { { stat = 'AGI', offset = 1, multiplier = 1, percent = false }, { stat = 'MND', offset = 1, multiplier = -0.5, percent = false }, { stat = 'CHR', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][541] = { { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false }, { stat = 'INT', offset = 1, multiplier = 1, percent = false }, { stat = 'MND', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][542] = { { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false }, { stat = 'INT', offset = 1, multiplier = 1, percent = false }, { stat = 'CHR', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][543] = { { stat = 'INT', offset = 1, multiplier = 1, percent = false }, { stat = 'MND', offset = 1, multiplier = -0.5, percent = false }, { stat = 'CHR', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][544] = { { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false }, { stat = 'INT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'MND', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][545] = { { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false }, { stat = 'MND', offset = 1, multiplier = 1, percent = false }, { stat = 'CHR', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][546] = { { stat = 'INT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'MND', offset = 1, multiplier = 1, percent = false }, { stat = 'CHR', offset = 1, multiplier = -0.5, percent = false } };
gm_augment_definitions[0][547] = { { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false }, { stat = 'INT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][548] = { { stat = 'AGI', offset = 1, multiplier = -0.5, percent = false }, { stat = 'MND', offset = 1, multiplier = -0.5, percent = false }, { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][549] = { { stat = 'INT', offset = 1, multiplier = -0.5, percent = false }, { stat = 'MND', offset = 1, multiplier = -0.5, percent = false }, { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][550] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'DEX', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][551] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'VIT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][552] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][553] = { { stat = 'DEX', offset = 1, multiplier = 1, percent = false }, { stat = 'AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][554] = { { stat = 'INT', offset = 1, multiplier = 1, percent = false }, { stat = 'MND', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][555] = { { stat = 'MND', offset = 1, multiplier = 1, percent = false }, { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][556] = { { stat = 'INT', offset = 1, multiplier = 1, percent = false }, { stat = 'MND', offset = 1, multiplier = 1, percent = false }, { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][557] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][558] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'INT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][559] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'MND', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][740] = { { stat = 'DMG:', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][741] = { { stat = 'DMG:', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][742] = { { stat = 'DMG:', offset = 65, multiplier = 1, percent = false } };
gm_augment_definitions[0][743] = { { stat = 'DMG:', offset = 97, multiplier = 1, percent = false } };
gm_augment_definitions[0][744] = { { stat = 'DMG:', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][745] = { { stat = 'DMG:', offset = 33, multiplier = -1, percent = false } };
gm_augment_definitions[0][746] = { { stat = 'DMG:', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][747] = { { stat = 'DMG:', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][748] = { { stat = 'DMG:', offset = 65, multiplier = 1, percent = false } };
gm_augment_definitions[0][749] = { { stat = 'DMG:', offset = 97, multiplier = 1, percent = false } };
gm_augment_definitions[0][750] = { { stat = 'DMG:', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][751] = { { stat = 'DMG:', offset = 33, multiplier = -1, percent = false } };
gm_augment_definitions[0][752] = { { stat = 'Delay:', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][753] = { { stat = 'Delay:', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][754] = { { stat = 'Delay:', offset = 65, multiplier = 1, percent = false } };
gm_augment_definitions[0][755] = { { stat = 'Delay:', offset = 97, multiplier = 1, percent = false } };
gm_augment_definitions[0][756] = { { stat = 'Delay:', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][757] = { { stat = 'Delay:', offset = 33, multiplier = -1, percent = false } };
gm_augment_definitions[0][758] = { { stat = 'Delay:', offset = 65, multiplier = -1, percent = false } };
gm_augment_definitions[0][759] = { { stat = 'Delay:', offset = 97, multiplier = -1, percent = false } };
gm_augment_definitions[0][760] = { { stat = 'Delay:', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][761] = { { stat = 'Delay:', offset = 33, multiplier = 1, percent = false } };
gm_augment_definitions[0][762] = { { stat = 'Delay:', offset = 65, multiplier = 1, percent = false } };
gm_augment_definitions[0][763] = { { stat = 'Delay:', offset = 97, multiplier = 1, percent = false } };
gm_augment_definitions[0][764] = { { stat = 'Delay:', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][765] = { { stat = 'Delay:', offset = 33, multiplier = -1, percent = false } };
gm_augment_definitions[0][766] = { { stat = 'Delay:', offset = 65, multiplier = -1, percent = false } };
gm_augment_definitions[0][767] = { { stat = 'Delay:', offset = 97, multiplier = -1, percent = false } };
gm_augment_definitions[0][768] = { { stat = 'Fire resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][769] = { { stat = 'Ice resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][770] = { { stat = 'Wind resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][771] = { { stat = 'Earth resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][772] = { { stat = 'Lightning resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][773] = { { stat = 'Water resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][774] = { { stat = 'Light resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][775] = { { stat = 'Dark resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][776] = { { stat = 'Fire resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][777] = { { stat = 'Ice resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][778] = { { stat = 'Wind resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][779] = { { stat = 'Earth resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][780] = { { stat = 'Lightning resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][781] = { { stat = 'Water resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][782] = { { stat = 'Light resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][783] = { { stat = 'Dark resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][784] = { { stat = 'Fire resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Water resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][785] = { { stat = 'Fire resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Ice resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][786] = { { stat = 'Ice resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Wind resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][787] = { { stat = 'Wind resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Earth resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][788] = { { stat = 'Earth resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Lightning resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][789] = { { stat = 'Lightning resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Water resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][790] = { { stat = 'Light resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Dark resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][791] = { { stat = 'Light resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Dark resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][792] = { { stat = 'Fire resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Wind resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Lightning resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Light resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][793] = { { stat = 'Ice resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Earth resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Water resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Dark resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][794] = { { stat = 'Fire resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Ice resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Wind resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Earth resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Lightning resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Water resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Light resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Dark resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][795] = { { stat = 'Fire resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Ice resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Wind resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Earth resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Lightning resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Water resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Light resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Dark resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][796] = { { stat = 'Fire resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Ice resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Wind resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Earth resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Lightning resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Water resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Light resistance', offset = 1, multiplier = 1, percent = false }, { stat = 'Dark resistance', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][797] = { { stat = 'Fire resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Ice resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Wind resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Earth resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Lightning resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Water resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Light resistance', offset = 1, multiplier = -1, percent = false }, { stat = 'Dark resistance', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][832] = { { stat = 'Add.eff.:Fire Dmg.', offset = 5, multiplier = 1, percent = false } };
gm_augment_definitions[0][833] = { { stat = 'Add.eff.:Ice Dmg.', offset = 5, multiplier = 1, percent = false } };
gm_augment_definitions[0][834] = { { stat = 'Add.eff.:Wind Dmg.', offset = 5, multiplier = 1, percent = false } };
gm_augment_definitions[0][835] = { { stat = 'Add.eff.:Earth Dmg.', offset = 5, multiplier = 1, percent = false } };
gm_augment_definitions[0][836] = { { stat = 'Add.eff.:Lightning Dmg.', offset = 5, multiplier = 1, percent = false } };
gm_augment_definitions[0][837] = { { stat = 'Add.eff.:Water Dmg.', offset = 5, multiplier = 1, percent = false } };
gm_augment_definitions[0][838] = { { stat = 'Add.eff.:Light Dmg.', offset = 5, multiplier = 1, percent = false } };
gm_augment_definitions[0][839] = { { stat = 'Add.eff.:Dark Dmg.', offset = 5, multiplier = 1, percent = false } };
gm_augment_definitions[0][840] = { { stat = 'Add.eff.:Disease', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][841] = { { stat = 'Add.eff.:Paralysis', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][842] = { { stat = 'Add.eff.:Silence', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][843] = { { stat = 'Add.eff.:Slow', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][844] = { { stat = 'Add.eff.:Stun', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][845] = { { stat = 'Add.eff.:Poison', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][846] = { { stat = 'Add.eff.:Flash', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][847] = { { stat = 'Add.eff.:Blindness', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][848] = { { stat = 'Add.eff.:Weakens def.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][849] = { { stat = 'Add.eff.:Sleep', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][850] = { { stat = 'Add.eff.:Weakens atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][851] = { { stat = 'Add.eff.:Impairs evasion', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][852] = { { stat = 'Add.eff.:Lowers acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][853] = { { stat = 'Add.eff.:Lowers mag.eva.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][854] = { { stat = 'Add.eff.:Lowers mag.atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][855] = { { stat = 'Add.eff.:Lowers mag.def.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][856] = { { stat = 'Add.eff.:Lowers mag.acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][896] = { { stat = 'Sword enhancement spell damage ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][897] = { { stat = 'Enhances \'Souleater\' effect ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][928] = { { stat = 'Fire Affinity ', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][929] = { { stat = 'Ice Affinity ', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][930] = { { stat = 'Wind Affinity ', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][931] = { { stat = 'Earth Affinity ', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][932] = { { stat = 'Lightning Affinity ', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][933] = { { stat = 'Water Affinity ', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][934] = { { stat = 'Light Affinity ', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][935] = { { stat = 'Dark Affinity ', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][936] = { { stat = 'Fire Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][937] = { { stat = 'Ice Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][938] = { { stat = 'Wind Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][939] = { { stat = 'Earth Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][940] = { { stat = 'Lightning Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][941] = { { stat = 'Water Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][942] = { { stat = 'Light Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][943] = { { stat = 'Dark Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][944] = { { stat = 'Fire Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][945] = { { stat = 'Ice Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][946] = { { stat = 'Wind Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][947] = { { stat = 'Earth Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][948] = { { stat = 'Lightning Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][949] = { { stat = 'Water Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][950] = { { stat = 'Light Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][951] = { { stat = 'Dark Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][952] = { { stat = 'Fire Affinity: Avatar perp. cost', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][953] = { { stat = 'Ice Affinity: Avatar perp. cost', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][954] = { { stat = 'Wind Affinity: Avatar perp. cost', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][955] = { { stat = 'Earth Affinity: Avatar perp. cost', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][956] = { { stat = 'Lightning Affinity: Avatar perp. cost', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][957] = { { stat = 'Water Affinity: Avatar perp. cost', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][958] = { { stat = 'Light Affinity: Avatar perp. cost', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][959] = { { stat = 'Dark Affinity: Avatar perp. cost', offset = 0, multiplier = 1, percent = false } };
gm_augment_definitions[0][960] = { { stat = 'Fire Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Fire Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][961] = { { stat = 'Ice Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Ice Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][962] = { { stat = 'Wind Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Wind Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][963] = { { stat = 'Earth Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Earth Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][964] = { { stat = 'Lightning Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Lightning Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][965] = { { stat = 'Water Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Water Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][966] = { { stat = 'Light Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Light Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][967] = { { stat = 'Dark Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Dark Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][968] = { { stat = 'Fire Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Fire Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][969] = { { stat = 'Ice Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Ice Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][970] = { { stat = 'Wind Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Wind Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][971] = { { stat = 'Earth Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Earth Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][972] = { { stat = 'Lightning Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Lightning Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][973] = { { stat = 'Water Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Water Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][974] = { { stat = 'Light Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Light Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][975] = { { stat = 'Dark Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Dark Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][976] = { { stat = 'Fire Affin.: \'Blood Pact\' delay ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][977] = { { stat = 'Ice Affin.: \'Blood Pact\' delay ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][978] = { { stat = 'Wind Affin.: \'Blood Pact\' delay ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][979] = { { stat = 'Earth Affin.: \'Blood Pact\' delay ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][980] = { { stat = 'Lightning Affin.: \'Blood Pact\' delay ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][981] = { { stat = 'Water Affin.: \'Blood Pact\' delay ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][982] = { { stat = 'Light Affin.: \'Blood Pact\' delay ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][983] = { { stat = 'Dark Affin.: \'Blood Pact\' delay ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][984] = { { stat = 'Fire Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][985] = { { stat = 'Ice Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][986] = { { stat = 'Wind Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][987] = { { stat = 'Earth Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][988] = { { stat = 'Lightning Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][989] = { { stat = 'Water Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][990] = { { stat = 'Light Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][991] = { { stat = 'Dark Affinity: Recast time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][992] = { { stat = 'Fire Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][993] = { { stat = 'Ice Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][994] = { { stat = 'Wind Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][995] = { { stat = 'Earth Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][996] = { { stat = 'Lightning Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][997] = { { stat = 'Water Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][998] = { { stat = 'Light Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][999] = { { stat = 'Dark Affinity: Casting time', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][1000] = { { stat = 'Fire Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Fire Affinity: Casting time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1001] = { { stat = 'Ice Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Ice Affinity: Casting time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1002] = { { stat = 'Wind Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Wind Affinity: Casting time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1003] = { { stat = 'Earth Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Earth Affinity: Casting time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1004] = { { stat = 'Lightning Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Lightning Affinity: Casting time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1005] = { { stat = 'Water Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Water Affinity: Casting time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1006] = { { stat = 'Light Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Light Affinity: Casting time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1007] = { { stat = 'Dark Affinity: Magic Accuracy', offset = 0, multiplier = 1, percent = false }, { stat = 'Dark Affinity: Casting time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1008] = { { stat = 'Fire Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Fire Affinity: Recast time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1009] = { { stat = 'Ice Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Ice Affinity: Recast time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1010] = { { stat = 'Wind Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Wind Affinity: Recast time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1011] = { { stat = 'Earth Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Earth Affinity: Recast time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1012] = { { stat = 'Lightning Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Lightning Affinity: Recast time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1013] = { { stat = 'Water Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Water Affinity: Recast time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1014] = { { stat = 'Light Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Light Affinity: Recast time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1015] = { { stat = 'Dark Affinity: Magic Damage', offset = 0, multiplier = 1, percent = false }, { stat = 'Dark Affinity: Recast time', offset = 1, multiplier = -6, percent = true } };
gm_augment_definitions[0][1024] = { { stat = 'Backhand Blow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1025] = { { stat = 'Spinning Attack:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1026] = { { stat = 'Howling Fist:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1027] = { { stat = 'Dragon Kick:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1028] = { { stat = 'Viper Bite:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1029] = { { stat = 'Shadowstitch:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1030] = { { stat = 'Cyclone:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1031] = { { stat = 'Evisceration:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1032] = { { stat = 'Burning Blade:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1033] = { { stat = 'Shining Blade:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1034] = { { stat = 'Circle Blade:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1035] = { { stat = 'Savage Blade:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1036] = { { stat = 'Freezebite:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1037] = { { stat = 'Shockwave:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1038] = { { stat = 'Ground Strike:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1039] = { { stat = 'Sickle Moon:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1040] = { { stat = 'Gale Axe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1041] = { { stat = 'Spinning Axe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1042] = { { stat = 'Calamity:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1043] = { { stat = 'Decimation:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1044] = { { stat = 'Iron Tempest:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1045] = { { stat = 'Sturmwind:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1046] = { { stat = 'Keen Edge:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1047] = { { stat = 'Steel Cyclone:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1048] = { { stat = 'Nightmare Scythe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1049] = { { stat = 'Spinning Scythe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1050] = { { stat = 'Vorpal Scythe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1051] = { { stat = 'Spiral Hell:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1052] = { { stat = 'Leg Sweep:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1053] = { { stat = 'Skewer:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1054] = { { stat = 'Vorpal Thrust:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1055] = { { stat = 'Impulse Drive:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1056] = { { stat = 'Blade: To:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1057] = { { stat = 'Blade: Chi:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1058] = { { stat = 'Blade: Ten:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1059] = { { stat = 'Blade: Ku:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1060] = { { stat = 'Tachi: Goten:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1061] = { { stat = 'Tachi: Jinpu:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1062] = { { stat = 'Tachi: Koki:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1063] = { { stat = 'Tachi: Kasha:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1064] = { { stat = 'Brainshaker:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1065] = { { stat = 'Skullbreaker:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1066] = { { stat = 'Judgment:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1067] = { { stat = 'Black Halo:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1068] = { { stat = 'Rock Crusher:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1069] = { { stat = 'Shell Crusher:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1070] = { { stat = 'Full Swing:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1071] = { { stat = 'Retribution:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1072] = { { stat = 'Dulling Arrow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1073] = { { stat = 'Blast Arrow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1074] = { { stat = 'Arching Arrow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1075] = { { stat = 'Empyreal Arrow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1076] = { { stat = 'Hot Shot:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1077] = { { stat = 'Split Shot:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1078] = { { stat = 'Sniper Shot:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1079] = { { stat = 'Detonator:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1080] = { { stat = 'Weapon Skill:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1152] = { { stat = 'DEF', offset = 1, multiplier = 10, percent = false } };
gm_augment_definitions[0][1153] = { { stat = 'Evasion', offset = 1, multiplier = 3, percent = false } };
gm_augment_definitions[0][1154] = { { stat = 'Mag. Evasion', offset = 1, multiplier = 3, percent = false } };
gm_augment_definitions[0][1155] = { { stat = 'Phys. dmg. taken ', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][1156] = { { stat = 'Magic dmg. taken ', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][1157] = { { stat = 'Spell interruption rate down', offset = 1, multiplier = -2, percent = true } };
gm_augment_definitions[0][1158] = { { stat = 'Occ. inc. resist. to stat. ailments', offset = 1, multiplier = 2, percent = false } };
gm_augment_definitions[0][1248] = { { stat = 'Enh. Mag. eff. dur. ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1249] = { { stat = 'Helix eff. dur. ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1250] = { { stat = 'Indi. eff. dur. ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1264] = { { stat = 'Meditate eff. dur. ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1280] = { { stat = 'Enhances \'Mighty Strikes\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1281] = { { stat = 'Enhances \'Hundred Fists\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1282] = { { stat = 'Enhances \'Benediction\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1283] = { { stat = 'Enhances \'Manafont\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1284] = { { stat = 'Enhances \'Chainspell\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1285] = { { stat = 'Enhances \'Perfect Dodge\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1286] = { { stat = 'Enhances \'Invincible\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1287] = { { stat = 'Enhances \'Blood Weapon\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1288] = { { stat = 'Enhances \'Familiar\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1289] = { { stat = 'Enhances \'Soul Voice\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1290] = { { stat = 'Enhances \'Eagle Eye Shot\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1291] = { { stat = 'Enhances \'Meikyo Shisui\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1292] = { { stat = 'Enhances \'Mijin Gakure\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1293] = { { stat = 'Enhances \'Spirit Surge\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1294] = { { stat = 'Enhances \'Astral Flow\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1295] = { { stat = 'Enhances \'Azure Lore\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1296] = { { stat = 'Enhances \'Wild Card\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1297] = { { stat = 'Enhances \'Overdrive\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1298] = { { stat = 'Enhances \'Trance\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1299] = { { stat = 'Enhances \'Tabula Rasa\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1300] = { { stat = 'Enhances \'Bolster\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1301] = { { stat = 'Enhances \'Elemental Sforzo\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1328] = { { stat = 'Enhances \'Savagery\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1329] = { { stat = 'Enhances \'Aggressive Aim\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1330] = { { stat = 'Enhances \'Warrior\'s Charge\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1331] = { { stat = 'Enhances \'Tomahawk\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1334] = { { stat = 'Enhances \'Penance\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1335] = { { stat = 'Enhances \'Formless Strikes\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1336] = { { stat = 'Enhances \'Invigorate\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1337] = { { stat = 'Enhances \'Mantra\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1340] = { { stat = 'Enhances \'Afflatus Solace\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1341] = { { stat = 'Enhances \'Martyr\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1342] = { { stat = 'Enhances \'Afflatus Misery\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1343] = { { stat = 'Enhances \'Devotion\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1346] = { { stat = 'Increases Ancient Magic damage and magic burst damage', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1347] = { { stat = 'Increases Elemental Magic accuracy', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1348] = { { stat = 'Increases Elemental Magic debuff time and potency', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1349] = { { stat = 'Increases Aspir absorption amount', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1352] = { { stat = 'Enfeebling Magic duration', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1353] = { { stat = 'Magic Accuracy', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1354] = { { stat = 'Enhancing Magic duration', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1355] = { { stat = 'Enspell Damage', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1356] = { { stat = 'Accuracy', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1357] = { { stat = 'Immunobreak Chance', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1358] = { { stat = 'Enhances \'Aura Steal\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1359] = { { stat = 'Enhances \'Ambush\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1360] = { { stat = 'Enhances \'Feint\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1361] = { { stat = 'Enhances \'Assassin\'s Charge\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1364] = { { stat = 'Enhances \'Iron Will\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1365] = { { stat = 'Enhances \'Fealty\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1366] = { { stat = 'Enhances \'Chivalry\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1367] = { { stat = 'Enhances \'Guardian\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1370] = { { stat = 'Enhances \'Dark Seal\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1371] = { { stat = 'Enhances \'Diabolic Eye\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1372] = { { stat = 'Enhances \'Muted Soul\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1373] = { { stat = 'Enhances \'Desperate Blows\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1376] = { { stat = 'Enhances \'Killer Instinct\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1377] = { { stat = 'Enhances \'Feral Howl\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1378] = { { stat = 'Enhances \'Beast Affinity\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1379] = { { stat = 'Enhances \'Beast Healer\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1382] = { { stat = 'Enhances \'Con Anima\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1383] = { { stat = 'Enhances \'Troubadour\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1384] = { { stat = 'Enhances \'Con Brio\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1385] = { { stat = 'Enhances \'Nightingale\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1388] = { { stat = 'Enhances \'Recycle\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1389] = { { stat = 'Enhances \'Snapshot\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1390] = { { stat = 'Enhances \'Flashy Shot\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1391] = { { stat = 'Enhances \'Stealth Shot\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1394] = { { stat = 'Enhances \'Shikikoyo\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1395] = { { stat = 'Enhances \'Overwhelm\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1396] = { { stat = 'Enhances \'Blade Bash\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1397] = { { stat = 'Enhances \'Ikishoten\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1400] = { { stat = 'Enhances \'Yonin\' and \'Innin\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1401] = { { stat = 'Enhances \'Sange\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1402] = { { stat = 'Enh. \'Ninja Tool Expertise\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1403] = { { stat = 'Enh. Ninj. Mag. Acc/Cast Time Red.', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1406] = { { stat = 'Enhances \'Deep Breathing\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1407] = { { stat = 'Enhances \'Angon\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1408] = { { stat = 'Enhances \'Strafe\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1409] = { { stat = 'Enhances \'Empathy\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1412] = { { stat = 'Reduces Sp. \'Blood Pact\' MP cost', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1413] = { { stat = 'Inc. Sp. \'Blood Pact\' magic burst dmg.', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1414] = { { stat = 'Increases Sp. \'Blood Pact\' accuracy', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1415] = { { stat = 'Inc. Sp. \'Blood Pact\' magic crit. dmg.', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1418] = { { stat = 'Enhances \'Convergence\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1419] = { { stat = 'Enhances \'Enchainment\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1420] = { { stat = 'Enhances \'Assimilation\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1421] = { { stat = 'Enhances \'Diffusion\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1424] = { { stat = 'Enhances \'Winning Streak\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1425] = { { stat = 'Enhances \'Loaded Deck\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1426] = { { stat = 'Enhances \'Fold\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1427] = { { stat = 'Enhances \'Snake Eye\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1430] = { { stat = 'Enhances \'Optimization\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1431] = { { stat = 'Enhances \'Fine-Tuning\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1432] = { { stat = 'Enhances \'Ventriloquy\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1433] = { { stat = 'Enhances \'Role Reversal\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1436] = { { stat = 'Enhances \'No Foot Rise\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1437] = { { stat = 'Enhances \'Fan Dance\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1438] = { { stat = 'Enhances \'Saber Dance\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1439] = { { stat = 'Enhances \'Closed Position\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1442] = { { stat = 'Enh. \'Altruism\' and \'Focalization\'', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1443] = { { stat = 'Enhances \'Enlightenment\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1444] = { { stat = 'Enh. \'Tranquility\' and \'Equanimity\'', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1445] = { { stat = 'Enhances \'Stormsurge\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1448] = { { stat = 'Enhances \'Mending Halation\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1449] = { { stat = 'Enhances \'Radial Arcana\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1450] = { { stat = 'Enhances \'Curative Recantation\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1451] = { { stat = 'Enhances \'Primeval Zeal\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1454] = { { stat = 'Enhances \'Battuta\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1455] = { { stat = 'Enhances \'Rayke\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1456] = { { stat = 'Enhances \'Inspire\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1457] = { { stat = 'Enhances \'Sleight of Sword\' effect', offset = 0, multiplier = 0, percent = false } };
gm_augment_definitions[0][1472] = { { stat = 'Parrying rate', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[0][1536] = { { stat = 'Backhand Blow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1537] = { { stat = 'Spinning Attack:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1538] = { { stat = 'Howling Fist:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1539] = { { stat = 'Dragon Kick:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1540] = { { stat = 'Viper Bite:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1541] = { { stat = 'Shadowstitch:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1542] = { { stat = 'Cyclone:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1543] = { { stat = 'Evisceration:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1544] = { { stat = 'Burning Blade:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1545] = { { stat = 'Shining Blade:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1546] = { { stat = 'Circle Blade:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1547] = { { stat = 'Savage Blade:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1548] = { { stat = 'Freezebite:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1549] = { { stat = 'Shockwave:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1550] = { { stat = 'Ground Strike:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1551] = { { stat = 'Sickle Moon:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1552] = { { stat = 'Gale Axe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1553] = { { stat = 'Spinning Axe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1554] = { { stat = 'Calamity:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1555] = { { stat = 'Decimation:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1556] = { { stat = 'Iron Tempest:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1557] = { { stat = 'Sturmwind:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1558] = { { stat = 'Keen Edge:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1559] = { { stat = 'Steel Cyclone:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1560] = { { stat = 'Nightmare Scythe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1561] = { { stat = 'Spinning Scythe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1562] = { { stat = 'Vorpal Scythe:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1563] = { { stat = 'Spiral Hell:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1564] = { { stat = 'Leg Sweep:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1565] = { { stat = 'Skewer:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1566] = { { stat = 'Vorpal Thrust:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1567] = { { stat = 'Impulse Drive:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1568] = { { stat = 'Blade: To:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1569] = { { stat = 'Blade: Chi:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1570] = { { stat = 'Blade: Ten:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1571] = { { stat = 'Blade: Ku:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1572] = { { stat = 'Tachi: Goten:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1573] = { { stat = 'Tachi: Jinpu:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1574] = { { stat = 'Tachi: Koki:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1575] = { { stat = 'Tachi: Kasha:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1576] = { { stat = 'Brainshaker:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1577] = { { stat = 'Skullbreaker:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1578] = { { stat = 'Judgment:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1579] = { { stat = 'Black Halo:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1580] = { { stat = 'Rock Crusher:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1581] = { { stat = 'Shell Crusher:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1582] = { { stat = 'Full Swing:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1583] = { { stat = 'Retribution:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1584] = { { stat = 'Dulling Arrow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1585] = { { stat = 'Blast Arrow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1586] = { { stat = 'Arching Arrow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1587] = { { stat = 'Empyreal Arrow:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1588] = { { stat = 'Hot Shot:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1589] = { { stat = 'Split Shot:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1590] = { { stat = 'Sniper Shot:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1591] = { { stat = 'Detonator:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1592] = { { stat = 'Weapon Skill:DMG:', offset = 1, multiplier = 5, percent = true } };
gm_augment_definitions[0][1792] = { { stat = 'Pet: STR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1793] = { { stat = 'Pet: DEX', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1794] = { { stat = 'Pet: VIT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1795] = { { stat = 'Pet: AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1796] = { { stat = 'Pet: INT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1797] = { { stat = 'Pet: MND', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1798] = { { stat = 'Pet: CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[0][1799] = { { stat = 'Pet: STR', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][1800] = { { stat = 'Pet: DEX', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][1801] = { { stat = 'Pet: VIT', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][1802] = { { stat = 'Pet: AGI', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][1803] = { { stat = 'Pet: INT', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][1804] = { { stat = 'Pet: MND', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][1805] = { { stat = 'Pet: CHR', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[0][1806] = { { stat = 'Pet: STR', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: DEX', offset = 1, multiplier = 1, percent = false }, { stat = 'Pet: VIT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][2] = { { stat = 'HP', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][3] = { { stat = 'HP', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][4] = { { stat = 'MP', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][5] = { { stat = 'MP', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][8] = { { stat = 'Attack', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][9] = { { stat = 'Attack', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][10] = { { stat = 'Rng.Atk.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][11] = { { stat = 'Rng.Atk.', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][12] = { { stat = 'Accuracy', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][13] = { { stat = 'Accuracy', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][14] = { { stat = 'Rng.Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][15] = { { stat = 'Rng.Acc.', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][16] = { { stat = 'DEF', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][17] = { { stat = 'DEF', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][18] = { { stat = 'Evasion', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][19] = { { stat = 'Evasion', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][20] = { { stat = '\'Mag. Atk. Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][21] = { { stat = '\'Mag. Atk. Bns.\'', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][22] = { { stat = '\'Mag.Def.Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][23] = { { stat = '\'Mag.Def.Bns.\'', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][24] = { { stat = 'Mag. Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][25] = { { stat = 'Mag. Acc.', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][26] = { { stat = 'Mag. Evasion', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][27] = { { stat = 'Mag. Evasion', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][28] = { { stat = 'DMG:', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][29] = { { stat = 'DMG:', offset = 256, multiplier = 1, percent = false } };
gm_augment_definitions[1][114] = { { stat = 'Weapon skill damage ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[1][115] = { { stat = 'Magic damage', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][116] = { { stat = 'Blood Pact Dmg.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][117] = { { stat = '\'Avatar perpetuation cost\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][118] = { { stat = '\'Blood Pact\' ability delay', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][119] = { { stat = 'Haste', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[1][120] = { { stat = 'Enmity', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][121] = { { stat = 'Enmity', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[1][122] = { { stat = 'Crit. hit rate', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[1][123] = { { stat = '\'Cure\' spellcasting time ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[1][124] = { { stat = '\'Cure\' potency ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[1][125] = { { stat = '\'Refresh\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][126] = { { stat = 'Spell interruption rate down ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[1][127] = { { stat = 'Potency of \'Cure\' effect received ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[1][128] = { { stat = 'Pet: \'Mag. Atk. Bns.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][129] = { { stat = 'Pet: Mag. Acc.', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][130] = { { stat = 'Pet: Attack', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][131] = { { stat = 'Pet: Accuracy', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][132] = { { stat = 'Pet: Enmity', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][133] = { { stat = 'Pet: Enmity', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][134] = { { stat = 'Pet: HP', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][135] = { { stat = 'Pet: MP', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][136] = { { stat = 'Pet: STR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][137] = { { stat = 'Pet: DEX', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][138] = { { stat = 'Pet: VIT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][139] = { { stat = 'Pet: AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][140] = { { stat = 'Pet: INT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][141] = { { stat = 'Pet: MND', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][142] = { { stat = 'Pet: CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][152] = { { stat = 'Pet: \'Dbl. Atk.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][153] = { { stat = 'Pet: Damage taken ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[1][154] = { { stat = 'Pet: \'Regen\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][155] = { { stat = 'Pet: Haste', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[1][156] = { { stat = 'Automaton: \'Cure\' potency ', offset = 1, multiplier = 1, percent = true } };
gm_augment_definitions[1][157] = { { stat = 'Automaton: \'Fast Cast\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][171] = { { stat = '\'Dual Wield\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][172] = { { stat = 'Damage Taken ', offset = 1, multiplier = -1, percent = true } };
gm_augment_definitions[1][173] = { { stat = 'All songs ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][177] = { { stat = '\'Conserve MP\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][178] = { { stat = '\'Counter\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][179] = { { stat = '\'Triple Atk.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][180] = { { stat = '\'Fast Cast\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][181] = { { stat = '\'Blood Boon\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][182] = { { stat = '\'Subtle Blow\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][183] = { { stat = '\'Rapid Shot\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][184] = { { stat = '\'Recycle\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][185] = { { stat = '\'Store TP\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][186] = { { stat = '\'Dbl.Atk.\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][187] = { { stat = '\'Snapshot\'', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][188] = { { stat = 'Phys. dmg. taken ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[1][189] = { { stat = 'Magic dmg. taken ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[1][190] = { { stat = 'Breath dmg. taken ', offset = 1, multiplier = -1, percent = false } };
gm_augment_definitions[1][191] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][192] = { { stat = 'DEX', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][193] = { { stat = 'VIT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][194] = { { stat = 'AGI', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][195] = { { stat = 'INT', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][196] = { { stat = 'MND', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][197] = { { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][206] = { { stat = 'STR', offset = 1, multiplier = 1, percent = false }, { stat = 'DEX', offset = 1, multiplier = 1, percent = false }, { stat = 'VIT', offset = 1, multiplier = 1, percent = false }, { stat = 'AGI', offset = 1, multiplier = 1, percent = false }, { stat = 'INT', offset = 1, multiplier = 1, percent = false }, { stat = 'MND', offset = 1, multiplier = 1, percent = false }, { stat = 'CHR', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][208] = { { stat = 'Hand-to-Hand skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][209] = { { stat = 'Dagger skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][210] = { { stat = 'Sword skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][211] = { { stat = 'Great Sword skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][212] = { { stat = 'Axe skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][213] = { { stat = 'Great Axe skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][214] = { { stat = 'Scythe skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][215] = { { stat = 'Polearm skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][216] = { { stat = 'Katana skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][217] = { { stat = 'Great Katana skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][218] = { { stat = 'Club skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][219] = { { stat = 'Staff skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][229] = { { stat = 'Melee skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][230] = { { stat = 'Ranged skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][231] = { { stat = 'Magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][232] = { { stat = 'Archery skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][233] = { { stat = 'Marksmanship skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][234] = { { stat = 'Throwing skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][237] = { { stat = 'Shield skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][239] = { { stat = 'Divine magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][240] = { { stat = 'Healing magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][241] = { { stat = 'Enha.mag. skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][242] = { { stat = 'Enfb.mag. skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][243] = { { stat = 'Elem. magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][244] = { { stat = 'Dark magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][245] = { { stat = 'Summoning magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][246] = { { stat = 'Ninjutsu skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][247] = { { stat = 'Singing skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][248] = { { stat = 'String instrument skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][249] = { { stat = 'Wind instrument skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][250] = { { stat = 'Blue Magic skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][251] = { { stat = 'Geomancy Skill ', offset = 1, multiplier = 1, percent = false } };
gm_augment_definitions[1][252] = { { stat = 'Handbell Skill', offset = 1, multiplier = 1, percent = false } };

local function gm_unpack_bits_be(bytes, bitOffset, bitCount)
    -- Packer's UnpackBitsBE uses bit zero as the low bit of the first byte.
    local value = 0;
    for bit = 0, bitCount - 1 do
        local absolute = bitOffset + bit;
        local byte = bytes[math.floor(absolute / 8) + 1] or 0;
        local bitValue = math.floor(byte / (2 ^ (absolute % 8))) % 2;
        value = value + bitValue * (2 ^ bit);
    end
    return value;
end

local function gm_decode_augments(hex)
    if type(hex) ~= 'string' then return nil; end
    local compact = hex:gsub('%s+', ''):upper();
    if #compact < 8 or (#compact % 2) ~= 0 or compact:find('[^0-9A-F]') then return nil; end
    local bytes = {};
    for i = 1, #compact, 2 do bytes[#bytes + 1] = tonumber(compact:sub(i, i + 1), 16); end
    if bytes[1] ~= 2 and bytes[1] ~= 3 then return nil; end
    local flags = bytes[2] or 0;
    local band = function(value, flag) return math.floor(value / flag) % 2 == 1; end;
    local result, accumulated, order, unknown = {}, {}, {}, false;
    local function add_augment(tableId, id, value)
        if id == 0 then return; end
        local definitions = gm_augment_definitions[tableId][id];
        if not definitions then unknown = true; return; end
        for _, def in ipairs(definitions) do
            local number = (value + (def.offset or 0)) * (def.multiplier or 1);
            local key = tostring(tableId) .. '|' .. def.stat .. '|' .. tostring(def.percent);
            if not accumulated[key] then
                accumulated[key] = { stat = def.stat, value = number, percent = def.percent };
                order[#order + 1] = key;
            else
                accumulated[key].value = accumulated[key].value + number;
            end
        end
    end
    -- Preserve the Packer format dispatch; don't misinterpret other metadata.
    if band(flags, 8) then
        return nil; -- crafting shield
    elseif band(flags, 32) then
        -- Delve: 8-bit ID/value pairs beginning at byte 7; separate resource table.
        local path = gm_unpack_bits_be(bytes, 16, 2) + 1;
        local rank = gm_unpack_bits_be(bytes, 18, 4);
        result[#result + 1] = 'Path ' .. string.char(64 + path) .. ' / Rank ' .. rank;
        for slot = 0, 3 do
            local id = gm_unpack_bits_be(bytes, slot * 16 + 48, 8);
            local value = gm_unpack_bits_be(bytes, slot * 16 + 56, 8);
            add_augment(1, id, value);
        end
    elseif flags == 131 then
        local path = gm_unpack_bits_be(bytes, 32, 2) + 1;
        local rank = gm_unpack_bits_be(bytes, 50, 5);
        return 'Path ' .. string.char(64 + path) .. ' / Rank ' .. rank;
    elseif band(flags, 128) then
        return nil; -- Evolith
    else
        local count = band(flags, 64) and 4 or 5;
        for slot = 0, count - 1 do
            local id = gm_unpack_bits_be(bytes, slot * 16 + 16, 11);
            local value = gm_unpack_bits_be(bytes, slot * 16 + 27, 5);
            add_augment(0, id, value);
        end
    end
    for _, key in ipairs(order) do
        local entry = accumulated[key];
        if entry.value == 0 then
            result[#result + 1] = entry.stat;
        else
            result[#result + 1] = string.format('%s%s%s%s', entry.stat,
                entry.value >= 0 and '+' or '', tostring(entry.value), entry.percent and '%' or '');
        end
    end
    if unknown then result[#result + 1] = 'Unrecognized augment (details unavailable)'; end
    if #result == 0 then return nil; end
    return table.concat(result, '\n');
end

local function gm_augment_info(item)
    if not item then return 'No item selected.'; end
    local hex = item.extraHex;
    if (not hex or hex == '') and item.containerId ~= nil and item.index ~= nil then
        local ok, entry = pcall(function() return inventory:GetContainerItem(item.containerId, item.index); end);
        if ok and entry and entry.Id == item.id then hex = gm_extra_hex(entry); end
    end
    if not hex or hex == '' then return 'Augment data unavailable.'; end
    local compact = tostring(hex):gsub('%s+', ''):upper();
    if compact:match('^0+$') then return 'No augments.'; end
    local decoded = gm_decode_augments(hex);
    if decoded then return 'Augments:\n' .. decoded; end
    -- Some non-augment items contain metadata in Extra. Do not expose
    -- opaque hex strings or claim an unknown format has no augments.
    return 'Augment details unavailable (unknown format).';
end
local function gm_augment_hover(item)
    pcall(function()
        if imgui.IsItemHovered() then
            imgui.SetTooltip(tostring(item.name or 'Item') .. '\n' .. gm_augment_info(item));
        end
    end);
end

local function scan_inventory()
    if not gm_character or not state.dataLoaded then
        state.items = {};
        state.selectedItem = nil;
        state.status = 'Waiting for character login before inventory scan.';
        return;
    end
    local found = {};
    for _, container in ipairs(containers) do
        local max = inventory:GetContainerCountMax(container.id);
        if (max ~= nil) then
            for index = 0, max do
                local entry = inventory:GetContainerItem(container.id, index);
                if (entry ~= nil and entry.Id ~= nil and entry.Id ~= 0 and entry.Id ~= 65535) then
                    local res = resources:GetItemById(entry.Id);
                    if (res ~= nil and res.Slots ~= nil and res.Slots ~= 0) then
                        local key = tostring(entry.Id) .. ':' .. container.id .. ':' .. index;
                        found[#found + 1] = {
                            id = entry.Id,
                            name = item_name(entry.Id),
                            count = entry.Count or 1,
                            container = container.name,
                            containerId = container.id,
                            index = index,
                            slots = res.Slots,
                            jobs = res.Jobs or res.jobs,
                            extraHex = gm_extra_hex(entry),
                            key = key,
                        };
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.name:lower() < b.name:lower(); end);
    state.items = found;
    state.selectedItem = nil;
    state.status = ('Scan complete: %d equipment entries found.'):format(#found);
end

local function ensure_set(name)
    if state.sets[name] == nil then
        state.sets[name] = { _category = state.selectedCategory or 'Custom', _job = state.selectedJob or 'Any' };
    end
    return state.sets[name];
end

local function copy_set(source, destination)
    source = (source or ''):gsub('^%s+', ''):gsub('%s+$', '');
    destination = (destination or ''):gsub('^%s+', ''):gsub('%s+$', '');
    if not state.sets[source] or destination == '' or state.sets[destination] then
        state.status = 'Duplicate failed: choose a unique new set name.';
        return;
    end
    -- Deep copy: editing the new set must never mutate the original slot tables.
    local function clone(value)
        if type(value) ~= 'table' then return value; end
        local result = {};
        for k, v in pairs(value) do result[k] = clone(v); end
        return result;
    end
    state.sets[destination] = clone(state.sets[source]);
    if save_sets() then
        state.selectedSet = destination;
        state.selectedJob = state.sets[destination]._job or 'Any';
        state.selectedCategory = display_category(state.sets[destination]._category);
        state.newSetName[1] = '';
        state.status = 'Duplicated ' .. source .. ' as ' .. destination .. '.';
    else
        state.sets[destination] = nil;
    end
end

local function create_set()
    local name = (state.newSetName[1] or ''):gsub('^%s+', ''):gsub('%s+$', '');
    if name == '' then
        state.status = 'Enter a set name first.';
        return;
    end
    if state.sets[name] ~= nil then
        state.status = 'A set with this name already exists.';
        return;
    end
    state.selectedSet = name;
    state.sets[name] = { _category = state.selectedCategory or 'Custom', _job = state.selectedJob or 'Any' };
    state.newSetName[1] = '';
    state.status = ('Created set "%s" in category "%s".'):format(name, state.selectedCategory);
end

local function set_category(name, category)
    local set = ensure_set(name);
    set._category = category;
    set._job = state.selectedJob or set._job or 'Any';
end

-- Imports the character's currently equipped gear into a newly named set.
-- Ashita's equipped-item Index stores the source container in the high byte
-- and the item slot/index in the low byte.
local function import_equipped_as_new_set()
    local name = (state.newSetName[1] or ''):gsub('^%s+', ''):gsub('%s+$', '');
    if name == '' then
        state.status = 'Enter a name for the new set first.';
        return;
    end
    if state.sets[name] ~= nil then
        state.status = 'A set with this name already exists.';
        return;
    end

    local inv = AshitaCore:GetMemoryManager():GetInventory();
    local imported = { _category = state.selectedCategory or 'Custom', _job = state.selectedJob or 'Any' };
    local count = 0;

    for equipmentSlot = 0, 15 do
        local setSlot = equipped_slot_map[equipmentSlot];
        local equipped = inv:GetEquippedItem(equipmentSlot);
        if equipped ~= nil and equipped.Index ~= nil and equipped.Index ~= 0 then
            local containerId = bit.band(equipped.Index, 0xFF00) / 0x0100;
            local itemIndex = bit.band(equipped.Index, 0x00FF);
            local item = inv:GetContainerItem(containerId, itemIndex);
            if item ~= nil and item.Id ~= nil and item.Id ~= 0 and item.Id ~= 65535 then
                imported[setSlot] = {
                    id = item.Id,
                    name = item_name(item.Id),
                    container = containers[1].name,
                    containerId = containerId,
                    index = itemIndex,
                };
                for _, c in ipairs(containers) do
                    if c.id == containerId then
                        imported[setSlot].container = c.name;
                        break;
                    end
                end
                count = count + 1;
            end
        end
    end

    if count == 0 then
        state.status = 'No equipped items were found. Nothing was saved.';
        return;
    end

    state.sets[name] = imported;
    state.selectedSet = name;
    state.newSetName[1] = '';
    if not save_sets() then
        state.status = 'Import not saved; imported set remains in memory. ' .. state.status;
        return;
    end
    state.status = ('Imported %d equipped slots into new set "%s".'):format(count, name);
end

local action_types = { 'Weaponskill', 'Job Ability', 'Spell', 'Ability', 'Pet Ability' };

local function add_action_rule()
    local name = (state.actionName[1] or ''):gsub('^%s+', ''):gsub('%s+$', '');
    if state.actionType == 'Spell' and state.spellRuleScope == 'Spell group' then
        name = state.spellRuleGroup;
    elseif state.actionType ~= 'Spell' and state.actionRuleScope == 'All actions of this type' then
        name = '*';
    end
    if name == '' then
        state.status = 'Enter an action name first.';
        return;
    end
    if state.actionSet == '' or state.sets[state.actionSet] == nil then
        state.status = 'Create or select a set before adding an action rule.';
        return;
    end

    local phase = state.actionType == 'Spell' and state.spellPhase or nil;
    local scope = state.actionType == 'Spell' and (state.spellRuleScope == 'Spell group' and 'group' or 'spell') or (state.actionRuleScope == 'All actions of this type' and 'all' or nil);
    local job = state.selectedJob or 'Any';
    local oldActions = {};
    for i, rule in ipairs(state.actions) do oldActions[i] = rule; end
    -- Replace matching rules rather than appending duplicates; preserve other jobs/phases.
    for i = #state.actions, 1, -1 do
        local r = state.actions[i];
        if r.actionType == state.actionType and type(r.name) == 'string'
            and r.name:lower() == name:lower() and (r.job or 'Any') == job
            and (r.phase or '') == (phase or '') and (r.scope or '') == (scope or '') then
            table.remove(state.actions, i);
        end
    end
    state.actions[#state.actions + 1] = {
        name = name, actionType = state.actionType, phase = phase,
        scope = scope, set = state.actionSet, job = job, enabled = true,
    };
    if not save_sets() then
        state.actions = oldActions;
        state.status = 'Action rule not saved; selections remain available. ' .. state.status;
        return;
    end
    state.actionName[1] = '';
    state.status = ('Action "%s" is linked to set "%s".'):format(name, state.actionSet);
end

-- One editor action updates both phases of a spell without duplicate rules.
local function save_spell_pair()
    local name = (state.actionName[1] or ''):gsub('^%s+', ''):gsub('%s+$', '');
    local scope = state.spellRuleScope == 'Spell group' and 'group' or 'spell';
    if scope == 'group' then name = state.spellRuleGroup; end
    if name == '' then state.status = 'Select a spell first.'; return; end
    local precast, midcast = state.spellPrecastSet, state.spellMidcastSet;
    if precast == '' and midcast == '' then
        state.status = 'Choose a Precast or Midcast set.'; return;
    end
    if (precast ~= '' and not state.sets[precast]) or (midcast ~= '' and not state.sets[midcast]) then
        state.status = 'One of the selected sets no longer exists.'; return;
    end
    local job = state.selectedJob or 'Any';
    local oldActions = {};
    for i, rule in ipairs(state.actions) do oldActions[i] = rule; end
    -- Keep all unrelated rules, including other jobs and spell phases.
    for i = #state.actions, 1, -1 do
        local r = state.actions[i];
        if r.actionType == 'Spell' and type(r.name) == 'string'
            and r.name:lower() == name:lower() and (r.scope or 'spell') == scope
            and (r.job or 'Any') == job
            and (r.phase == 'Precast' or r.phase == 'Midcast' or r.phase == nil) then
            table.remove(state.actions, i);
        end
    end
    for _, pair in ipairs({ { 'Precast', precast }, { 'Midcast', midcast } }) do
        if pair[2] ~= '' then
            state.actions[#state.actions + 1] = {
                name = name, actionType = 'Spell', phase = pair[1],
                scope = scope, set = pair[2], job = job, enabled = true,
            };
        end
    end
    if not save_sets() then state.actions = oldActions; return; end
    state.status = ('Saved spell "%s": Precast=%s, Midcast=%s.'):format(name,
        precast ~= '' and precast or 'None', midcast ~= '' and midcast or 'None');
end

local function remove_action_rule(index)
    local removed = table.remove(state.actions, index);
    if not save_sets() then
        if removed then table.insert(state.actions, index, removed); end
        return;
    end
    state.status = 'Action rule removed.';
end

-- Runtime: job detection and action-triggered equipment changes.
local function current_job()
    local ok, id = pcall(function()
        return AshitaCore:GetMemoryManager():GetPlayer():GetMainJob();
    end);
    if not ok or type(id) ~= 'number' or id < 1 or id > 22 then return 'Unknown'; end
    return jobs[id + 1]; -- jobs[1] is Any; FFXI jobs start at 1.
end

-- Resolve saved equipment by item ID and recorded raw Extra bytes, independent
-- of its old wardrobe/slot. Missing Extra in legacy sets is NOT proof that an
-- item has no augments: only equip such a legacy entry when the ID is unique.
-- Raw Extra matching is deliberately strict; custom server formats are stored
-- verbatim and cannot safely be decoded or normalized without server evidence.
local function gm_find_saved_item(saved, claimed)
    local wanted_id = tonumber(saved.id);
    if not wanted_id then return nil, nil; end
    local wanted_hex = type(saved.extraHex) == 'string'
        and saved.extraHex:gsub('%s+', ''):upper() or nil;
    if wanted_hex == '' then wanted_hex = nil; end

    local matches = {};
    local function consider(bag, idx)
        local key = bag * 256 + idx;
        if claimed[key] then return; end
        local ok, item = pcall(function() return inventory:GetContainerItem(bag, idx); end);
        if not ok or not item or item.Id ~= wanted_id or (item.Count or 0) <= 0 then return; end
        if wanted_hex then
            local actual = gm_extra_hex(item);
            if not actual or actual:gsub('%s+', ''):upper() ~= wanted_hex then return; end
        end
        matches[#matches + 1] = { bag, idx };
    end
    -- Always scan live inventory, including Wardrobe 8; never trust a stale
    -- catalog snapshot or the container/slot persisted in sets.json.
    for _, container in ipairs(containers) do
        local ok, maximum = pcall(function() return inventory:GetContainerCountMax(container.id); end);
        if ok and type(maximum) == 'number' then
            for position = 0, maximum do
                consider(container.id, position);
            end
        end
    end
    if #matches == 1 then return matches[1][1], matches[1][2]; end
    -- Multiple copies of the same ID with no recorded augment identity are
    -- ambiguous. Multiple exact raw matches are equivalent for this set.
    if #matches > 1 and wanted_hex then
        local old_bag, old_idx = tonumber(saved.containerId), tonumber(saved.index);
        for _, match in ipairs(matches) do
            if match[1] == old_bag and match[2] == old_idx then
                return match[1], match[2];
            end
        end
        return matches[1][1], matches[1][2];
    end
    return nil, nil;
end

local function equip_named_set(name)
    local set = state.sets[name];
    if not set then state.status = 'Missing set: ' .. tostring(name); return false; end
    local job = current_job();
    if job == 'Unknown' then state.status = 'Job unknown: equip skipped.'; return false; end
    if set._job ~= nil and set._job ~= 'Any' and set._job ~= job then
        state.status = ('Set %s belongs to %s, not %s.'):format(name, set._job, job);
        return false;
    end
    local changed, missing = 0, 0;
    local claimed = {};
    for slot = 0, 15 do
        local entry = set[equipped_slot_map[slot]];
        if type(entry) == 'table' and type(entry.id) == 'number' then
            local bag, idx = gm_find_saved_item(entry, claimed);
            if bag and idx then
                local desiredIndex = bag * 256 + idx;
                claimed[desiredIndex] = true;
                local equipped = inventory:GetEquippedItem(slot);
                if not equipped or equipped.Index ~= desiredIndex then
                    local packet = { 0, 0, 0, 0, idx, slot, bag, 0 };
                    AshitaCore:GetPacketManager():AddOutgoingPacket(0x50, packet);
                    changed = changed + 1;
                end
            else
                missing = missing + 1;
            end
        end
    end
    state.status = ('Equipped %s: %d changed, %d missing/ambiguous.'):format(name, changed, missing);
    return true;
end

-- Read actual combat status. Unknown is deliberately not treated as Idle.
local function combat_state()
    local ok, status = pcall(function()
        local party = AshitaCore:GetMemoryManager():GetParty();
        local index = party:GetMemberTargetIndex(0);
        return AshitaCore:GetMemoryManager():GetEntity():GetStatus(index);
    end);
    if not ok or type(status) ~= 'number' then
        ok, status = pcall(function() return AshitaCore:GetMemoryManager():GetPlayer():GetStatus(); end);
    end
    if not ok or type(status) ~= 'number' then return nil; end
    if status == 1 then return 'Engaged'; end
    if status == 0 then return 'Idle'; end
    return nil; -- Resting, zoning and other states must not trigger a swap.
end

local function default_set_name(job, combat)
    local cfg = state.defaults[job];
    if type(cfg) ~= 'table' then return nil; end
    local name = cfg[combat];
    if type(name) ~= 'string' or name == '' then return nil; end
    return name;
end

local function tp_options(job)
    local cfg = state.defaults[job];
    if type(cfg) ~= 'table' then return {}; end
    local options, seen = {}, {};
    local function add(name)
        local set = type(name) == 'string' and state.sets[name] or nil;
        if set and (set._job == job or set._job == 'Any' or set._job == nil) and not seen[name] then
            options[#options + 1] = name; seen[name] = true;
        end
    end
    if type(cfg.TPVariants) == 'table' then
        for _, name in ipairs(cfg.TPVariants) do add(name); end
    end
    add(cfg.Engaged);
    return options;
end

-- Read live buff IDs from Ashita v4 player memory.
-- Depending on the Ashita build, GetBuffs can return a Lua table,
-- an indexable userdata/cdata array, or no usable result. GetBuff(slot)
-- is used as a fallback. Never interpret an unavailable API as no buffs.
local function live_buffs()
    local okPlayer, player = pcall(function()
        return AshitaCore:GetMemoryManager():GetPlayer();
    end);
    if not okPlayer or player == nil then
        return nil, 'Player memory unavailable';
    end

    local found = {};
    local function add(value)
        local ok, id = pcall(tonumber, value);
        if ok and id and id > 0 and id < 65535 then
            found[id] = true;
        end
    end

    local okList, buffs = pcall(function() return player:GetBuffs(); end);
    if okList and buffs ~= nil then
        if type(buffs) == 'table' then
            for _, value in pairs(buffs) do add(value); end
            return found, 'GetBuffs table';
        end
        -- Ashita may expose a C array / userdata rather than a Lua table.
        local readable = false;
        for slot = 0, 31 do
            local ok, value = pcall(function() return buffs[slot]; end);
            if ok and value ~= nil then readable = true; add(value); end
        end
        if readable then return found, 'GetBuffs array'; end
    end

    -- Some Ashita v4 versions expose only the per-slot accessor.
    local readable = false;
    for slot = 0, 31 do
        local ok, value = pcall(function() return player:GetBuff(slot); end);
        if ok and value ~= nil then readable = true; add(value); end
    end
    if readable then return found, 'GetBuff slots'; end
    return nil, 'Buff API unavailable (GetBuffs / GetBuff)';
end

local function active_buff_rule(job)
    local buffs, source = live_buffs();
    if not buffs then state.buffDiagnostic = source or 'Buff API unavailable'; return nil; end
    local best, score = nil, -1;
    for _, rule in ipairs(state.buffRules or {}) do
        if rule.enabled ~= false and buffs[tonumber(rule.buffId)]
            and (rule.job == job or rule.job == 'Any' or rule.job == nil)
            and state.sets[rule.set] then
            local value = (rule.job == job and 1000 or 0) + (tonumber(rule.priority) or 0);
            if value > score then best, score = rule, value; end
        end
    end
    state.buffDiagnostic = best and ('Active buff ID ' .. tostring(best.buffId) .. ' [' .. source .. ']') or ('No matching buff rule [' .. source .. ']');
    return best;
end

local function apply_default(force)
    local job, combat = current_job(), combat_state();
    if job == 'Unknown' or not combat then return; end
    local buffRule = active_buff_rule(job);
    local name = buffRule and buffRule.set or default_set_name(job, combat);
    if not name or not state.sets[name] then return; end
    local key = job .. ':' .. combat .. ':' .. name;
    if force or state.lastDefault ~= key then
        if equip_named_set(name) then
            state.lastDefault = key;
            state.returnStatus = 'Default: ' .. name .. ' (' .. combat .. ')';
        end
    end
end

local function select_tp(name)
    local job = current_job();
    if job == 'Unknown' then state.status = 'Job not detected.'; return false; end
    local options = tp_options(job);
    local valid = false;
    for _, option in ipairs(options) do if option == name then valid = true; break; end end
    if not valid then state.status = 'TP set not registered: ' .. tostring(name); return false; end
    state.defaults[job].Engaged = name;
    if not save_sets() then return false; end
    state.lastDefault = nil;
    if state.autoEquip and combat_state() == 'Engaged' and not state.pendingAction then
        apply_default(true);
    end
    state.status = 'Active TP set: ' .. name;
    return true;
end

local function player_server_id()
    local ok, id = pcall(function()
        return AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0);
    end);
    if ok and type(id) == 'number' and id > 0 then return id; end
    return nil;
end

local function le_u32(data, offset)
    local a,b,c,d = data:byte(offset+1, offset+4);
    if not d then return nil; end
    return a + b*256 + c*65536 + d*16777216;
end

-- Incoming action 0x28: actor is at byte offset 0x05; category is
-- bitpacked at bit offset 82 (from the start of the packet).
local function action_category(data)
    if #data < 12 then return nil; end
    local byte = data:byte(11); -- bits 80..87
    if not byte then return nil; end
    return math.floor(byte / 4) % 16;
end

local function tick_defaults()
    if not state.autoEquip then return; end
    local job, combat = current_job(), combat_state();
    -- Poll at most once per second; a buff change can replace the default set.
    local now = os.clock();
    if now - (state.lastBuffCheck or 0) >= 1 then
        state.lastBuffCheck = now;
        if not state.pendingAction then apply_default(false); end
    end
    if job ~= state.lastJob or combat ~= state.lastCombat then
        state.lastJob, state.lastCombat = job, combat;
        state.lastDefault = nil;
        -- Never override a live action with a combat-state transition.
        if not state.pendingAction then apply_default(true); end
    end
end

local function resource_action_name(kind, id)
    local ok, res = pcall(function()
        if kind == 'Spell' then return resources:GetSpellById(id); end
        if kind == 'Job Ability' or kind == 'Pet Ability' then
            return resources:GetAbilityById(id + 0x200);
        end
        return resources:GetAbilityById(id);
    end);
    if not ok or not res or not res.Name then return nil; end
    return res.Name[1] or res.Name[0];
end

-- Spell skill IDs from FFXI resource skill enumeration. This deliberately
-- uses the client's spell resource, not name substring guesses.
local spell_groups = { ['Enfeebling Magic'] = 35, ['Enhancing Magic'] = 34,
    ['Healing Magic'] = 33, ['Elemental Magic'] = 36,
    ['Dark Magic'] = 37, ['Divine Magic'] = 32,
    ['Blue Magic'] = 43, ['Summoning Magic'] = 38,
    ['Ninjutsu'] = 39, ['Singing'] = 40, ['Geomancy'] = 44 };
local function spell_group_for_id(id)
    if type(id) ~= 'number' then return nil; end
    local ok, res = pcall(function() return resources:GetSpellById(id); end);
    if not ok or not res then return nil; end
    local skill = tonumber(res.Skill or res.SkillId or res.SkillID);
    for group, skillId in pairs(spell_groups) do
        if skill == skillId then return group; end
    end
    return nil;
end

-- Priority: exact spell (job > Any), then skill group (job > Any).
-- Legacy rules without scope remain exact spell rules.
local function find_action_rule(kind, name, phase, spellGroup)
    local job = current_job();
    if job == 'Unknown' or not name then return nil; end
    local best, bestScore = nil, -1;
    for _, rule in ipairs(state.actions) do
        local ruleKind = rule.actionType == 'Ability' and 'Job Ability' or rule.actionType;
        local rulePhase = rule.phase or 'Precast';
        if ruleKind == kind and type(rule.name) == 'string'
            and (kind ~= 'Spell' or rulePhase == phase)
            and (rule.job == nil or rule.job == 'Any' or rule.job == job)
            and rule.enabled ~= false then
            local isGroup = kind == 'Spell' and rule.scope == 'group';
            local isAll = kind ~= 'Spell' and rule.scope == 'all';
            local matches = (isGroup and spellGroup and rule.name:lower() == spellGroup:lower())
                or isAll or (not isGroup and rule.name:lower() == name:lower());
            if matches then
                local score = ((isGroup or isAll) and 0 or 10) + (rule.job == job and 1 or 0);
                if score > bestScore then best, bestScore = rule, score; end
            end
        end
    end
    return best;
end

local function match_action(kind, name, spellId)
    if not name or not state.autoEquip then return; end
    local job = current_job();
    if job == 'Unknown' then return; end
    state.lastAction = kind .. ': ' .. name;
    local phase = kind == 'Spell' and 'Precast' or nil;
    local spellGroup = kind == 'Spell' and spell_group_for_id(spellId) or nil;
    local rule = find_action_rule(kind, name, phase, spellGroup);
    -- Track spells even when only a Midcast rule exists.
    if kind == 'Spell' then
        local mid = find_action_rule(kind, name, 'Midcast', spellGroup);
        if not rule and not mid then return; end
        if rule and not equip_named_set(rule.set) then return; end
        state.pendingAction = { kind = kind, name = name, job = job,
            phase = 'Precast', midcastSet = mid and mid.set or nil };
        state.returnStatus = 'Spell precast: ' .. name;
    elseif rule and equip_named_set(rule.set) then
        state.pendingAction = { kind = kind, name = name, job = job };
        state.returnStatus = 'Waiting for action completion: ' .. name;
    end
end

-- Outgoing action packet 0x1A: category at 0x0A, action parameter at 0x0C.
-- This is a first-pass implementation for WS, spells and job abilities.
ashita.events.register('packet_out', 'gearmaster_action_out', function(e)
    if e.id ~= 0x1A or not state.autoEquip then return; end
    local data = e.data_modified or e.data;
    if type(data) ~= 'string' or #data < 14 then return; end
    local category = data:byte(0x0A + 1);
    local low, high = data:byte(0x0C + 1, 0x0D + 1);
    if not category or not low or not high then return; end
    local actionId = low + high * 256;
    local kind, name;
    if category == 3 then
        kind = 'Spell'; name = resource_action_name(kind, actionId);
    elseif category == 7 then
        kind = 'Weaponskill'; name = resource_action_name(kind, actionId);
    elseif category == 9 then
        kind = 'Job Ability'; name = resource_action_name(kind, actionId);
    elseif category == 13 then
        kind = 'Pet Ability'; name = resource_action_name(kind, actionId);
    end
    if kind then match_action(kind, name, kind == 'Spell' and actionId or nil); end
end);

-- Only finish on an incoming action event from our own character.
-- No arbitrary timer: if the server never reports completion, the pending
-- action remains visible and the user can manually reset it in the GUI.
ashita.events.register('packet_in', 'gearmaster_action_in', function(e)
    if e.id ~= 0x28 or not state.autoEquip or not state.pendingAction then return; end
    local data = e.data_modified or e.data;
    if type(data) ~= 'string' or #data < 12 then return; end
    local me = player_server_id();
    if not me or le_u32(data, 0x05) ~= me then return; end
    local category = action_category(data);
    local kind = state.pendingAction.kind;
    if kind == 'Spell' then
        state.spellDebug = ('Own spell action packet category: %s'):format(tostring(category));
    end
    -- FFXI action category 8 denotes the spell's casting-start animation.
    -- Switch to Midcast only for our own pending spell, never on another player's cast.
    if kind == 'Spell' and category == 8 and state.pendingAction.phase == 'Precast' then
        local pending = state.pendingAction;
        pending.phase = 'Midcast';
        if pending.midcastSet then
            if equip_named_set(pending.midcastSet) then
                state.returnStatus = 'Spell midcast: ' .. pending.name;
            end
        end
        return;
    end
    local complete = (kind == 'Weaponskill' and category == 3)
        or (kind == 'Spell' and category == 4)
        or ((kind == 'Job Ability' or kind == 'Pet Ability')
            and (category == 6 or category == 14 or category == 15));
    if complete then
        state.pendingAction = nil;
        state.lastDefault = nil;
        apply_default(true);
    end
end);

local function draw_default_settings(simpleOnly)
    local job = state.activeJob;
    imgui.Separator();
    imgui.TextColored({ 0.91, 0.72, 0.39, 1.0 }, 'DEFAULT EQUIPMENT  /  Idle & TP');
    if job == 'Unknown' then
        imgui.Text('Waiting for main job detection.');
        return;
    end
    if type(state.defaults[job]) ~= 'table' then state.defaults[job] = {}; end
    local cfg = state.defaults[job];
    for _, mode in ipairs({ 'Idle', 'Engaged' }) do
        local selected = cfg[mode] or '(none)';
        if imgui.BeginCombo((mode == 'Engaged' and 'TP / Engaged' or 'Idle') .. '##default_' .. mode, selected) then
            if imgui.Selectable('(none)', selected == '(none)') then
                cfg[mode] = nil; gm_save_or_warn(); state.lastDefault = nil;
            end
            for name, set in pairs(state.sets) do
                if (set._job or 'Any') == job or (set._job or 'Any') == 'Any' then
                    if imgui.Selectable(name, name == selected) then
                        cfg[mode] = name; gm_save_or_warn(); state.lastDefault = nil;
                    end
                end
            end
            imgui.EndCombo();
        end
    end
    imgui.Separator();
    if simpleOnly then return; end
    imgui.TextColored({ 0.91, 0.72, 0.39, 1.0 }, 'TP VARIANTS  /  Registered for ' .. job);
    if type(cfg.TPVariants) ~= 'table' then cfg.TPVariants = {}; end
    local options = tp_options(job);
    for i, name in ipairs(options) do
        imgui.Text((cfg.Engaged == name and '[ACTIVE] ' or '') .. name);
        imgui.SameLine();
        if imgui.Button('Use##tpuse_' .. i) then select_tp(name); end
        imgui.SameLine();
        if imgui.Button('Remove##tpremove_' .. i) then
            for k = #cfg.TPVariants, 1, -1 do
                if cfg.TPVariants[k] == name then table.remove(cfg.TPVariants, k); end
            end
            if cfg.Engaged == name then cfg.Engaged = cfg.TPVariants[1]; end
            gm_save_or_warn(); state.lastDefault = nil;
        end
    end
    if imgui.BeginCombo('Add TP variant', state.tpCandidate ~= '' and state.tpCandidate or '(select set)') then
        for name, set in pairs(state.sets) do
            if set._job == job or set._job == 'Any' or set._job == nil then
                if imgui.Selectable(name, name == state.tpCandidate) then state.tpCandidate = name; end
            end
        end
        imgui.EndCombo();
    end
    if imgui.Button('Register TP variant') and state.tpCandidate ~= '' then
        local found = false;
        for _, name in ipairs(options) do if name == state.tpCandidate then found = true; end end
        if not found then cfg.TPVariants[#cfg.TPVariants + 1] = state.tpCandidate; end
        if not cfg.Engaged then cfg.Engaged = state.tpCandidate; end
        gm_save_or_warn(); state.tpCandidate = '';
    end
    if imgui.CollapsingHeader('ADVANCED  /  Commands & aftercast##gm_default_advanced') then
        imgui.TextWrapped('Commands: /gm tp next | /gm tp list | /gm tp <set name> | /gm overlay');
        imgui.Text('Aftercast: ' .. state.returnStatus);
    end
    if state.pendingAction then
        if imgui.Button('Reset pending action (manual)') then
            state.pendingAction = nil;
            state.lastDefault = nil;
            apply_default(true);
        end
    end
    if imgui.Button('Equip current default now') then
        state.pendingAction = nil;
        apply_default(true);
    end
end

-- Consistent gold section titles, with a quiet blue secondary caption.
local function gm_card_header(title, subtitle)
    imgui.Spacing();
    imgui.TextColored({ 0.99, 0.79, 0.39, 1.0 }, '  *  ' .. title);
    if subtitle and subtitle ~= '' then
        imgui.SameLine();
        imgui.TextColored({ 0.60, 0.71, 0.82, 1.0 }, '  /  ' .. subtitle);
    end
    imgui.Separator();
    imgui.Spacing();
end


-- Resource-backed, incremental picker: avoids freezing a frame while scanning IDs.
local picker_cache = {}
local function picker_name(res)
    if not res then return nil; end
    local n = res.Name or res.name or res.English;
    if type(n) == 'table' then n = n[1] or n[0] or n[2]; end
    if type(n) ~= 'string' or n == '' then return nil; end
    return n;
end
local function picker_resource(kind, id)
    local ok, res = pcall(function()
        if kind == 'Spell' then return resources:GetSpellById(id); end
        if kind == 'Buff' then return resources:GetString('buffs.names', id); end
        if kind == 'Job Ability' or kind == 'Pet Ability' then
            return resources:GetAbilityById(id + 0x200);
        end
        return resources:GetAbilityById(id);
    end);
    return ok and res or nil;
end
local function picker_resolved_name(kind, id)
    local res = picker_resource(kind, id);
    if kind == 'Buff' then
        if type(res) == 'string' and res ~= '' then return res; end
        return nil;
    end
    local name = picker_name(res);
    if name then return name; end
    -- Some client builds expose names through DAT string tables rather than
    -- through the spell/ability resource object's Name field.
    local tables = kind == 'Spell' and { 'spells.names' } or { 'abilities.names' };
    for _, tbl in ipairs(tables) do
        local ok, value = pcall(function() return resources:GetString(tbl, id); end);
        if ok and type(value) == 'string' and value ~= '' then return value; end
    end
    return nil;
end
local function picker_entries(kind)
    local cache = picker_cache[kind];
    if not cache then
        cache = { nextId = 0, entries = {}, done = false };
        picker_cache[kind] = cache;
    end
    if not cache.done then
        local maxId = kind == 'Buff' and 1023 or (kind == 'Spell' and 2047 or 2047);
        for _ = 1, 200 do
            if cache.nextId > maxId then cache.done = true; break; end
            local id = cache.nextId;
            cache.nextId = id + 1;
            local name = picker_resolved_name(kind, id);
            if name then cache.entries[#cache.entries + 1] = { id = id, name = name }; end
        end
    end
    return cache;
end
local function draw_resource_picker(kind, searchState, selected, onSelect, pickerId)
    imgui.PushItemWidth(310);
    imgui.InputText('Search ' .. kind .. '##' .. pickerId, searchState, 96);
    imgui.PopItemWidth();
    local cache = picker_entries(kind);
    if not cache.done then imgui.Text('Loading ' .. kind .. ' names...'); end
    imgui.Text(('Names loaded: %d%s'):format(#cache.entries, cache.done and '' or ' (scanning)'));
    local query = (searchState[1] or ''):lower();
    imgui.PushStyleColor(3, { 0.035, 0.075, 0.13, 1.0 });
    imgui.BeginChild('gm_picker_' .. pickerId, { 0, 170 }, ImGuiChildFlags_Borders);
    local shown = 0;
    for _, entry in ipairs(cache.entries) do
        if query == '' or entry.name:lower():find(query, 1, true) or tostring(entry.id) == query then
            if imgui.Selectable(('%s  (#%d)##%s_%d'):format(entry.name, entry.id, pickerId, entry.id), selected == entry.name) then
                onSelect(entry);
            end
            shown = shown + 1;
            if shown >= 100 then break; end
        end
    end
    if shown == 0 and cache.done then
        imgui.Text('No matching entries. Try a shorter search term.');
        if #cache.entries == 0 then imgui.Text('No resource names loaded for this category.'); end
    end
    imgui.EndChild();
    imgui.PopStyleColor();
end

-- Royal Action Manager: navy accordion bars matching Saved Sets tiles.
local function gm_royal_accordion(label)
    imgui.PushStyleColor(18, { 0.075, 0.14, 0.23, 1.0 }); -- Header
    imgui.PushStyleColor(19, { 0.14, 0.22, 0.33, 1.0 }); -- HeaderHovered
    imgui.PushStyleColor(20, { 0.29, 0.20, 0.075, 1.0 }); -- HeaderActive
    local expanded = imgui.CollapsingHeader(label);
    imgui.PopStyleColor(3);
    return expanded;
end

local function gm_action_caption(label, value)
    imgui.TextColored({ 0.91, 0.72, 0.39, 1.0 }, label);
    imgui.SameLine();
    imgui.TextColored({ 0.83, 0.88, 0.94, 1.0 }, value);
end

-- 0.7.18: A tile dashboard and one focused subview at a time.
-- All editors below continue to use the original state and save handlers.
local gm_action_page = 'overview';
-- Remember when an editor was opened from the Saved Rules library.
local gm_action_return_to_rules = false;
local gm_library_selected = '';
local gm_library_confirm = '';
-- 0.9.33: Saved Sets inspired Royal Classic cards. Preserve v0.9.32 dimensions,
-- hit targets, navigation, and all underlying action rules.
local function gm_action_tile(id, title, detail, width)
    local height = 94;
    -- Match Saved Sets job bars: identical navy background, pale gold text,
    -- and muted gold ImGui button border. Preserve original tile dimensions.
    imgui.PushStyleColor(0, { 0.97, 0.84, 0.61, 1.0 }); -- Text
    imgui.PushStyleColor(21, { 0.075, 0.14, 0.23, 1.0 }); -- Button
    imgui.PushStyleColor(22, { 0.21, 0.23, 0.27, 1.0 }); -- ButtonHovered
    imgui.PushStyleColor(23, { 0.32, 0.24, 0.13, 1.0 }); -- ButtonActive
    imgui.PushStyleColor(5, { 0.72, 0.54, 0.29, 1.0 }); -- Border
    local clicked = imgui.Button('##gm_action_tile_' .. id, { width, height });
    imgui.PopStyleColor(5);
    pcall(function()
        local x1,y1 = gm_vec2(imgui.GetItemRectMin());
        local x2,y2 = gm_vec2(imgui.GetItemRectMax());
        if not (x1 and y1 and x2 and y2) then return; end
        local dl = imgui.GetWindowDrawList();
        -- ABGR packed colors corresponding to Saved Sets text palette.
        local paleGold = 0xFF9CD6F7; -- RGB (0.97, 0.84, 0.61)
        dl:AddText({x1+25,y1+37},paleGold,'>');
        dl:AddText({x1+68,y1+25},paleGold,title);
        dl:AddText({x1+68,y1+50},paleGold,detail);
    end);
    if clicked then gm_action_page = id; gm_action_return_to_rules = false; end
end

local function gm_action_page_header(title, description)
    if gm_action_return_to_rules and (gm_action_page == 'spells' or gm_action_page == 'weaponskills' or gm_action_page == 'buffs') then
        if imgui.Button('< BACK TO SAVED RULES##gm_action_back_rules') then
            gm_action_page = 'rules';
            gm_action_return_to_rules = false;
        end
        imgui.SameLine();
        if imgui.Button('OVERVIEW##gm_action_back_home') then
            gm_action_page = 'overview';
            gm_action_return_to_rules = false;
        end
    elseif imgui.Button('< BACK TO OVERVIEW##gm_action_back') then
        gm_action_page = 'overview';
        gm_action_return_to_rules = false;
    end
    imgui.Spacing();
    imgui.TextColored({ 0.99, 0.79, 0.39, 1.0 }, title);
    imgui.TextColored({ 0.60, 0.71, 0.82, 1.0 }, description);
    imgui.Separator();
    imgui.Spacing();
end

local function draw_action_manager()
    state.activeJob = current_job();
    if gm_action_page == 'overview' then
        local cfg = state.defaults[state.activeJob] or {};
        local ruleCount = 0;
        for _, r in ipairs(state.actions) do if (r.job or 'Any') == state.activeJob then ruleCount = ruleCount + 1; end end
        for _, r in ipairs(state.buffRules) do if (r.job or 'Any') == state.activeJob then ruleCount = ruleCount + 1; end end
        imgui.TextColored({ 0.96, 0.79, 0.48, 1.0 }, 'ROYAL ACTION CENTER');
        imgui.TextColored({ 0.66, 0.77, 0.87, 1.0 }, 'Manage automatic equipment rules for your current job.');
        imgui.Spacing();
        gm_action_caption('JOB  /', state.activeJob);
        imgui.SameLine();
        imgui.TextColored({ 0.66, 0.77, 0.87, 1.0 }, '  COMBAT  /  ' .. (combat_state() or 'Unknown'));
        imgui.SameLine();
        imgui.PushStyleColor(21, state.autoEquip and { 0.26, 0.33, 0.16, 1.0 } or { 0.15, 0.20, 0.30, 1.0 });
        if imgui.Button(state.autoEquip and 'AUTO EQUIP: ON##gm_action_auto' or 'AUTO EQUIP: OFF##gm_action_auto') then
            state.autoEquip = not state.autoEquip;
            state.pendingAction = nil;
            state.lastDefault = nil;
        end
        imgui.PopStyleColor();
        imgui.Spacing();
        imgui.Separator();
        imgui.Spacing();
        local available = imgui.GetContentRegionAvail();
        local aw = (type(available) == 'table' and (available.x or available[1])) or 1100;
        aw = tonumber(aw) or 1100;
        local tileWidth = math.max(190, math.floor((aw - 16) / 2));
        gm_action_tile('defaults', 'IDLE & TP', 'Idle and combat equipment', tileWidth);
        imgui.SameLine();
        gm_action_tile('weaponskills', 'WEAPONSKILLS', 'Weapon skill equipment rules', tileWidth);
        gm_action_tile('spells', 'SPELLS & ABILITIES', 'Magic, job and pet actions', tileWidth);
        imgui.SameLine();
        gm_action_tile('buffs', 'BUFF SETS', 'Equipment for active buffs', tileWidth);
        gm_action_tile('rules', 'MY SAVED RULES', 'Browse and edit saved rules', tileWidth);
        imgui.SameLine();
        gm_action_tile('advanced', 'ADVANCED', 'TP variants and diagnostics', tileWidth);
        imgui.Spacing();
        imgui.Separator();
        imgui.TextColored({ 0.96, 0.79, 0.48, 1.0 }, 'SYSTEM STATUS');
        imgui.TextColored({ 0.70, 0.81, 0.92, 1.0 }, 'Saved job rules: ' .. tostring(ruleCount) .. '    |    Idle: ' .. tostring(cfg.Idle or '(none)') .. '    |    TP: ' .. tostring(cfg.Engaged or '(none)'));
        return;
    end
    if gm_action_page == 'defaults' then
        gm_action_page_header('IDLE & TP', 'Choose what you wear outside and during combat.');
        -- The original default settings also include TP variants; kept intact.
        draw_default_settings(true);
        return;
    end
    if gm_action_page == 'advanced' then
        gm_action_page_header('ADVANCED', 'TP variants, aftercast and diagnostic information.');
        draw_default_settings();
        imgui.Separator();
        imgui.Text('Last detected action: ' .. state.lastAction);
        imgui.TextWrapped('Spell diagnostic: ' .. state.spellDebug);
        imgui.Text('Buff scan: ' .. state.buffDiagnostic);
        return;
    end
    if gm_action_page == 'rules' then
        gm_action_page_header('ROYAL RULE LIBRARY', 'Rules for your current job. Shared rules are separate.');
        local job = state.activeJob;
        gm_action_caption('ACTIVE JOB  /', job);
        local function belongs(rule, shared)
            local rjob = rule.job or 'Any';
            return shared and rjob == 'Any' or (not shared and rjob == job);
        end
        local function rule_groups(shared)
            local groups, order = {}, {};
            for i, rule in ipairs(state.actions) do
                if belongs(rule, shared) then
                    local kind = rule.actionType or 'Action';
                    local scope = rule.scope or 'spell';
                    local key = kind .. '\0' .. scope .. '\0' .. (rule.name or '?'):lower();
                    if not groups[key] then
                        groups[key] = { kind = kind, scope = scope, name = rule.name or '?', entries = {} };
                        order[#order + 1] = key;
                    end
                    groups[key].entries[#groups[key].entries + 1] = { index = i, rule = rule };
                end
            end
            table.sort(order, function(x, y)
                local a, b = groups[x], groups[y];
                return (a.kind .. a.name):lower() < (b.kind .. b.name):lower();
            end);
            return groups, order;
        end
        local function draw_rule_group(shared)
            local groups, order = rule_groups(shared);
            local buffCount = 0;
            for _, r in ipairs(state.buffRules) do if belongs(r, shared) then buffCount = buffCount + 1; end end
            local heading = shared and ('SHARED RULES  /  ANY  /  ' .. (#order + buffCount))
                or (job .. ' RULES  /  ' .. (#order + buffCount));
            if not gm_royal_accordion(heading .. '##gm_library_' .. (shared and 'shared' or 'job')) then return; end
            if #order == 0 and buffCount == 0 then imgui.TextDisabled('No saved rules for this job.'); end
            for _, key in ipairs(order) do
                local group = groups[key];
                local pre, mid, regular = nil, nil, nil;
                for _, item in ipairs(group.entries) do
                    if item.rule.phase == 'Precast' then pre = item.rule.set;
                    elseif item.rule.phase == 'Midcast' then mid = item.rule.set;
                    else regular = item.rule.set; end
                end
                local subtitle = group.kind == 'Spell'
                    and ('Precast: ' .. (pre or '-') .. '  |  Midcast: ' .. (mid or '-'))
                    or ('Equipment: ' .. (regular or (group.entries[1].rule.set or '-')));
                local title = group.name .. '  /  ' .. group.kind .. '##gm_library_tile_' .. (shared and 's' or 'j') .. key;
                imgui.PushStyleColor(21, { 0.075, 0.14, 0.23, 1.0 });
                imgui.PushStyleColor(22, { 0.14, 0.22, 0.33, 1.0 });
                imgui.PushStyleColor(23, { 0.29, 0.20, 0.075, 1.0 });
                local avail = imgui.GetContentRegionAvail();
                local width = (type(avail) == 'table' and (avail.x or avail[1])) or 700;
                if imgui.Button(title .. '\n' .. subtitle, { math.max(280, tonumber(width) or 700), 65 }) then
                    gm_library_selected = gm_library_selected == (shared and 's' or 'j') .. key and '' or (shared and 's' or 'j') .. key;
                    gm_library_confirm = '';
                end
                imgui.PopStyleColor(3);
                if gm_library_selected == (shared and 's' or 'j') .. key then
                    imgui.TextColored({ 0.91, 0.72, 0.39, 1.0 }, subtitle);
                    if imgui.Button('EDIT RULE##gm_library_edit_' .. key) then
                        gm_action_return_to_rules = true;
                        local rule = group.entries[1].rule;
                        state.actionType = group.kind;
                        state.actionName[1] = group.name;
                        state.selectedJob = rule.job or 'Any';
                        if group.kind == 'Spell' then
                            state.spellRuleScope = group.scope == 'group' and 'Spell group' or 'Specific spell';
                            if group.scope == 'group' then state.spellRuleGroup = group.name; end
                            state.spellPrecastSet = pre or '';
                            state.spellMidcastSet = mid or '';
                            gm_action_page = 'spells';
                        else
                            state.actionRuleScope = group.scope == 'all' and 'All actions of this type' or 'Specific action';
                            state.actionSet = regular or group.entries[1].rule.set or '';
                            gm_action_page = group.kind == 'Weaponskill' and 'weaponskills' or 'spells';
                        end
                    end
                    imgui.SameLine();
                    if gm_library_confirm == (shared and 's' or 'j') .. key then
                        if imgui.Button('CONFIRM DELETE##gm_library_del_' .. key) then
                            local oldActions = {};
                            for n, rule in ipairs(state.actions) do oldActions[n] = rule; end
                            for n = #group.entries, 1, -1 do
                                table.remove(state.actions, group.entries[n].index);
                            end
                            if save_sets() then
                                gm_library_confirm = ''; gm_library_selected = '';
                                state.status = 'Saved action rule removed.';
                            else
                                state.actions = oldActions;
                                state.status = 'Action rule deletion cancelled; save failed. ' .. state.status;
                            end
                        end
                        imgui.SameLine();
                        if imgui.Button('CANCEL##gm_library_cancel_' .. key) then gm_library_confirm = ''; end
                    elseif imgui.Button('DELETE##gm_library_ask_' .. key) then
                        gm_library_confirm = (shared and 's' or 'j') .. key;
                    end
                end
                imgui.Spacing();
            end
            for i, rule in ipairs(state.buffRules) do
                if belongs(rule, shared) then
                    local buffName = picker_resolved_name('Buff', tonumber(rule.buffId) or 0) or ('Buff #' .. tostring(rule.buffId));
                    local key = (shared and 's' or 'j') .. 'buff' .. tostring(i);
                    imgui.PushStyleColor(21, { 0.075, 0.14, 0.23, 1.0 });
                    if imgui.Button(buffName .. '  /  Buff\nEquipment: ' .. tostring(rule.set) .. '##' .. key, { 450, 62 }) then
                        gm_library_selected = gm_library_selected == key and '' or key;
                        gm_library_confirm = '';
                    end
                    imgui.PopStyleColor();
                    if gm_library_selected == key then
                        if imgui.Button('EDIT BUFF##' .. key) then
                            gm_action_return_to_rules = true;
                            state.buffIdInput[1] = tostring(rule.buffId);
                            state.buffLookup[1] = buffName;
                            state.buffRuleSet = rule.set;
                            state.buffRuleJob = rule.job or 'Any';
                            gm_action_page = 'buffs';
                        end
                        imgui.SameLine();
                        if gm_library_confirm == key then
                            if imgui.Button('CONFIRM DELETE##' .. key) then
                                local removed = table.remove(state.buffRules, i);
                                if not save_sets() then table.insert(state.buffRules, i, removed); end
                                state.lastDefault = nil;
                                gm_library_confirm = ''; gm_library_selected = '';
                            end
                            imgui.SameLine();
                            if imgui.Button('CANCEL##' .. key) then gm_library_confirm = ''; end
                        elseif imgui.Button('DELETE##' .. key) then gm_library_confirm = key; end
                    end
                end
            end
        end
        draw_rule_group(false);
        imgui.Spacing();
        draw_rule_group(true);
        return;
    end
    if gm_action_page == 'buffs' then
        gm_action_page_header('BUFF SETS', 'Choose a buff, then assign an equipment set.');
    imgui.TextWrapped('Search a buff by name and select it. The numeric ID is filled automatically. Buff sets apply between actions.');
    imgui.Text('Buff scan: ' .. state.buffDiagnostic);
    draw_resource_picker('Buff', state.buffLookup, '', function(entry)
        state.buffIdInput[1] = tostring(entry.id);
        state.buffLookup[1] = entry.name;
    end, 'buff');
    imgui.InputText('Selected Buff ID (manual fallback)', state.buffIdInput, 12);
    if imgui.BeginCombo('Buff set', state.buffRuleSet ~= '' and state.buffRuleSet or '(select set)') then
        for name, set in pairs(state.sets) do
            if imgui.Selectable(name, name == state.buffRuleSet) then state.buffRuleSet = name; end
        end
        imgui.EndCombo();
    end
    if imgui.BeginCombo('Buff job', state.buffRuleJob) then
        for _, job in ipairs(jobs) do
            if imgui.Selectable(job, job == state.buffRuleJob) then state.buffRuleJob = job; end
        end
        imgui.EndCombo();
    end
    if imgui.Button('Add buff rule') then
        local id = tonumber(state.buffIdInput[1]);
        if id and id > 0 and id < 65535 and id == math.floor(id) and state.sets[state.buffRuleSet] then
            local oldBuffRules = {};
            for i, rule in ipairs(state.buffRules) do oldBuffRules[i] = rule; end
            for i = #state.buffRules, 1, -1 do
                local rule = state.buffRules[i];
                if tonumber(rule.buffId) == id and (rule.job or 'Any') == state.buffRuleJob then
                    table.remove(state.buffRules, i);
                end
            end
            state.buffRules[#state.buffRules + 1] = { buffId = id, set = state.buffRuleSet, job = state.buffRuleJob, priority = 0, enabled = true };
            if not save_sets() then state.buffRules = oldBuffRules; end
            state.lastDefault = nil;
        else state.status = 'Choose a valid numeric buff ID and existing set.'; end
    end
    for i, rule in ipairs(state.buffRules) do
        local buffName = picker_resolved_name('Buff', tonumber(rule.buffId) or 0);
        imgui.Text(('%s (#%s) -> %s [%s]'):format(buffName or 'Buff', tostring(rule.buffId), tostring(rule.set), tostring(rule.job or 'Any')));
        imgui.SameLine();
        if imgui.SmallButton('Remove##buff_' .. i) then
            local removed = table.remove(state.buffRules, i);
            if not save_sets() then table.insert(state.buffRules, i, removed); end
            state.lastDefault = nil; break;
        end
    end
        return;
    end
    if gm_action_page == 'weaponskills' then
        state.actionType = 'Weaponskill';
        gm_action_page_header('WEAPONSKILLS', 'Choose a weaponskill and assign its equipment set.');
    elseif gm_action_page == 'spells' then
        gm_action_page_header('SPELLS & ABILITIES', 'Select spell, job ability or pet ability.');
        if state.actionType == 'Weaponskill' then state.actionType = 'Spell'; end
    else
        gm_action_page = 'overview'; return;
    end
    imgui.TextWrapped('Create a specific action rule or a general rule for a whole action group.');

    if gm_action_page == 'spells' then
    imgui.PushItemWidth(150);
    if imgui.BeginCombo('Action type', state.actionType) then
        for _, kind in ipairs(action_types) do
            if imgui.Selectable(kind, state.actionType == kind) then state.actionType = kind; end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();
    end

    if state.actionType == 'Spell' then
        if imgui.BeginCombo('Rule scope', state.spellRuleScope) then
            for _, scope in ipairs({ 'Specific spell', 'Spell group' }) do
                if imgui.Selectable(scope, state.spellRuleScope == scope) then state.spellRuleScope = scope; end
            end
            imgui.EndCombo();
        end
        if state.spellRuleScope == 'Spell group' then
            if imgui.BeginCombo('Magic skill group', state.spellRuleGroup) then
                for _, group in ipairs({ 'Enfeebling Magic', 'Enhancing Magic', 'Healing Magic',
                    'Elemental Magic', 'Dark Magic', 'Divine Magic', 'Blue Magic',
                    'Summoning Magic', 'Ninjutsu', 'Singing', 'Geomancy' }) do
                    if imgui.Selectable(group, state.spellRuleGroup == group) then state.spellRuleGroup = group; end
                end
                imgui.EndCombo();
            end
            imgui.TextWrapped('Specific spell rules take priority over group rules.');
        end
        -- Phase selection is replaced by a single two-phase spell editor.

    end

    if state.actionType ~= 'Spell' then
        if imgui.BeginCombo('Rule scope##nonspell', state.actionRuleScope) then
            for _, scope in ipairs({ 'Specific action', 'All actions of this type' }) do
                if imgui.Selectable(scope, state.actionRuleScope == scope) then state.actionRuleScope = scope; end
            end
            imgui.EndCombo();
        end
        imgui.TextWrapped('Specific actions override all-actions rules. Job rules override Any at equal specificity.');
    end

    if (state.actionType == 'Spell' and state.spellRuleScope == 'Specific spell') or (state.actionType ~= 'Spell' and state.actionRuleScope == 'Specific action') then
        imgui.PushItemWidth(260);
        imgui.InputText('Action name', state.actionName, state.actionNameSize);
        imgui.PopItemWidth();
        draw_resource_picker(state.actionType, state.actionLookup, state.actionName[1], function(entry)
            state.actionName[1] = entry.name;
            state.actionLookup[1] = entry.name;
        end, 'action');
    end

    if state.actionType == 'Spell' then
        imgui.Text('SPELL EQUIPMENT  /  PRECAST & MIDCAST');
        imgui.TextWrapped('Choose both sets, then save the spell once. Leave a phase at None to clear it.');
        local function spell_set_combo(label, key)
            local selected = state[key];
            imgui.PushItemWidth(320);
            if imgui.BeginCombo(label, selected ~= '' and selected or '(None)') then
                if imgui.Selectable('(None)##' .. key, selected == '') then state[key] = ''; end
                local names = {};
                for name, _ in pairs(state.sets) do names[#names + 1] = name; end
                table.sort(names);
                for _, name in ipairs(names) do
                    if imgui.Selectable(name .. '##' .. key, selected == name) then state[key] = name; end
                end
                imgui.EndCombo();
            end
            imgui.PopItemWidth();
        end
        spell_set_combo('Precast set', 'spellPrecastSet');
        spell_set_combo('Midcast set', 'spellMidcastSet');
    else
        imgui.PushItemWidth(260);
        local currentSet = state.actionSet;
        if currentSet == '' then currentSet = 'Select a set'; end
        if imgui.BeginCombo('Assigned set', currentSet) then
            for name, _ in pairs(state.sets) do
                if imgui.Selectable(name, state.actionSet == name) then state.actionSet = name; end
            end
            imgui.EndCombo();
        end
        imgui.PopItemWidth();
    end

    imgui.PushItemWidth(150);
    if imgui.BeginCombo('Job##action_job', state.selectedJob) then
        for _, job in ipairs(jobs) do
            if imgui.Selectable(job, state.selectedJob == job) then state.selectedJob = job; end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();

    if state.actionType == 'Spell' then
        if imgui.Button('SAVE PRECAST + MIDCAST') then
            save_spell_pair();
            -- Navigate back only after a successful save, not after validation errors.
            if gm_action_return_to_rules and state.status and state.status:match('^Saved spell ') then
                gm_action_page = 'rules';
                gm_action_return_to_rules = false;
            end
        end
    else
        if imgui.Button('Add action rule') then
            add_action_rule();
            if gm_action_return_to_rules and state.status and state.status:match('^Action ') and state.status:find(' is linked to set ', 1, true) then
                gm_action_page = 'rules';
                gm_action_return_to_rules = false;
            end
        end
        imgui.SameLine();
        if imgui.Button('Save rules') then gm_save_or_warn(); end
    end

end

local function assign_selected()
    if state.selectedItem == nil then
        state.status = 'Select an item first.';
        return;
    end
    local set = ensure_set(state.selectedSet);
    set[state.selectedSlot] = {
        id = state.selectedItem.id,
        name = state.selectedItem.name,
        container = state.selectedItem.container,
        index = state.selectedItem.index,
        containerId = state.selectedItem.containerId,
        extraHex = state.selectedItem.extraHex,
    };
    state.status = state.selectedItem.name .. ' assigned to ' .. state.selectedSlot .. '.';
end


-- Style changes are scoped to this window; use numeric ImGui color indices for Ashita v4.
local gm_palette = {
    { 0, { 0.94, 0.88, 0.72, 1.0 } }, -- Text: warm parchment
    { 1, { 0.53, 0.57, 0.64, 1.0 } }, -- TextDisabled
    { 2, { 0.016, 0.035, 0.075, 1.0 } }, -- WindowBg: midnight navy
    { 3, { 0.019, 0.042, 0.089, 1.0 } }, -- ChildBg: actual ImGui child background index
    { 6, { 0.018, 0.033, 0.061, 0.0 } }, -- BorderShadow: keep transparent
    { 4, { 0.030, 0.061, 0.117, 1.0 } }, -- PopupBg
    { 5, { 0.64, 0.46, 0.19, 0.95 } }, -- Border: antique gold
    { 7, { 0.029, 0.063, 0.126, 1.0 } }, -- FrameBg
    { 8, { 0.085, 0.150, 0.240, 1.0 } }, -- FrameBgHovered
    { 9, { 0.23, 0.18, 0.085, 1.0 } }, -- FrameBgActive
    { 10, { 0.045, 0.075, 0.12, 1.0 } }, -- TitleBg
    { 11, { 0.14, 0.12, 0.09, 1.0 } }, -- TitleBgActive
    { 12, { 0.045, 0.075, 0.12, 1.0 } }, -- TitleBgCollapsed
    { 13, { 0.055, 0.09, 0.15, 1.0 } }, -- MenuBarBg
    { 18, { 0.034, 0.078, 0.143, 1.0 } }, -- Header
    { 19, { 0.36, 0.28, 0.13, 1.0 } }, -- HeaderHovered
    { 20, { 0.45, 0.32, 0.12, 1.0 } }, -- HeaderActive
    { 21, { 0.035, 0.075, 0.139, 1.0 } }, -- Button
    { 22, { 0.39, 0.285, 0.115, 1.0 } }, -- ButtonHovered
    { 23, { 0.48, 0.345, 0.14, 1.0 } }, -- ButtonActive
    { 24, { 0.035, 0.075, 0.145, 1.0 } }, -- Tab
    { 25, { 0.32, 0.26, 0.14, 1.0 } }, -- TabHovered
    { 26, { 0.43, 0.30, 0.13, 1.0 } }, -- TabActive
    { 27, { 0.07, 0.11, 0.16, 1.0 } }, -- TabUnfocused
    { 28, { 0.28, 0.23, 0.15, 1.0 } }, -- TabUnfocusedActive
};
-- Ashita v4's ImGui binding rejects some numeric PushStyleVar overloads
-- without throwing a Lua error. Do not push style variables here: Dear ImGui
-- can emit "wrong type" and an unbalanced PopStyleVar assertion otherwise.
-- Keep the proven dark/gold color theme and the existing slot layout.

local function gm_section(text)
    imgui.Spacing();
    imgui.Separator();
    imgui.Text(text);
    imgui.Spacing();
end

local function push_gm_style()
    local count = 0;
    for _, pair in ipairs(gm_palette) do
        local ok = pcall(function() imgui.PushStyleColor(pair[1], pair[2]); end);
        if not ok then break; end
        count = count + 1;
    end
    return count;
end

-- FFXI resource Jobs uses the numeric job ID as its bit position:
-- bit 0 is reserved, WAR = bit 1, BLU = bit 16, RUN = bit 22.
-- An unavailable job mask is not treated as proof of compatibility.
local function job_matches(item, job)
    if job == 'Unknown' or job == 'Any' then return false; end
    local index = nil;
    for i = 2, #jobs do
        if jobs[i] == job then index = i - 1; break; end
    end
    if index == nil then return false; end
    local mask = tonumber(item.jobs);
    if not mask then return false; end
    return math.floor(mask / (2 ^ index)) % 2 == 1;
end

local function slot_matches(item, slot)
    local bit = slot_index[slot];
    return bit ~= nil and math.floor((item.slots or 0) / (2 ^ bit)) % 2 == 1;
end

-- Pick the icon from the item's own equipment mask, never from the
-- currently selected slot. This also handles items usable in multiple slots.
local function gm_item_icon_slot(item)
    if not item then return nil; end
    local preferred = { 'Main', 'Sub', 'Range', 'Ammo', 'Head', 'Body',
        'Hands', 'Legs', 'Feet', 'Neck', 'Waist', 'Ear1', 'Ring1', 'Back' };
    for _, slot in ipairs(preferred) do
        if slot_matches(item, slot) then return slot; end
    end
    return nil;
end

-- Resource stats are not uniformly exposed by Ashita. Show every known scalar
-- field that is present, plus the complete resource description. Do not invent
-- parsed stats or treat resource text as per-instance augment information.
local detail_fields = {
    { 'Item ID', 'Id' }, { 'Required level', 'Level' },
    { 'Item level', 'ItemLevel' }, { 'DEF', 'Defense' }, { 'DEF', 'DEF' },
    { 'Damage', 'Damage' }, { 'Delay', 'Delay' }, { 'DPS', 'DPS' },
    { 'Range', 'Range' }, { 'HP', 'HP' }, { 'MP', 'MP' },
    { 'STR', 'STR' }, { 'DEX', 'DEX' }, { 'VIT', 'VIT' },
    { 'AGI', 'AGI' }, { 'INT', 'INT' }, { 'MND', 'MND' }, { 'CHR', 'CHR' },
    { 'Accuracy', 'Accuracy' }, { 'Attack', 'Attack' },
    { 'Ranged accuracy', 'RangedAccuracy' }, { 'Ranged attack', 'RangedAttack' },
    { 'Evasion', 'Evasion' }, { 'Magic accuracy', 'MagicAccuracy' },
    { 'Magic attack bonus', 'MagicAttackBonus' },
    { 'Magic evasion', 'MagicEvasion' }, { 'Magic defense bonus', 'MagicDefenseBonus' },
    { 'Haste', 'Haste' }, { 'Store TP', 'StoreTP' },
    { 'Double attack', 'DoubleAttack' }, { 'Triple attack', 'TripleAttack' },
    { 'Fast Cast', 'FastCast' }, { 'Cure potency', 'CurePotency' },
};

local function gm_resource_description(res)
    -- Ashita resource Description may be a table OR a userdata proxy.
    -- Never require type(description) == 'table' before indexing it.
    local ok, description = pcall(function() return res.Description; end);
    if not ok or description == nil then return nil; end
    if type(description) == 'string' and description ~= '' then return description; end
    for _, key in ipairs({ 1, 0, 'en' }) do
        local found, value = pcall(function() return description[key]; end);
        if found and type(value) == 'string' and value ~= '' then return value; end
    end
    return nil;
end

local function draw_setmaker_item_details(item, expanded)
    if not item then return; end
    imgui.Spacing();
    imgui.TextColored({ 1.0, 0.84, 0.54, 1.0 }, '  ' .. item.name);
    imgui.TextColored({ 0.68, 0.76, 0.84, 1.0 }, '  ' .. tostring(item.container) .. '   /   ITEM ID  ' .. tostring(item.id));
    local ok, res = pcall(function() return resources:GetItemById(item.id); end);
    if not ok or not res then
        imgui.TextWrapped('No resource information available for this item.');
        return;
    end

    imgui.Separator();
    local showBaseStats = imgui.CollapsingHeader('BASE STATS  /  Resource values');
    if showBaseStats then
    local seen = {};
    local count = 0;
    for _, field in ipairs(detail_fields) do
        local label, key = field[1], field[2];
        local success, value = pcall(function() return res[key]; end);
        if success and (type(value) == 'number' or type(value) == 'string')
            and value ~= '' and value ~= 0 and not seen[label] then
            imgui.TextWrapped(label .. ': ' .. tostring(value));
            seen[label] = true;
            count = count + 1;
        end
    end
    if count == 0 then imgui.TextWrapped('No individual numeric stats exposed by this resource.'); end
    end

    imgui.Spacing();
    imgui.TextColored({ 0.96, 0.75, 0.39, 1.0 }, '  EQUIPMENT EFFECTS  /  ITEM PREVIEW');
    imgui.PushStyleColor(2, { 0.019, 0.050, 0.104, 1.0 });
    imgui.PushStyleColor(5, { 0.54, 0.40, 0.20, 1.0 });
    imgui.BeginChild('gm_deluxe_effects', { 0, 125 }, ImGuiChildFlags_Borders, ImGuiWindowFlags_NoScrollWithMouse);
    local description = gm_resource_description(res);
    -- The Equipment tab already confirms that res.Description[1] works
    -- with this user's Ashita resources. Keep that exact fallback.
    if not description then
        local okDesc, rawDesc = pcall(function() return res.Description; end);
        if okDesc and rawDesc then
            local okText, text = pcall(function() return rawDesc[1] or rawDesc[0]; end);
            if okText and type(text) == 'string' and text ~= '' then description = text; end
        end
    end
    if description then
        -- Show every line of the resource description; no artificial 3/5-line limit.
        -- The equipment effects panel is taller to accommodate complete descriptions.
        imgui.TextWrapped(description);
    else
        imgui.TextWrapped('No description available in the item resources.');
    end
    imgui.EndChild();
    imgui.PopStyleColor(2);
end

-- Custom navigation and card sections use only tested ImGui primitives.
-- No PushStyleVar calls: Ashita v4 rejected these in 0.6.11.
local gm_nav_pages = { 'Set Maker', 'Equipment', 'Action Manager', 'Saved Sets', 'Options', 'Backups' };
local gm_nav_captions = { 'SETMAKER', 'EQUIPMENT', 'ACTIONS', 'SAVED SETS', 'SETTINGS', 'BACKUPS' };

-- 0.6.65: optional transparent PNG frames for the six navigation tabs.
-- Existing ImGui buttons remain the interactive hit targets and draw labels.
local gm_tab_textures, gm_tab_attempted = {}, {};
local gm_tab_render_index = 1;
local function gm_tab_get(name)
    local key = tostring(gm_tab_render_index) .. "_" .. name;
    if gm_tab_attempted[key] then return gm_tab_textures[key]; end
    gm_tab_attempted[key] = true;
    if not gm_png_available then return nil; end
    local path = AshitaCore:GetInstallPath() .. '\\addons\\GearMaster\\assets\\royal_v3\\nav_' .. tostring(gm_tab_render_index) .. '_' .. name .. '.png';
    local ok, tex = pcall(function()
        if not ashita.fs.exists(path) then return nil; end
        local ptr = gm_png_ffi.new('IDirect3DTexture8*[1]');
        local hr = gm_png_C.D3DXCreateTextureFromFileA(gm_png_device, path, ptr);
        if hr ~= gm_png_C.S_OK or ptr[0] == nil then return nil; end
        return gm_png_d3d.gc_safe_release(gm_png_ffi.cast('IDirect3DTexture8*', ptr[0]));
    end);
    if ok then gm_tab_textures[key] = tex; end
    return gm_tab_textures[key];
end

local function gm_png_tab_overlay(active)
    local mode = active and 'active' or (imgui.IsItemHovered() and 'hover' or 'normal');
    local tex = gm_tab_get(mode);
    if tex == nil then return false; end
    local ok = pcall(function()
        local x1,y1 = gm_vec2(imgui.GetItemRectMin());
        local x2,y2 = gm_vec2(imgui.GetItemRectMax());
        local id = tonumber(gm_png_ffi.cast('uint32_t', tex));
        if x1 and y1 and x2 and y2 and id then
            imgui.GetWindowDrawList():AddImage(id,{x1,y1},{x2,y2});
        end
    end);
    return ok;
end

-- Elegant Fantasy tab ornament: draw-only overlay on the existing button.
-- Uses its actual rectangle, without adding widgets or changing cursor position.
local function gm_fantasy_tab_ornament(active)
    pcall(function()
        local x1, y1 = gm_vec2(imgui.GetItemRectMin());
        local x2, y2 = gm_vec2(imgui.GetItemRectMax());
        if not x1 or not y1 or not x2 or not y2 then return; end
        local dl = imgui.GetWindowDrawList();
        if not dl then return; end
        local gold = active and 0xFF78C9F5 or 0xFF588DBB;
        local dim = active and 0xFF3B8EBF or 0xFF2C577E;
        -- Short bevels in each corner; no decorations over button text.
        dl:AddLine({x1+4,y1+7},{x1+4,y1+4},gold,1.0);
        dl:AddLine({x1+4,y1+4},{x1+17,y1+4},gold,1.0);
        dl:AddLine({x2-17,y1+4},{x2-4,y1+4},gold,1.0);
        dl:AddLine({x2-4,y1+4},{x2-4,y1+7},gold,1.0);
        dl:AddLine({x1+4,y2-7},{x1+4,y2-4},dim,1.0);
        dl:AddLine({x1+4,y2-4},{x1+17,y2-4},dim,1.0);
        dl:AddLine({x2-17,y2-4},{x2-4,y2-4},dim,1.0);
        dl:AddLine({x2-4,y2-4},{x2-4,y2-7},dim,1.0);
        if active then
            local mid = (x1+x2)*0.5;
            dl:AddLine({mid-16,y2-3},{mid+16,y2-3},gold,1.6);
        end
    end);
end

-- 0.7.10: shared editor state/confirmation, available to tabs and slash commands.
local function gm_draft_dirty()
    if not state.libraryDraft or not state.libraryDraftName then return false; end
    local original = state.sets[state.libraryDraftName];
    if not original then return false; end
    for _, slot in ipairs(slots) do
        local a, b = original[slot], state.libraryDraft[slot];
        if (a == nil) ~= (b == nil) then return true; end
        if a and b then
            for _, key in ipairs({ 'id', 'name', 'container', 'containerId', 'index' }) do
                if a[key] ~= b[key] then return true; end
            end
        end
    end
    return false;
end
local function gm_clear_draft()
    state.libraryDraft = nil; state.libraryDraftName = nil; state.libraryDraftCharacter = nil;
    state.libraryEditSlot = nil; state.librarySearch = { '' };
end
local function gm_commit_draft()
    local name = state.libraryDraftName;
    if not name or not state.libraryDraft or not state.sets[name]
        or not gm_character or state.libraryDraftCharacter ~= gm_character then
        state.status = 'Editor belongs to another character or no set is selected. Reopen this set.';
        return false;
    end
    local old = state.sets[name];
    state.sets[name] = state.libraryDraft;
    if not save_sets() then
        state.sets[name] = old;
        state.status = 'Could not save changes; still editing.';
        return false;
    end
    state.status = 'Saved changes to set "' .. name .. '".';
    gm_clear_draft();
    return true;
end
local function gm_request_editor_exit(kind, target)
    if gm_draft_dirty() then
        state.libraryPendingExit = { kind = kind, target = target };
        state.libraryShowUnsaved = true;
        -- The popup belongs to the main GearMaster window; keep it visible.
        state.visible = true;
        return false;
    end
    gm_clear_draft();
    return true;
end
local function gm_finish_editor_exit()
    local pending = state.libraryPendingExit;
    state.libraryPendingExit = nil;
    if not pending then return; end
    if pending.kind == 'tab' then state.activePage = pending.target;
    elseif pending.kind == 'hide' then
        state.visible = false;
        update_menu_cursor(false);
    end
end

-- Navigation has its own gold-bordered button treatment; all style pushes
-- are balanced, and the 139x34 navigation geometry stays unchanged.
local function gm_nav()
    -- 0.6.83: substantial navigation redesign. The six tabs form a single
    -- fantasy command deck instead of a plain row of narrow text buttons.
    -- Reference-matched icon navigation: full-width illustrated tabs.
    -- Labels are painted into the PNG; native buttons keep all click handling.
    imgui.TextColored({ 0.98, 0.78, 0.40, 1.0 }, '    GearMaster by Holyfreaky     /     ' .. current_job());
    imgui.Separator();
    local nav_avail = imgui.GetContentRegionAvail();
    local nav_width = type(nav_avail) == 'table' and (nav_avail.x or nav_avail[1]) or nav_avail;
    local gm_nav_button_width = math.max(112, math.floor(((tonumber(nav_width) or 1360) - 48) / 6));
    for i, page in ipairs(gm_nav_pages) do
        local active = state.activePage == page;
        imgui.PushStyleColor(21, active and { 0.29, 0.20, 0.075, 1.0 } or { 0.035, 0.075, 0.13, 1.0 });
        imgui.PushStyleColor(22, { 0.33, 0.25, 0.11, 1.0 });
        imgui.PushStyleColor(23, { 0.46, 0.32, 0.12, 1.0 });
        imgui.PushStyleColor(5, active and { 0.98, 0.78, 0.40, 1.0 } or { 0.48, 0.36, 0.20, 1.0 });
        imgui.PushStyleColor(0, active and { 1.0, 0.87, 0.59, 1.0 } or { 0.86, 0.82, 0.71, 1.0 });
        -- Native multiline labels remain clickable even if PNG drawing fails.
        local caption = '##gm_nav_' .. i;
        if imgui.Button(caption, { gm_nav_button_width, 66 }) and page ~= state.activePage then
            if gm_request_editor_exit('tab', page) then state.activePage = page; end
        end
        imgui.PopStyleColor(5);
        gm_tab_render_index = i;
        if not gm_png_tab_overlay(active) then gm_fantasy_tab_ornament(active); end
        -- The new 0.8.3 tab PNGs contain precisely aligned gold icons and titles.
        -- Fallback labels remain available if a texture fails to load.
        if gm_tab_get(active and 'active' or (imgui.IsItemHovered() and 'hover' or 'normal')) == nil then
            pcall(function()
                local x1,y1 = gm_vec2(imgui.GetItemRectMin());
                local x2,y2 = gm_vec2(imgui.GetItemRectMax());
                local label = gm_nav_captions[i];
                local tw,th = gm_vec2(imgui.CalcTextSize(label));
                local dl = imgui.GetWindowDrawList();
                if x1 and y1 and x2 and y2 and tw and th then
                    dl:AddText({(x1+x2-tw)*0.5,(y1+y2-th)*0.5},0xFFF9E5BB,label);
                end
            end);
        end
        if i < #gm_nav_pages then imgui.SameLine(); end
    end
    imgui.Separator();
end

-- Icon mode is intentionally separate from gear sets. The slot-symbol mode
-- uses ImGui draw primitives and does not depend on external textures.
-- GearMaster Deluxe custom slot icons are drawn with ImGui's verified
-- draw-list primitives. Matching PNG artwork is bundled in assets/icons.
-- No unsupported Ashita texture loader is called.
local function gm_draw_slot_symbol(slot)
    pcall(function()
        local dl = imgui.GetWindowDrawList();
        if not dl then return; end
        local x1, y1 = imgui.GetItemRectMin();
        local x2, y2 = imgui.GetItemRectMax();
        if type(x1) == 'table' then
            local a, b = x1, y1;
            x1, y1 = a.x or a[1], a.y or a[2];
            x2, y2 = b.x or b[1], b.y or b[2];
        end
        if type(x1) ~= 'number' or type(y1) ~= 'number' then return; end
        local gold, dark = 0xFF75BEE9, 0xFF1D314A;
        local cx, cy = x1 + 20, (y1 + y2) / 2;
        local half = math.min(22, math.max(10, (y2-y1)/2 - 2));
        dl:AddRectFilled({x1+6,cy-half}, {x1+35,cy+half}, dark, 3.0);
        dl:AddRect({x1+6,cy-half}, {x1+35,cy+half}, gold, 3.0, 0, 1.0);
        local function line(ax,ay,bx,by,w)
            dl:AddLine({cx+ax,cy+ay},{cx+bx,cy+by},gold,w or 2.0);
        end
        local function circle(ax,ay,r)
            dl:AddCircle({cx+ax,cy+ay},r,gold,16,2.0);
        end
        if slot == 'Main' or slot == 'Range' or slot == 'Ammo' then
            line(-7,12,7,-12,2.5); line(-10,6,-3,10,2.5);
            if slot == 'Range' then line(-8,-9,8,9,1.5); end
        elseif slot == 'Sub' then
            dl:AddRect({cx-9,cy-12},{cx+9,cy+11},gold,3.0,0,2.0);
            line(0,-10,0,9,1.5);
        elseif slot == 'Head' then
            dl:AddRect({cx-9,cy-3},{cx+9,cy+8},gold,4.0,0,2.0);
            line(-9,-3,-5,-11); line(-5,-11,5,-11); line(5,-11,9,-3);
        elseif slot == 'Neck' or slot == 'Ear1' or slot == 'Ear2' then
            circle(0,-3,8); circle(0,9,3);
        elseif slot == 'Ring1' or slot == 'Ring2' then
            circle(0,1,9); circle(0,1,5);
        elseif slot == 'Body' then
            line(-10,-10,-4,-14); line(-4,-14,4,-14); line(4,-14,10,-10);
            line(-10,-10,-8,12); line(-8,12,8,12); line(8,12,10,-10);
        elseif slot == 'Hands' then
            line(-8,12,-6,-10); line(-6,-10,0,-12); line(0,-12,7,-5);
            line(7,-5,9,10); line(9,10,-8,12);
        elseif slot == 'Back' then
            line(0,-13,-10,10); line(0,-13,10,10); line(-10,10,10,10);
        elseif slot == 'Waist' then
            dl:AddRect({cx-11,cy-5},{cx+11,cy+6},gold,2.0,0,2.0);
            dl:AddRect({cx-3,cy-3},{cx+4,cy+4},gold,1.0,0,1.5);
        elseif slot == 'Legs' then
            line(-8,-12,8,-12); line(-8,-12,-8,12); line(8,-12,8,12);
            line(0,-3,0,12);
        elseif slot == 'Feet' then
            line(-7,-12,-7,8); line(-7,8,8,8); line(8,8,10,12);
            line(10,12,-10,12);
        end
    end);
end

-- Draw PNGs only AFTER the entire 4x4 button grid is laid out.
-- imgui.Image changes ImGui's "last item", so drawing it between a button
-- and SameLine makes the following slot align to the IMAGE, not the button.
-- Deferred overlays keep the original grid's row/column positioning intact.
local function gm_draw_deferred_slot_png(slot, x1, y1, y2, itemid, useItemIcon)
    local tex = useItemIcon and gm_item_texture(itemid) or nil;
    if tex == nil then tex = gm_png_get(slot); end
    if tex == nil then return false; end
    local ok = pcall(function()
        local id = tonumber(gm_png_ffi.cast('uint32_t', tex));
        local dl = imgui.GetWindowDrawList();
        assert(id ~= nil and dl ~= nil);
        -- Position each icon relative to its own button rectangle, never the
        -- current ImGui cursor or the previously drawn item. Pixel-snap both
        -- axes to avoid half-pixel drift across the four columns.
        local iconSize = math.min(36, math.max(24, math.floor(y2 - y1) - 16));
        local x = math.floor(x1 + 10 + 0.5);
        local y = math.floor(y1 + ((y2 - y1) - iconSize) * 0.5 + 0.5);
        dl:AddImage(id, {x, y}, {x + iconSize, y + iconSize});
    end);
    return ok;
end

-- 0.6.70: transparent PNG overlays; never submit extra widgets or move the cursor.
local function gm_png_control_skin(kind)
    -- 0.6.90: Ashita D3D8 AddImage overlays render after native ImGui text.
    -- Opaque Navy control textures hide labels. Keep native controls visible;
    -- preserve the working slot skins and the surrounding gold panel art.
    if kind ~= 'slot_normal' and kind ~= 'slot_selected' then return; end
    -- Inputs' GetItemRectMax may include their trailing text label.
    -- Constrain the decorative overlay to the known input width.
    pcall(function()
        local x1,y1 = gm_vec2(imgui.GetItemRectMin());
        local x2,y2 = gm_vec2(imgui.GetItemRectMax());
        if not x1 or not y1 or not x2 or not y2 then return; end
        if kind == 'input' then x2 = math.min(x2, x1 + 220); end
        if kind == 'dropdown_compact' then x2 = math.min(x2, x1 + 185); end
        if kind == 'search' then x2 = math.min(x2, x1 + 290); end
        local tex = gm_frame_get('ui_' .. kind);
        if not tex then return; end
        local id = tonumber(gm_png_ffi.cast('uint32_t', tex));
        if id then imgui.GetWindowDrawList():AddImage(id,{x1,y1},{x2,y2}); end
    end);
end

-- 0.7.02: Royal Controls border-only overlays. Transparent PNG centers
-- preserve native combo/input text, focus, keyboard and hit testing.
local function gm_royal_control_border(name)
    pcall(function()
        local x1,y1 = gm_vec2(imgui.GetItemRectMin());
        local x2,y2 = gm_vec2(imgui.GetItemRectMax());
        if not x1 or not y1 or not x2 or not y2 then return; end
        local tex = gm_frame_get('ui_control_' .. name);
        if not tex then return; end
        local id = tonumber(gm_png_ffi.cast('uint32_t', tex));
        if id then
            imgui.GetWindowDrawList():AddImage(id,
                {x1,y1},{x2,y2});
        end
    end);
end

local function gm_png_catalog_skin(active)
    -- 0.6.91: Keep native catalog rows visible; PNG overlay would hide text.
    -- No additional drawing is needed here.
end

-- Royal v3 transparent overlay renderer.  Nine-slice keeps the filigree
-- corners sharp at any child-panel size, without covering controls or text.
local gm_royal_v3_cache, gm_royal_v3_attempted = {}, {};
local function gm_royal_v3_get(name)
    if gm_royal_v3_attempted[name] then return gm_royal_v3_cache[name]; end
    gm_royal_v3_attempted[name] = true;
    if not gm_png_available then return nil; end
    local path = AshitaCore:GetInstallPath() .. '\\addons\\GearMaster\\assets\\royal_v3\\' .. name .. '.png';
    local ok,tex = pcall(function()
        if not ashita.fs.exists(path) then return nil; end
        local ptr = gm_png_ffi.new('IDirect3DTexture8*[1]');
        local hr = gm_png_C.D3DXCreateTextureFromFileA(gm_png_device,path,ptr);
        if hr ~= gm_png_C.S_OK or ptr[0] == nil then return nil; end
        return gm_png_d3d.gc_safe_release(gm_png_ffi.cast('IDirect3DTexture8*',ptr[0]));
    end);
    if ok then gm_royal_v3_cache[name] = tex; end
    return gm_royal_v3_cache[name];
end
local function gm_royal_v3_frame(name, x1,y1,x2,y2)
    local tex=gm_royal_v3_get(name);
    if not tex or x2-x1 < 80 or y2-y1 < 80 then return; end
    local id=tonumber(gm_png_ffi.cast('uint32_t',tex));
    if not id then return; end
    local dl=imgui.GetWindowDrawList();
    -- 0.9.7: independent U/V slices: the artwork is 640x420, not square.
    -- Keep ornate corners at a fixed display size; stretch only the rails.
    local ex=math.min(43,(x2-x1)*0.13);
    local ey=math.min(43,(y2-y1)*0.17);
    local xs={x1,x1+ex,x2-ex,x2};
    local ys={y1,y1+ey,y2-ey,y2};
    local us={0,82/640,1-82/640,1};
    local vs={0,82/420,1-82/420,1};
    for i=1,3 do for j=1,3 do
        dl:AddImage(id,{xs[i],ys[j]},{xs[i+1],ys[j+1]},
            {us[i],vs[j]},{us[i+1],vs[j+1]});
    end end
    -- Deluxe: subtle inner bevel and two highlights. The filigree remains
    -- in the transparent PNG; lines are inset so no adjacent panels collide.
    local gold=0xB889C7F6;
    dl:AddLine({x1+ex,y1+4},{x2-ex,y1+4},gold,1.0);
    dl:AddLine({x1+ex,y2-5},{x2-ex,y2-5},0x685A96D5,1.0);
    dl:AddLine({x1+5,y1+ey},{x1+5,y2-ey},0x605C9BD8,1.0);
    dl:AddLine({x2-6,y1+ey},{x2-6,y2-ey},0x605C9BD8,1.0);
end

-- 0.8.4: Transparent, text-free Royal skins. Native controls keep all hitboxes,
-- editable text, scroll behavior, and original equipment geometry.
-- 0.8.6: Actual Royal PNG control skins, transparent center so the native
-- ImGui label, editing, hover and click functionality remain fully intact.
-- 0.8.9: Nine-slice Royal controls.  Preserve original PNG corners while
-- stretching only the center.  Draw-list overlays do not change hitboxes.
local function gm_royal_control_nineslice(name, left, right, top, bottom)
    pcall(function()
        local tex = gm_royal_v3_get('live_' .. name);
        if not tex then return; end
        local x1,y1=gm_vec2(imgui.GetItemRectMin());
        local x2,y2=gm_vec2(imgui.GetItemRectMax());
        if not x1 or not y1 or not x2 or not y2 then return; end
        local w,h=x2-x1,y2-y1;
        if w < 32 or h < 12 then return; end
        local id=tonumber(gm_png_ffi.cast('uint32_t',tex));
        if not id then return; end
        local dl=imgui.GetWindowDrawList();
        -- live_catalog textures are 493x37; use normalized 14px end caps.
        local cap=math.min(14,w*0.18);
        local u=14/493;
        if left == 0 then cap = 3; u = 3/493; end
        local xs={x1,x1+cap,x2-cap,x2};
        local us={0,u,1-u,1};
        for k=1,3 do
            dl:AddImage(id,{xs[k],y1},{xs[k+1],y2},
                {us[k],0},{us[k+1],1});
        end
    end);
end

-- 0.9.0: Nine-slice the transparent Royal field border rather than
-- scaling the entire texture (which distorts the ornate end caps).
-- The ImGui widget stays responsible for interaction and text.
-- 0.9.1: Compact high-contrast Royal PNG frames, matched to native ImGui
-- control height. Three-slice preserves corners without covering text.
-- 0.9.3: Paint the glossy PNG BEFORE the native control so text and input
-- always remain on top. FrameBg colors are transparent only for these widgets.
-- 0.9.4: One reusable tall Royal control. A 36px visual area is
-- reserved independently of the native ImGui input height. No PushStyleVar
-- calls: Ashita v4 rejected that overload in earlier builds.
local gm_royal_control_layout = nil;
local function gm_royal_control_begin(name, width)
    local x,y=gm_vec2(imgui.GetCursorScreenPos());
    local w=math.max(40, tonumber(width) or 180);
    local h=36;
    gm_royal_control_layout = nil;
    if x and y and type(imgui.SetCursorScreenPos)=='function' then
        gm_royal_control_layout = {x=x,y=y,w=w,h=h};
        -- Native widget is inset vertically and horizontally in the PNG.
        imgui.SetCursorScreenPos({x+7,y+8});
        imgui.PushItemWidth(w-14);
    end
    pcall(function()
        local tex=gm_royal_v3_get('live_' .. name);
        if not tex or not x or not y then return; end
        local id=tonumber(gm_png_ffi.cast('uint32_t',tex));
        if not id then return; end
        local srcw=name == 'search' and 314 or (name == 'dropdown' and 240 or 288);
        local cap=math.min(20,w*0.18); local u=20/srcw;
        local xs={x,x+cap,x+w-cap,x+w};local us={0,u,1-u,1};
        local dl=imgui.GetWindowDrawList();
        -- Strong native navy fill: independent of PNG alpha / texture loading.
        -- Texture is still layered on top for the ornate gold edges.
        dl:AddRectFilled({x+3,y+3},{x+w-3,y+h-3},0xFF1F1007,5.0);
        dl:AddRectFilled({x+5,y+5},{x+w-5,y+16},0xFF63371A,3.0);
        dl:AddLine({x+12,y+6},{x+w-12,y+6},0xC0F2CB89,1.0);
        dl:AddLine({x+12,y+h-6},{x+w-12,y+h-6},0x906C9BCB,1.0);
        for k=1,3 do
            dl:AddImage(id,{xs[k],y},{xs[k+1],y+h},{us[k],0},{us[k+1],1});
        end
    end);
    imgui.PushStyleColor(0, {1.0,0.97,0.88,1.0});
    imgui.PushStyleColor(7, {0.035,0.085,0.16,0.0});
    imgui.PushStyleColor(8, {0.10,0.22,0.37,0.0});
    imgui.PushStyleColor(9, {0.10,0.22,0.37,0.0});
end
local function gm_royal_control_end()
    imgui.PopStyleColor(4);
    local layout=gm_royal_control_layout;
    gm_royal_control_layout=nil;
    if layout then
        imgui.PopItemWidth();
        -- Dummy is the final ImGui item: SameLine uses its full 36px
        -- rectangle, rather than the native 18px input rectangle.
        imgui.SetCursorScreenPos({layout.x,layout.y});
        imgui.Dummy({layout.w,layout.h});
    end
end

local function gm_royal_field_skin(name)
    pcall(function()
        local tex = gm_royal_v3_get('live_' .. name);
        if not tex then return; end
        local x1,y1=gm_vec2(imgui.GetItemRectMin());
        local x2,y2=gm_vec2(imgui.GetItemRectMax());
        if not x1 or not y1 or not x2 or not y2 then return; end
        if x2-x1 < 36 or y2-y1 < 12 then return; end
        local id=tonumber(gm_png_ffi.cast('uint32_t',tex));
        if not id then return; end
        local sourceWidth = name == 'search' and 314 or (name == 'dropdown' and 240 or 288);
        local cap = math.min(20, (x2-x1)*0.20);
        local u = 20/sourceWidth;
        local xs={x1,x1+cap,x2-cap,x2};
        local us={0,u,1-u,1};
        local dl=imgui.GetWindowDrawList();
        for k=1,3 do
            dl:AddImage(id,{xs[k],y1},{xs[k+1],y2},{us[k],0},{us[k+1],1});
        end
    end);
end

local function gm_royal_live_skin(name)
    pcall(function()
        local tex = gm_royal_v3_get('live_' .. name);
        if not tex then return; end
        local x1,y1=gm_vec2(imgui.GetItemRectMin());
        local x2,y2=gm_vec2(imgui.GetItemRectMax());
        if not x1 or not y1 or not x2 or not y2 then return; end
        if x2-x1 < 15 or y2-y1 < 10 then return; end
        local id=tonumber(gm_png_ffi.cast('uint32_t',tex));
        if id then imgui.GetWindowDrawList():AddImage(id,{x1,y1},{x2,y2}); end
    end);
end

local function gm_royal_polish_item(kind, active)
    -- Gold trim only: do not paint opaque PNGs over ImGui text, icons or hitboxes.
    pcall(function()
        local x1,y1=gm_vec2(imgui.GetItemRectMin());
        local x2,y2=gm_vec2(imgui.GetItemRectMax());
        if not x1 or not y1 or not x2 or not y2 then return; end
        local hovered = imgui.IsItemHovered();
        local gold = active and 0xFF63C9FF or (hovered and 0xFF8DD9FF or 0xFF547FB5);
        local dl=imgui.GetWindowDrawList();
        dl:AddRect({x1+1,y1+1},{x2-1,y2-1},gold,3.0,0,active and 2.0 or 1.0);
        if kind == 'catalog' or kind == 'button' then
            dl:AddLine({x1+6,y1+3},{x1+23,y1+3},gold,1.3);
            dl:AddLine({x2-23,y2-3},{x2-6,y2-3},gold,1.3);
        end
    end);
end

local function gm_png_panel_skin()
    pcall(function()
        local x,y=gm_vec2(imgui.GetWindowPos());
        local w,h=gm_vec2(imgui.GetWindowSize());
        if x and y and w and h then
            gm_royal_v3_frame('royal_panel_098',x+2,y+2,x+w-2,y+h-2);
        end
    end);
end

-- 0.6.69: subtle decorative accent on existing action buttons.
-- DrawList-only: does not affect button dimensions, hit boxes or scrolling.
local function gm_fantasy_action_accent(primary)
    pcall(function()
        local x1,y1 = gm_vec2(imgui.GetItemRectMin());
        local x2,y2 = gm_vec2(imgui.GetItemRectMax());
        if not x1 or not y1 or not x2 or not y2 then return; end
        local dl = imgui.GetWindowDrawList();
        if not dl then return; end
        local gold = primary and 0xFF72C5F1 or 0xFF4F96C3;
        dl:AddLine({x1+3,y1+7},{x1+3,y1+3},gold,1.0);
        dl:AddLine({x1+3,y1+3},{x1+13,y1+3},gold,1.0);
        dl:AddLine({x2-13,y2-3},{x2-3,y2-3},gold,1.0);
        dl:AddLine({x2-3,y2-3},{x2-3,y2-7},gold,1.0);
    end);
end

-- UI-only toggle: the catalog is hidden without changing selected items or sets.
local gm_catalog_open = true;
-- Inspector state is UI-only; does not modify any saved gear sets.
local gm_inspector_expanded = false;

-- 0.6.85: thin inner panel boundary inspired by the reference image.
-- Decorative only: does not affect ImGui input or equipment state.
local function gm_fantasy_section_divider(offset)
    pcall(function()
        local x,y = gm_vec2(imgui.GetWindowPos());
        local w,h = gm_vec2(imgui.GetWindowSize());
        if not x or not y or not w or not h then return; end
        local yy = y + offset;
        if yy > y + h - 25 then return; end
        local dl = imgui.GetWindowDrawList();
        dl:AddLine({x+12,yy},{x+w-12,yy},0xFF638CBF,1.0);
        dl:AddLine({x+12,yy+2},{x+w-12,yy+2},0xFF2A476E,1.0);
        dl:AddCircleFilled({x+15,yy+1},2,0xFF9AD9F5,8);
        dl:AddCircleFilled({x+w-15,yy+1},2,0xFF9AD9F5,8);
    end);
end

local function draw_set_editor()
    -- Reference-inspired control deck: four aligned fields, actions on their own row.
    -- Labels are placed above controls, so ImGui never steals width for suffix text.
    imgui.Spacing();
    -- Style stacks are deliberately unchanged; Ashita ImGui bindings differ by variant.
    imgui.TextColored({ 0.90, 0.72, 0.38, 1.0 }, 'LOAD SET');
    imgui.SameLine(260);
    imgui.TextColored({ 0.90, 0.72, 0.38, 1.0 }, 'CATEGORY');
    imgui.SameLine(515);
    imgui.TextColored({ 0.90, 0.72, 0.38, 1.0 }, 'JOB');
    imgui.SameLine(770);
    imgui.TextColored({ 0.90, 0.72, 0.38, 1.0 }, 'NEW SET NAME');

    imgui.PushItemWidth(235);
    gm_royal_control_begin('dropdown', 235);
    if imgui.BeginCombo('##gm_load_set', state.selectedSet) then
        local names = {};
        for name in pairs(state.sets) do names[#names + 1] = name; end
        table.sort(names);
        for _, name in ipairs(names) do
            if imgui.Selectable(name, state.selectedSet == name) then
                state.selectedSet = name;
                state.selectedJob = state.sets[name]._job or 'Any';
                state.selectedCategory = display_category(state.sets[name]._category);
            end
        end
        imgui.EndCombo();
    end
    gm_royal_control_end(); -- restore default text color
    
    -- Royal PNG frame provides the field ornament.
    imgui.PopItemWidth();
    imgui.SameLine(260);
    imgui.PushItemWidth(225);
    gm_royal_control_begin('dropdown', 225);
    if imgui.BeginCombo('##gm_category', display_category(state.selectedCategory)) then
        for _, category in ipairs(categories) do
            if imgui.Selectable(category, display_category(state.selectedCategory) == category) then
                state.selectedCategory = category;
                if state.sets[state.selectedSet] then
                    state.sets[state.selectedSet]._category = category;
                end
            end
        end
        imgui.EndCombo();
    end
    gm_royal_control_end(); -- restore default text color
    
    -- Royal PNG frame provides the field ornament.
    imgui.PopItemWidth();
    imgui.SameLine(515);
    imgui.PushItemWidth(225);
    gm_royal_control_begin('dropdown', 225);
    if imgui.BeginCombo('##gm_job', state.selectedJob) then
        for _, job in ipairs(jobs) do
            if imgui.Selectable(job, state.selectedJob == job) then
                state.selectedJob = job;
                if state.sets[state.selectedSet] then state.sets[state.selectedSet]._job = job; end
            end
        end
        imgui.EndCombo();
    end
    gm_royal_control_end(); -- restore default text color
    
    -- Royal PNG frame provides the field ornament.
    imgui.PopItemWidth();
    imgui.SameLine(770);
    imgui.PushItemWidth(225);
    gm_royal_control_begin('input', 225);
    imgui.InputText('##gm_new_set_name', state.newSetName, state.newSetNameSize);
    gm_royal_control_end();
    
    -- Royal PNG frame provides the field ornament.
    imgui.PopItemWidth();

    -- 0.7.01: Royal toolbar PNGs are drawn over a native clickable button.
    -- The PNGs contain their own lettering; using a hidden button label
    -- avoids doubled text and retains the original click behaviour.
    -- If a texture cannot be loaded, the native text button is used.
    local function royal_toolbar_button(kind, fallback, id, width)
        local texture = gm_frame_get('ui_toolbar_' .. kind .. '_rect');
        local label = texture and ('##gm_royal_' .. id) or (fallback .. '##gm_royal_' .. id);
        local clicked = imgui.Button(label, { width, 43 });
        if texture then
            pcall(function()
                local x1, y1 = gm_vec2(imgui.GetItemRectMin());
                local x2, y2 = gm_vec2(imgui.GetItemRectMax());
                local texid = tonumber(gm_png_ffi.cast('uint32_t', texture));
                if x1 and y1 and x2 and y2 and texid then
                    imgui.GetWindowDrawList():AddImage(texid,
                        { x1, y1 }, { x2, y2 });
                end
            end);
        end
        gm_royal_polish_item('button', false);
        return clicked;
    end
    -- Keep actions on a dedicated row: no right-edge clipping.
    imgui.Spacing();
    -- Align the first action with the first toolbar control, not an indented row.
    pcall(function() imgui.SetCursorPosX(0); end);
    if royal_toolbar_button('create', '  +  CREATE SET', 'create', 180) then create_set(); end
    imgui.SameLine(0, 3);
    if royal_toolbar_button('duplicate', '  DUPLICATE SET', 'duplicate', 180) then
        copy_set(state.selectedSet, state.newSetName[1] or '');
    end
    imgui.SameLine(0, 3);
    if royal_toolbar_button('import', '  IMPORT EQUIPPED', 'import', 180) then
        import_equipped_as_new_set();
    end
    imgui.Spacing();
    if imgui.Button(gm_catalog_open and '[-]  Equipment Catalog einklappen##gm_catalog_toggle' or '[+]  Equipment Catalog oeffnen##gm_catalog_toggle') then
        gm_catalog_open = not gm_catalog_open;
    end
    gm_png_control_skin('toggle');
    imgui.SameLine();
    imgui.TextColored({ 0.67, 0.73, 0.79, 1.0 }, gm_catalog_open and 'ROYAL ARMORY  /  EQUIPMENT WORKSPACE' or 'ROYAL ARMORY  /  FOCUS MODE');
    -- No-scroll layout test: reserve enough vertical space for the full 4x4 grid,
    -- inspector actions and right preview. Only the equipment matches list
    -- is intended to scroll in the standard (collapsed stats) configuration.
    -- Panels follow the actual window size; only the item list and long stats scroll.
    local gm_avail_w, gm_avail_h = gm_vec2(imgui.GetContentRegionAvail());
    gm_avail_w = tonumber(gm_avail_w) or 1360;
    gm_avail_h = tonumber(gm_avail_h) or 755;
    local gm_panel_height = math.max(500, math.floor(gm_avail_h - 53));
    local gm_left_width = gm_catalog_open and math.floor(gm_avail_w * 0.535) or 0;
    local gm_vault_height = math.max(425, math.floor(gm_panel_height * 0.635));
    local gm_inspector_height = math.max(180, gm_panel_height - gm_vault_height - 12);
    -- Mirror the upper and lower panel heights for a symmetrical comparison.
    local gm_catalog_height = gm_vault_height;
    local gm_effects_height = gm_inspector_height;

    local gm_fixed_panel_flags = bit.bor(ImGuiWindowFlags_NoScrollbar, ImGuiWindowFlags_NoScrollWithMouse);
    -- Equipment and item details share the left column; item browser is on the right.
    -- Keep the existing slot selection and resource details routines unchanged.
    imgui.PushStyleColor(2, { 0.019, 0.050, 0.104, 1.0 });
    imgui.PushStyleColor(5, { 0.67, 0.48, 0.23, 1.0 });
    imgui.BeginChild('gm_setmaker_left', { gm_left_width, gm_panel_height }, ImGuiChildFlags_Borders, gm_fixed_panel_flags);
    local set = state.sets[state.selectedSet];
    if not set then
        imgui.Text('Choose or create a set before assigning equipment.');
    end
    imgui.PushStyleColor(3, { 0.026, 0.067, 0.127, 1.0 }); -- midnight navy panel background
    imgui.BeginChild('gm_equipment_vault', { 0, gm_vault_height }, ImGuiChildFlags_Borders, gm_fixed_panel_flags);
    imgui.TextColored({ 1.0, 0.83, 0.49, 1.0 }, '  *  EQUIPMENT SLOTS (16)  *');
    imgui.SameLine();
    imgui.TextColored({ 0.57, 0.70, 0.81, 1.0 }, '  16 SLOTS  |  CLICK TO SELECT');
    imgui.Separator();
    -- Deluxe slot renderer: retain real ImGui buttons for reliable Ashita
    -- hit-testing; decorate their screen rectangles with a custom draw list.
    -- If the host binding lacks any draw-list method, the button still works.
    local function draw_slot_decoration(slot, selected)
        pcall(function()
            local dl = imgui.GetWindowDrawList();
            if not dl then return; end
            local x1, y1 = imgui.GetItemRectMin();
            local x2, y2 = imgui.GetItemRectMax();
            -- Some bindings return vec2 tables rather than separate numbers.
            if type(x1) == 'table' then
                local a, b = x1, y1;
                x1, y1 = a.x or a[1], a.y or a[2];
                x2, y2 = b.x or b[1], b.y or b[2];
            end
            if type(x1) ~= 'number' or type(x2) ~= 'number' then return; end
            local gold = selected and 0xFF91DFFF or 0xFF55B5E5;
            -- Royal gold inner outline with precise corners.
            dl:AddRect({x1+2,y1+2}, {x2-2,y2-2}, gold, 3.0, 0, selected and 2.2 or 1.2);
            dl:AddLine({x1+7,y1+7},{x1+17,y1+7},gold,1.0);
            dl:AddLine({x1+7,y1+7},{x1+7,y1+17},gold,1.0);
            dl:AddLine({x2-17,y2-7},{x2-7,y2-7},gold,1.0);
            dl:AddLine({x2-7,y2-17},{x2-7,y2-7},gold,1.0);
        end);
    end
    -- Use all available horizontal space when the catalog is folded away.
    -- Keep four columns and reserve a fixed area for the drawn icon.
    local slotWidth = 174;
    pcall(function()
        local avail = imgui.GetContentRegionAvail();
        local width = type(avail) == 'table' and (avail.x or avail[1]) or avail;
        if type(width) == 'number' and width > 0 then
            -- Three SameLine gaps between four buttons (default 8px each).
            -- Leave a little safety room for child borders / rounding.
            slotWidth = math.max(118, math.floor((width - 28) / 4));
        end
    end);
    -- Taller name-first cards: retain both the slot and the item's readable name.
    -- The inspector stays below the grid and the fixed outer panel never scrolls.
    local slotHeight = math.max(76, math.min(112, math.floor((gm_vault_height - 82) / 4) - 6));
    local maxNameChars = math.max(10, math.floor((slotWidth - 52) / 7));
    local gm_slot_png_overlays = {};
    for rowIndex, row in ipairs(slot_grid) do
        for colIndex, slot in ipairs(row) do
            local entry = set and set[slot] or nil;
            local fullName = entry and (entry.name or item_name(entry.id)) or '[Empty]';
            local name = tostring(fullName);
            -- Two compact lines at most. Full text remains available in the
            -- inspector and in a hover tooltip, never clipped into next tile.
            local maxLine = math.max(9, math.floor((slotWidth - 66) / 7));
            if #name > maxLine then
                local cut = name:sub(1, maxLine);
                local breakAt = cut:match('^.*()%s');
                local firstLen = (breakAt and breakAt > 6) and (breakAt - 1) or maxLine;
                local rest = name:sub(firstLen + 1):gsub('^%s+', '');
                if #rest > maxLine then rest = rest:sub(1, maxLine - 2) .. '..'; end
                name = name:sub(1, firstLen) .. '\n' .. rest;
            end
            -- Royal 0.9.20: button labels are centered based on variable name
            -- length. Draw labels in a fixed column instead.
            local canDrawSlotText = false;
            pcall(function()
                local dl = imgui.GetWindowDrawList();
                canDrawSlotText = dl ~= nil and type(dl.AddText) == 'function';
            end);
            local label = canDrawSlotText
                and ('##slot_' .. slot)
                or ('       ' .. slot:upper() .. '\n       ' .. name .. '##slot_' .. slot);
            local highlighted = state.selectedSlot == slot;
            if highlighted then
                imgui.PushStyleColor(21, { 0.34, 0.235, 0.09, 1.0 });
                imgui.PushStyleColor(22, { 0.46, 0.33, 0.14, 1.0 });
                imgui.PushStyleColor(5, { 1.0, 0.84, 0.52, 1.0 });
            else
                -- Match the brighter alternating navy used by Royal Catalog rows.
                imgui.PushStyleColor(21, { 0.075, 0.14, 0.23, 1.0 });
                imgui.PushStyleColor(22, { 0.15, 0.255, 0.39, 1.0 });
                imgui.PushStyleColor(5, { 0.71, 0.54, 0.28, 1.0 });
            end
            -- Anchor button fallback text left instead of centering variable-width names.
            local pushedAlignment = pcall(function()
                imgui.PushStyleVar(6, { 0.0, 0.5 }); -- ImGuiStyleVar_ButtonTextAlign
            end);
            local clicked = imgui.Button(label, { slotWidth, slotHeight });
            if pushedAlignment then pcall(function() imgui.PopStyleVar(1); end); end
            -- Always expose the original full name even on narrow screens.
            pcall(function()
                if imgui.IsItemHovered() then
                    imgui.SetTooltip(slot:upper() .. '  /  ' .. tostring(fullName));
                end
            end);
            draw_slot_decoration(slot, highlighted);
            if canDrawSlotText then
                pcall(function()
                    local tx1, ty1 = imgui.GetItemRectMin();
                    local tx2, ty2 = imgui.GetItemRectMax();
                    if type(tx1) == 'table' then
                        local mn, mx = tx1, ty1;
                        tx1, ty1 = mn.x or mn[1], mn.y or mn[2];
                        tx2, ty2 = mx.x or mx[1], mx.y or mx[2];
                    end
                    local dl = imgui.GetWindowDrawList();
                    local textX = math.floor(tx1 + 64 + 0.5);
                    local lineHeight = 17;
                    local lines = {};
                    for part in (name .. '\n'):gmatch('(.-)\n') do
                        lines[#lines + 1] = part;
                    end
                    local totalHeight = (1 + #lines) * lineHeight;
                    local textY = math.floor(ty1 + ((ty2 - ty1) - totalHeight) * 0.5 + 0.5);
                    local color = highlighted and 0xFFEBD8B0 or 0xFFE6DFCF;
                    dl:AddText({textX, textY}, color, slot:upper());
                    for i, part in ipairs(lines) do
                        dl:AddText({textX, textY + i * lineHeight}, color, part);
                    end
                end);
            end
            -- 0.6.75: translucent PNG slot trim; same widget and dimensions.
            -- Deliberately omit the extra slot trim PNG; one clean border only.
            -- Capture the BUTTON rectangle before any image is drawn.
            local x1, y1 = imgui.GetItemRectMin();
            local x2, y2 = imgui.GetItemRectMax();
            if type(x1) == 'table' then
                local mn, mx = x1, y1;
                x1, y1 = mn.x or mn[1], mn.y or mn[2];
                x2, y2 = mx.x or mx[1], mx.y or mx[2];
            end
            if type(x1) == 'number' and type(y1) == 'number' and type(y2) == 'number' and (gm_png_get(slot) ~= nil or (state.equipmentIconMode == 'FFXI item icons' and entry and entry.id)) then
                gm_slot_png_overlays[#gm_slot_png_overlays + 1] = { slot, x1, y1, y2, entry and entry.id or nil, state.equipmentIconMode == 'FFXI item icons' };
            else
                gm_draw_slot_symbol(slot);
            end
            imgui.PopStyleColor(3);
            if clicked then
                state.selectedSlot = slot;
                -- Preserve the catalog preview for side-by-side comparison.
                -- Changing slots must never replace the right-hand item.
                state.search[1] = '';
            end
            -- Full names remain accessible in the Item Inspector below.
            if colIndex < 4 then imgui.SameLine(); end
        end
    end
    -- PNGs are drawn as overlays after all 16 buttons and SameLine calls.
    -- Restore the cursor so the Item Inspector keeps its original position.
    for _, overlay in ipairs(gm_slot_png_overlays) do
        if not gm_draw_deferred_slot_png(overlay[1], overlay[2], overlay[3], overlay[4], overlay[5], overlay[6]) then
            -- Fall back to the native button if draw-list image support is absent.
        end
    end
    -- Royal minimal panel: native thin border, no extra ornate overlay
    gm_fantasy_panel_ornaments();
    gm_png_panel_skin();
    imgui.EndChild(); -- equipment vault
    imgui.PopStyleColor(1); -- restore panel ChildBg
    imgui.Spacing();
    imgui.PushStyleColor(3, { 0.026, 0.067, 0.127, 1.0 }); -- midnight navy panel background
    imgui.BeginChild('gm_item_inspector_panel', { 0, gm_inspector_height }, ImGuiChildFlags_Borders, gm_fixed_panel_flags);
    imgui.TextColored({ 0.98, 0.78, 0.39, 1.0 }, '  SET INSPECTOR');
    imgui.SameLine();
    imgui.TextColored({ 0.57, 0.70, 0.81, 1.0 }, '  /  ' .. state.selectedSlot:upper());
    imgui.Separator();
    -- Independent scrolling details, with a fixed action bar beneath them.
    imgui.BeginChild('gm_set_inspector_scroll', { 0, math.max(75, gm_inspector_height - 90) }, ImGuiChildFlags_Borders, 0);
    local detailsItem = nil;
    if set and set[state.selectedSlot] then
        local equipped = set[state.selectedSlot];
        detailsItem = {
            id = equipped.id,
            name = equipped.name or item_name(equipped.id),
            container = equipped.container or 'Saved set',
            containerId = equipped.containerId,
            index = equipped.index,
            extraHex = equipped.extraHex,
        };
    end
    if detailsItem then
        imgui.TextColored({ 1.0, 0.84, 0.54, 1.0 }, detailsItem.name);
        imgui.TextColored({ 0.68, 0.76, 0.84, 1.0 }, tostring(detailsItem.container) .. '  /  Item ID ' .. tostring(detailsItem.id));
        imgui.Separator();
        local okRes, res = pcall(function() return resources:GetItemById(detailsItem.id); end);
        if okRes and res then
            local desc = gm_resource_description(res);
            if desc then
                imgui.TextWrapped(desc);
            else
                imgui.TextWrapped('No equipment effects description in client resources (showing available resource values).');
                for _, field in ipairs(detail_fields) do
                    local okVal, value = pcall(function() return res[field[2]]; end);
                    if okVal and (type(value) == 'number' or type(value) == 'string') and value ~= 0 and value ~= '' then
                        imgui.TextWrapped(field[1] .. ': ' .. tostring(value));
                    end
                end
            end
        else
            imgui.TextWrapped('No resource information available for this item.');
        end
        imgui.TextColored({ 0.56, 0.67, 0.76, 1.0 }, gm_augment_info(detailsItem));
    else
        imgui.TextWrapped('No item equipped in this set slot. Select a catalog item to compare.');
    end
    imgui.EndChild();
    imgui.Spacing();
    imgui.PushStyleColor(21, { 0.42, 0.30, 0.12, 1.0 });
    imgui.PushStyleColor(22, { 0.55, 0.40, 0.17, 1.0 });
    if imgui.Button('Equip selected##setmaker') then
        if not set then
            state.status = 'Create or load a set first.';
        elseif not state.selectedItem then
            state.status = 'Select an item from the list first.';
        elseif not slot_matches(state.selectedItem, state.selectedSlot) then
            state.status = 'This item cannot be equipped in the selected slot.';
        else
            assign_selected();
        end
    end
    imgui.PopStyleColor(2);
    gm_png_control_skin('button_primary');
    gm_fantasy_action_accent(true);
    imgui.SameLine();
    if imgui.Button('Clear slot') then
        if set then set[state.selectedSlot] = nil; state.status = 'Slot cleared (save to persist).'; end
    end
    gm_png_control_skin('button_normal');
    gm_fantasy_action_accent(false);
    imgui.SameLine();
    imgui.PushStyleColor(21, { 0.32, 0.225, 0.085, 1.0 });
    imgui.PushStyleColor(22, { 0.46, 0.32, 0.12, 1.0 });
    if imgui.Button('Save sets') then gm_save_or_warn(); end
    imgui.PopStyleColor(2);
    gm_png_control_skin('button_primary');
    gm_fantasy_action_accent(true);
    -- Royal minimal panel: native thin border, no extra ornate overlay
    gm_png_panel_skin();
    imgui.EndChild(); -- item inspector panel
    imgui.PopStyleColor(1); -- restore panel ChildBg
    imgui.EndChild(); -- left column
    imgui.PopStyleColor(2);
    if gm_catalog_open then
    imgui.SameLine();
    imgui.PushStyleColor(2, { 0.019, 0.050, 0.104, 1.0 });
    imgui.PushStyleColor(5, { 0.67, 0.48, 0.23, 1.0 });
    imgui.BeginChild('gm_setmaker_right', { 0, gm_panel_height }, ImGuiChildFlags_Borders, gm_fixed_panel_flags);
    imgui.PushStyleColor(3, { 0.026, 0.067, 0.127, 1.0 }); -- midnight navy panel background
    imgui.BeginChild('gm_catalog_library_panel', { 0, gm_catalog_height }, ImGuiChildFlags_Borders, gm_fixed_panel_flags);
    imgui.TextColored({ 0.98, 0.78, 0.39, 1.0 }, '  ITEM CATALOG');
    imgui.SameLine();
    imgui.TextColored({ 0.57, 0.70, 0.81, 1.0 }, '  FILTERED FOR: ' .. state.selectedSlot:upper());
    imgui.SameLine();
    if imgui.Button('RESCAN##setmaker') then scan_inventory(); end
    gm_png_control_skin('button_normal');
    gm_royal_polish_item('button', false);
    gm_fantasy_action_accent(false);
    -- 0.6.96: Draw a gold magnifier with native ImGui lines.
    -- The PNG-only implementation was not visible in Ashita.
    -- A reserved 26x26 ImGui item keeps the icon out of the input hitbox.
    imgui.Dummy({ 26, 26 });
    pcall(function()
        local x, y = gm_vec2(imgui.GetItemRectMin());
        local dl = imgui.GetWindowDrawList();
        if not x or not y or not dl then return; end
        local gold = 0xFF5DB8E0; -- ABGR packed: warm metallic gold, not blue
        -- Octagonal glass: no font glyph or texture loading required.
        local cx, cy, r = x + 11, y + 11, 7;
        local pts = {};
        for k = 0, 7 do
            local angle = (k / 8) * math.pi * 2;
            pts[k + 1] = { cx + math.cos(angle) * r,
                           cy + math.sin(angle) * r };
        end
        for k = 1, 8 do
            local a, b = pts[k], pts[(k % 8) + 1];
            dl:AddLine({ a[1], a[2] }, { b[1], b[2] }, gold, 2.2);
        end
        dl:AddLine({ cx + 5, cy + 5 }, { x + 24, y + 24 }, gold, 3.0);
    end);
    imgui.SameLine(0, 0); -- attach search input directly to magnifier
    -- Use the catalog child width: GetContentRegionAvail is sometimes
    -- clipped or stale in Ashita v4 and previously produced a short field.
    local searchAvail = imgui.GetContentRegionAvail();
    local searchWidth = select(1, gm_vec2(searchAvail)) or 0;
    local catalogWindowWidth = select(1, gm_vec2(imgui.GetWindowSize())) or 0;
    searchWidth = math.max(tonumber(searchWidth) or 0,
        (tonumber(catalogWindowWidth) or 0) - 62);
    imgui.PushItemWidth(math.max(160, searchWidth - 12));
    gm_royal_control_begin('search', math.max(160, searchWidth - 12));
    imgui.InputText('##gm_royal_search', state.search, state.searchSize);
    -- The transparent Royal PNG is the sole input outline.
    gm_royal_control_end();
    
    imgui.PopItemWidth();
    imgui.Spacing();
    -- Clear ON/OFF indicators: the native checkbox tick is tiny in Ashita.
    -- Keep native widgets for interaction and add readable status labels.
    imgui.PushStyleColor(6, { 0.96, 0.77, 0.30, 1.0 }); -- CheckMark
    imgui.PushStyleColor(7, { 0.12, 0.22, 0.34, 1.0 }); -- SliderGrab (fallback)
    imgui.Checkbox('Compatible Slot##setmaker', state.filterSlotItems);
    imgui.SameLine();
    imgui.TextColored(state.filterSlotItems[1] and { 1.0, 0.81, 0.34, 1.0 } or { 0.65, 0.72, 0.81, 1.0 },
        state.filterSlotItems[1] and '[ON]' or '[OFF]');
    imgui.SameLine(0, 18);
    imgui.Checkbox('Compatible Job##setmaker', state.filterJobItems);
    imgui.SameLine();
    imgui.TextColored(state.filterJobItems[1] and { 1.0, 0.81, 0.34, 1.0 } or { 0.65, 0.72, 0.81, 1.0 },
        state.filterJobItems[1] and '[ON]' or '[OFF]');
    imgui.PopStyleColor(2);
    if state.filterJobItems[1] and current_job() == 'Unknown' then
        imgui.TextColored({ 0.96, 0.70, 0.37, 1.0 }, 'Current main job not detected.');
    end

    local matches = 0;
    imgui.PushStyleColor(3, { 0.018, 0.040, 0.085, 1.0 });
    imgui.BeginChild('gm_setmaker_matches', { 0, math.max(165, gm_catalog_height - 115) }, ImGuiChildFlags_Borders);
    imgui.PushStyleColor(0, { 0.95, 0.89, 0.74, 1.0 }); -- catalog text contrast
    for i, item in ipairs(state.items) do
        local query = state.search[1]:lower();
        if (not state.filterSlotItems[1] or slot_matches(item, state.selectedSlot))
            and (not state.filterJobItems[1] or job_matches(item, current_job()))
            and (query == '' or item.name:lower():find(query, 1, true)) then
            matches = matches + 1;
            local active = state.selectedItem == item;
            -- 0.6.94: Native full-width ImGui buttons make every catalog
            -- entry a visible card. Unlike draw-list rectangles, their
            -- background is rendered by ImGui itself and cannot silently
            -- disappear because of an unsupported draw-list signature.
            local avail = imgui.GetContentRegionAvail();
            local rowWidth = select(1, gm_vec2(avail));
            local windowWidth = select(1, gm_vec2(imgui.GetWindowSize()));
            -- Some Ashita builds return a clipped region width here.
            -- The child window width is stable and includes the scroll rail.
            rowWidth = math.max(tonumber(rowWidth) or 0,
                (tonumber(windowWidth) or 540) - 32);
            rowWidth = math.max(160, rowWidth - 7);
            local normal = active and { 0.25, 0.185, 0.085, 1.0 }
                or (matches % 2 == 0 and { 0.075, 0.14, 0.23, 1.0 }
                    or { 0.065, 0.125, 0.215, 1.0 });
            imgui.PushStyleColor(21, normal); -- ImGuiCol_Button
            imgui.PushStyleColor(22, { 0.12, 0.21, 0.32, 1.0 }); -- hovered
            imgui.PushStyleColor(23, { 0.32, 0.235, 0.11, 1.0 }); -- pressed
            imgui.PushStyleColor(0, { 0.97, 0.91, 0.79, 1.0 }); -- readable text
            imgui.PushStyleColor(5, active and { 0.95, 0.74, 0.34, 1.0 }
                or { 0.51, 0.40, 0.23, 1.0 }); -- border
            -- 0.7.00: Keep native button interaction; use left-aligned
            -- draw-list text only when this Ashita build exposes AddText.
            -- Otherwise the original centered native label is preserved.
            local displayName = tostring(item.name) .. '  /  ' .. tostring(item.container);
            local canDrawText = false;
            pcall(function()
                canDrawText = type(imgui.GetWindowDrawList().AddText) == 'function';
            end);
            local label = (canDrawText and '' or ('            ' .. displayName))
                .. '##gm_set_item_' .. i;
            if imgui.Button(label, { rowWidth, 49 }) then
                state.selectedItem = item;
            end
            gm_augment_hover(item);
            imgui.PopStyleColor(5);
            -- 0.9.16: Do NOT overlay the ornate catalog-row PNG here. Its
            -- decorative left cap collides with the equipment icon frame.
            -- The native full-width button already supplies a stable navy/gold
            -- background and border; reserve a separate inset icon column.
            pcall(function()
                local x, y = gm_vec2(imgui.GetItemRectMin());
                if not x or not y then return; end
                local dl = imgui.GetWindowDrawList();
                local iconSlot = gm_item_icon_slot(item);
                local tex = item.id and gm_item_texture(item.id) or nil;
                if not tex then tex = iconSlot and gm_png_get(iconSlot) or nil; end
                if tex then
                    local texid = tonumber(gm_png_ffi.cast('uint32_t', tex));
                    if texid then
                        -- 8 px gap from the row edge; no filigree underneath.
                        dl:AddImage(texid, { x + 13, y + 7 }, { x + 49, y + 43 });
                    end
                end
                if canDrawText then
                    dl:AddText({ x + 62, y + 16 }, 0xFFF1E8D7, displayName);
                    if active then
                        -- Small selection marker, independent of the icon.
                        dl:AddLine({x + rowWidth - 14, y + 13},
                            {x + rowWidth - 14, y + 35}, 0xFF56C9FF, 2.0);
                    end
                end
            end);
            -- A slim gap makes adjacent item cards visually independent.
            imgui.Dummy({ 1, 5 });
        end
    end
    imgui.PopStyleColor(1); -- catalog text
    imgui.EndChild();
    imgui.PopStyleColor(1);
    -- PNG texture rendering was validated with numeric IDs in 0.6.47.
    -- Diagnostic A/B test removed; catalog now uses the verified A path.

    -- Native thin panel border, no duplicate ornament
    gm_png_panel_skin();
    imgui.EndChild(); -- catalog library panel
    imgui.PopStyleColor(1); -- restore panel ChildBg
    imgui.Spacing();
    imgui.PushStyleColor(3, { 0.026, 0.067, 0.127, 1.0 }); -- midnight navy panel background
    imgui.BeginChild('gm_catalog_preview_panel', { 0, gm_effects_height }, ImGuiChildFlags_Borders, gm_fixed_panel_flags);
    -- Catalog preview is independent from set assignment and the left inspector:
    -- clicking a catalog card changes ONLY state.selectedItem, not the set.
    imgui.Spacing();
    imgui.TextColored({ 0.98, 0.78, 0.39, 1.0 }, '  CATALOG INSPECTOR');
    imgui.Separator();
    imgui.PushStyleColor(2, { 0.019, 0.050, 0.104, 1.0 });
    imgui.PushStyleColor(5, { 0.54, 0.40, 0.20, 1.0 });
    imgui.BeginChild('gm_catalog_effects', { 0, math.max(95, gm_effects_height - 53) }, ImGuiChildFlags_Borders, 0);
    if state.selectedItem then
        local item = state.selectedItem;
        imgui.TextColored({ 1.0, 0.84, 0.54, 1.0 }, item.name);
        imgui.TextColored({ 0.68, 0.76, 0.84, 1.0 }, tostring(item.container) .. '  /  Item ID ' .. tostring(item.id));
        imgui.Separator();
        local okRes, res = pcall(function() return resources:GetItemById(item.id); end);
        if okRes and res then
            local desc = gm_resource_description(res);
            if desc then
                imgui.TextWrapped(desc);
            else
                imgui.TextWrapped('No equipment effects description in client resources (showing available resource values).');
                for _, field in ipairs(detail_fields) do
                    local okVal, value = pcall(function() return res[field[2]]; end);
                    if okVal and (type(value) == 'number' or type(value) == 'string') and value ~= 0 and value ~= '' then
                        imgui.TextWrapped(field[1] .. ': ' .. tostring(value));
                    end
                end
            end
        else
            imgui.TextWrapped('No resource information available for this item.');
        end
        imgui.TextColored({ 0.56, 0.67, 0.76, 1.0 }, gm_augment_info(item));
    else
        imgui.TextWrapped('Choose an item from the Royal Catalog to inspect its effects here.');
    end
    imgui.EndChild();
    imgui.PopStyleColor(2);
    -- Native thin panel border, no duplicate ornament
    gm_fantasy_panel_ornaments();
    gm_png_panel_skin();
    imgui.EndChild(); -- preview panel
    imgui.PopStyleColor(1); -- restore panel ChildBg
    gm_fantasy_panel_ornaments();
    imgui.EndChild(); -- right column
    imgui.PopStyleColor(2);
    end -- gm_catalog_open

end

local function draw_item_browser()
    imgui.TextColored({ 0.98, 0.78, 0.39, 1.0 }, '  EQUIPMENT LIBRARY');
    imgui.SameLine();
    imgui.TextColored({ 0.57, 0.70, 0.81, 1.0 }, ('  OWNED: %d'):format(#state.items));
    imgui.SameLine();
    if imgui.Button('RESCAN##equipment_browser') then scan_inventory(); end

    imgui.PushItemWidth(-1);
    imgui.InputText('##gm_search', state.search, state.searchSize);
    imgui.PopItemWidth();
    imgui.Spacing();

    -- Same native navy/gold item-card treatment as the Setmaker catalog.
    -- Use a taller browser list, leaving room for the item inspector below.
    local availableHeight = select(2, gm_vec2(imgui.GetContentRegionAvail())) or 500;
    local listHeight = math.max(190, availableHeight - 195);
    imgui.PushStyleColor(3, { 0.018, 0.040, 0.085, 1.0 });
    imgui.BeginChild('gm_item_list', { 0, listHeight }, ImGuiChildFlags_Borders);
    imgui.PushStyleColor(0, { 0.95, 0.89, 0.74, 1.0 });
    local matches = 0;
    for i, item in ipairs(state.items) do
        local query = state.search[1]:lower();
        if (query == '' or item.name:lower():find(query, 1, true))
            and (not state.filterSlotItems[1] or slot_matches(item, state.selectedSlot)) then
            matches = matches + 1;
            local active = state.selectedItem == item;
            local avail = imgui.GetContentRegionAvail();
            local rowWidth = select(1, gm_vec2(avail));
            local windowWidth = select(1, gm_vec2(imgui.GetWindowSize()));
            rowWidth = math.max(tonumber(rowWidth) or 0, (tonumber(windowWidth) or 540) - 32);
            rowWidth = math.max(160, rowWidth - 7);
            local normal = active and { 0.25, 0.185, 0.085, 1.0 }
                or (matches % 2 == 0 and { 0.075, 0.14, 0.23, 1.0 }
                    or { 0.065, 0.125, 0.215, 1.0 });
            imgui.PushStyleColor(21, normal);
            imgui.PushStyleColor(22, { 0.12, 0.21, 0.32, 1.0 });
            imgui.PushStyleColor(23, { 0.32, 0.235, 0.11, 1.0 });
            imgui.PushStyleColor(0, { 0.97, 0.91, 0.79, 1.0 });
            imgui.PushStyleColor(5, active and { 0.95, 0.74, 0.34, 1.0 }
                or { 0.51, 0.40, 0.23, 1.0 });
            local displayName = tostring(item.name) .. '  /  ' .. tostring(item.container)
                .. '  x' .. tostring(item.count or 1);
            local canDrawText = false;
            pcall(function()
                canDrawText = type(imgui.GetWindowDrawList().AddText) == 'function';
            end);
            local label = (canDrawText and '' or ('            ' .. displayName))
                .. '##gm_browser_item_' .. i;
            if imgui.Button(label, { rowWidth, 49 }) then
                state.selectedItem = item;
            end
            gm_augment_hover(item);
            imgui.PopStyleColor(5);
            pcall(function()
                local x, y = gm_vec2(imgui.GetItemRectMin());
                if not x or not y then return; end
                local dl = imgui.GetWindowDrawList();
                local iconSlot = gm_item_icon_slot(item);
                local tex = item.id and gm_item_texture(item.id) or nil;
                if not tex then tex = iconSlot and gm_png_get(iconSlot) or nil; end
                if tex then
                    local texid = tonumber(gm_png_ffi.cast('uint32_t', tex));
                    if texid then
                        dl:AddImage(texid, { x + 13, y + 7 }, { x + 49, y + 43 });
                    end
                end
                if canDrawText then
                    dl:AddText({ x + 62, y + 16 }, 0xFFF1E8D7, displayName);
                    if active then
                        dl:AddLine({ x + rowWidth - 14, y + 13 },
                            { x + rowWidth - 14, y + 35 }, 0xFF56C9FF, 2.0);
                    end
                end
            end);
            imgui.Dummy({ 1, 5 });
        end
    end
    imgui.PopStyleColor(1);
    imgui.EndChild();
    imgui.PopStyleColor(1);

    imgui.Spacing();
    imgui.TextColored({ 0.98, 0.78, 0.39, 1.0 }, '  ITEM INSPECTOR');
    imgui.PushStyleColor(3, { 0.026, 0.067, 0.127, 1.0 });
    imgui.BeginChild('gm_browser_inspector', { 0, 0 }, ImGuiChildFlags_Borders);
    if state.selectedItem == nil then
        imgui.TextColored({ 0.68, 0.76, 0.84, 1.0 }, 'Select an item to view its properties.');
    else
        local item = state.selectedItem;
        imgui.TextColored({ 1.0, 0.84, 0.54, 1.0 }, item.name);
        imgui.TextColored({ 0.68, 0.76, 0.84, 1.0 }, tostring(item.container) .. '  /  Item ID ' .. tostring(item.id));
        imgui.Separator();
        local okRes, res = pcall(function() return resources:GetItemById(item.id); end);
        if okRes and res then
            local desc = gm_resource_description(res);
            if desc then
                imgui.TextWrapped(desc);
            else
                for _, field in ipairs(detail_fields) do
                    local okVal, value = pcall(function() return res[field[2]]; end);
                    if okVal and (type(value) == 'number' or type(value) == 'string')
                        and value ~= 0 and value ~= '' then
                        imgui.TextWrapped(field[1] .. ': ' .. tostring(value));
                    end
                end
            end
        else
            imgui.TextWrapped('No resource information available for this item.');
        end
        imgui.TextColored({ 0.56, 0.67, 0.76, 1.0 }, gm_augment_info(item));
    end
    imgui.EndChild();
    imgui.PopStyleColor(1);
end

ashita.events.register('load', 'gearmaster_load', function()
    gm_character = gm_detect_character();
    if gm_character then load_sets(); load_overlay_settings(); end
    state.inventoryRescanPending = gm_character ~= nil;
    state.items = {};
end);

ashita.events.register('command', 'gearmaster_command', function(e)
    local args = e.command:args();
    if (#args == 0 or args[1]:lower() ~= '/gm') then return; end
    e.blocked = true;
    local sub = args[2] and args[2]:lower() or '';
    if sub == 'overlay' then
        state.overlayVisible = not state.overlayVisible;
        if save_overlay_settings() then
            state.status = 'TP overlay ' .. (state.overlayVisible and 'on' or 'off');
        end
        return;
    end
    if sub == 'tp' then
        local action = args[3] and args[3]:lower() or 'list';
        local job = current_job();
        local options = tp_options(job);
        if action == 'list' then
            state.status = 'TP variants (' .. job .. '): ' .. table.concat(options, ', ');
        elseif action == 'next' then
            if #options == 0 then state.status = 'No TP variants configured.'; return; end
            local current = default_set_name(job, 'Engaged');
            local index = 0;
            for i, name in ipairs(options) do if name == current then index = i; break; end end
            select_tp(options[(index % #options) + 1]);
        else
            local name = table.concat(args, ' ', 3);
            select_tp(name);
        end
        return;
    end
    if state.visible and not gm_request_editor_exit('hide') then return; end
    state.visible = not state.visible;
    update_menu_cursor(state.visible);
    if state.visible and gm_character and state.dataLoaded then pcall(scan_inventory); end
end);

local gm_missing_character_frames = 0;
ashita.events.register('d3d_present', 'gearmaster_present', function()
    local detected = gm_detect_character();
    if detected == nil and gm_character ~= nil then
        gm_missing_character_frames = gm_missing_character_frames + 1;
        -- Brief entity/party API gaps must not discard unsaved editor work.
        -- Sensitive actions are independently blocked by gm_has_live_character().
        if gm_missing_character_frames < 120 then detected = gm_character; end
    else
        gm_missing_character_frames = 0;
    end
    if detected ~= gm_character then
        -- Stop automatic actions before switching profile; never save old state
        -- into a new character's files. Re-enable Auto Equip manually.
        state.autoEquip = false;
        gm_character = detected;
        state.sets, state.actions, state.defaults, state.buffRules = {}, {}, {}, {};
        state.dataLoaded, state.saveBlocked = false, false;
        state.selectedSet, state.selectedItem = 'TP', nil;
        -- Invalidate every editor draft and pending UI action before loading a new profile.
        state.libraryDraft, state.libraryDraftName, state.libraryDraftCharacter = nil, nil, nil;
        state.libraryEditSlot, state.libraryPendingExit, state.libraryPendingSwitch = nil, nil, nil;
        state.libraryShowUnsaved, state.librarySearch = false, { '' };
        state.items, state.lastScan, state.inventoryRescanPending = {}, 0, (detected ~= nil);
        state.newSetName, state.search, state.actionName = { '' }, { '' }, { '' };
        state.actionLookup, state.buffLookup, state.buffIdInput = { '' }, { '' }, { '0' };
        state.actionSet, state.buffRuleSet, state.buffRuleJob = '', '', 'Any';
        state.spellPrecastSet, state.spellMidcastSet, state.tpCandidate = '', '', '';
        state.overlayEdit, state.overlayEditStarting = false, false;
        gm_action_page, gm_action_return_to_rules = 'overview', false;
        gm_library_selected, gm_library_confirm = '', '';
        state.pendingAction, state.pendingRestore, state.pendingDelete = nil, nil, nil;
        state.lastDefault, state.lastCombat, state.lastJob = nil, nil, nil;
        state.legacyImportDone = false;
        state.selectedSlot, state.selectedCategory, state.selectedJob = 'Main', 'TP', 'Any';
        state.buffStateKey, state.buffDiagnostic, state.lastBuffCheck = '', 'Not checked', 0;
        state.lastDefaultEquip, state.returnStatus, state.lastAction = 0, 'No action pending', 'None';
        state.overlaySettings = { x = 24, y = 180, size = 1.0, color = { 0.90, 0.74, 0.46, 1.0 } };
        state.overlayVisible, state.equipmentIconMode = true, 'FFXI item icons';
        if gm_character then
            load_sets();
            load_overlay_settings();
            if state.dataLoaded then state.status = 'Character profile: ' .. gm_character .. ' (Auto Equip OFF)'; end
        else
            state.status = 'Waiting for character login (Auto Equip OFF).';
        end
    end
    if state.inventoryRescanPending and state.dataLoaded then
        -- Wait for the player job and inventory manager to become available.
        local ready = false;
        pcall(function()
            local player = AshitaCore:GetMemoryManager():GetPlayer();
            ready = player ~= nil and type(player:GetMainJob()) == 'number' and player:GetMainJob() > 0;
        end);
        if ready then
            local ok = pcall(scan_inventory);
            if ok then state.inventoryRescanPending = false; end
        end
    end
    if state.dataLoaded then tick_defaults(); end
    update_menu_cursor(state.visible);
    if state.overlayVisible then
        local job = current_job();
        local combat = combat_state() or 'Unknown';
        local tp = default_set_name(job, 'Engaged') or '(none)';
        local shown = combat == 'Engaged' and tp or (default_set_name(job, 'Idle') or '(none)');
        local o = state.overlaySettings;
        if not state.overlayEdit then
            pcall(function() imgui.SetNextWindowPos({ o.x, o.y }, ImGuiCond_Always); end);
        elseif state.overlayEditStarting then
            -- FirstUseEver is unreliable with NoSavedSettings; set once explicitly.
            pcall(function() imgui.SetNextWindowPos({ o.x, o.y }, ImGuiCond_Always); end);
            state.overlayEditStarting = false;
        end
        local overlayFlags = bit.bor(
            ImGuiWindowFlags_NoTitleBar,
            ImGuiWindowFlags_NoResize,
            ImGuiWindowFlags_NoScrollbar,
            ImGuiWindowFlags_NoCollapse,
            ImGuiWindowFlags_NoSavedSettings,
            ImGuiWindowFlags_AlwaysAutoResize
        );
        if not state.overlayEdit then
            overlayFlags = bit.bor(overlayFlags, ImGuiWindowFlags_NoMove,
                ImGuiWindowFlags_NoBackground, ImGuiWindowFlags_NoInputs);
        end
        local colorPushed = pcall(function() imgui.PushStyleColor(ImGuiCol_Text, o.color); end);
        if imgui.Begin('##GearMasterTextOverlay', nil, overlayFlags) then
            pcall(function() imgui.SetWindowFontScale(o.size); end);
            imgui.Text('GearMaster  [' .. job .. ']  ' .. combat .. '  |  ' .. shown);
            if state.overlayEdit then
                imgui.Text('Drag here to move overlay');
                -- Ashita bindings may return either a vec2/table or two numbers.
                local ok, pos, y = pcall(function() return imgui.GetWindowPos(); end);
                if ok then
                    local x;
                    if type(pos) == 'number' then
                        x = pos;
                    elseif pos ~= nil then
                        pcall(function() x = pos.x or pos[1]; end);
                        pcall(function() y = pos.y or pos[2]; end);
                    end
                    if type(x) == 'number' and type(y) == 'number' then
                        o.x = math.floor(math.max(0, x) + 0.5);
                        o.y = math.floor(math.max(0, y) + 0.5);
                    end
                end
            end
        end
        imgui.End();
        if colorPushed then pcall(function() imgui.PopStyleColor(1); end); end
    end
    if not state.visible then return; end

    -- Adaptive Royal UI: initial size only; subsequent dimensions belong to the user.
    -- A minimum size protects the four-column equipment grid and toolbar.
    pcall(function() imgui.SetNextWindowSizeConstraints({ 1250, 830 }, { 3000, 2200 }); end);
    pcall(function() imgui.SetNextWindowSize({ 1600, 1000 }, 4); end); -- ImGuiCond_FirstUseEver

    local gm_style_count = push_gm_style();
    if imgui.Begin('GearMaster - Equipment Manager', state.open, ImGuiWindowFlags_NoScrollbar + ImGuiWindowFlags_NoScrollWithMouse) then
        gm_nav();
        imgui.Spacing();
        if state.activePage == 'Equipment' then
            gm_card_header('EQUIPMENT BROWSER', 'Inventory + Wardrobes');
            draw_item_browser();
        elseif state.activePage == 'Set Maker' then
            draw_set_editor();
        elseif state.activePage == 'Action Manager' then
            gm_card_header('ACTION MANAGER', 'Automatic gear rules');
            draw_action_manager();
        elseif state.activePage == 'Options' then
            gm_card_header('OPTIONS', 'Overlay settings');
            draw_overlay_options();
            imgui.Spacing();
            gm_card_header('EQUIPMENT ICONS', 'Set Maker equipment slot appearance');
            imgui.TextWrapped('Choose which icon style to show in the 16 equipment slots.');
            if imgui.BeginCombo('Icon style##equipment', state.equipmentIconMode) then
                for _, mode in ipairs({ 'Slot symbols', 'FFXI item icons' }) do
                    if imgui.Selectable(mode, state.equipmentIconMode == mode) then
                        state.equipmentIconMode = mode;
                        save_overlay_settings();
                    end
                end
                imgui.EndCombo();
            end
            if state.equipmentIconMode == 'FFXI item icons' then
                imgui.TextWrapped('Original FFXI item textures are loaded by item ID. Slot symbols are used as fallback.');
            else
                imgui.TextWrapped('Custom slot icons are drawn beside each item name. Matching PNG artwork is included in assets/icons.');
            end

        elseif state.activePage == 'Backups' then
            gm_card_header('BACKUPS', 'Restore saved configurations');
            draw_backup_manager();
        elseif state.activePage == 'Saved Sets' then
            local function gm_request_set_switch(name)
                if state.selectedSet == name then return; end
                if gm_draft_dirty() then
                    state.libraryPendingSwitch = name;
                    state.libraryShowUnsaved = true;
                else
                    gm_clear_draft();
                    state.selectedSet = name;
                end
            end

            -- 0.7.08: editable saved-set inspector with explicit save/cancel.
            -- Character-specific save/load logic remains unchanged.
            local libraryTotal = 0;
            for _ in pairs(state.sets) do libraryTotal = libraryTotal + 1; end
            imgui.PushStyleColor(21, { 0.065, 0.14, 0.235, 1.0 });
            imgui.PushStyleColor(22, { 0.10, 0.19, 0.29, 1.0 });
            imgui.PushStyleColor(23, { 0.13, 0.22, 0.32, 1.0 });
            imgui.PushStyleColor(5, { 0.66, 0.49, 0.24, 1.0 });
            imgui.PushStyleColor(0, { 0.96, 0.83, 0.60, 1.0 });
            imgui.Button(('CHARACTER: %s    |    %d SAVED SETS##gm_library_identity'):format(
                (gm_character or '(waiting for login)'):upper(), libraryTotal), { 560, 39 });
            imgui.PopStyleColor(5);
            if gm_character and not state.legacyImportDone then
                local legacy = read_file(addon.path .. 'data\\sets.json');
                local decoded = legacy and validate_data(legacy);
                if decoded and not read_file(data_path()) then
                    imgui.TextWrapped('Legacy test sets found. Import ONLY on the first character. Original file stays untouched.');
                    if imgui.Button('Import legacy sets into THIS character') then
                        local oldSets, oldActions, oldDefaults, oldBuffs = state.sets, state.actions, state.defaults, state.buffRules;
                        state.sets, state.actions, state.defaults, state.buffRules = decoded.sets, decoded.actions, decoded.defaults, decoded.buffRules;
                        if save_sets() then
                            state.legacyImportDone = true;
                        else
                            state.sets, state.actions, state.defaults, state.buffRules = oldSets, oldActions, oldDefaults, oldBuffs;
                        end
                    end
                end
            end
            imgui.Spacing();
            gm_card_header('SAVED SETS', 'ROYAL JOB LIBRARY');
            imgui.Spacing();
            imgui.PushStyleColor(3, { 0.019, 0.040, 0.080, 1.0 });
            imgui.PushStyleColor(5, { 0.56, 0.41, 0.20, 1.0 });
            local libraryAvailW, libraryAvailH = gm_vec2(imgui.GetContentRegionAvail());
            libraryAvailW = tonumber(libraryAvailW) or 1350;
            libraryAvailH = tonumber(libraryAvailH) or 720;
            local libraryLeft = math.max(455, math.floor(libraryAvailW * 0.45));
            local libraryHeight = math.max(330, libraryAvailH - 75);
            imgui.BeginGroup();
            imgui.BeginChild('gm_royal_saved_sets', { libraryLeft, math.max(210, libraryHeight - 195) }, ImGuiChildFlags_Borders);
            state.royalJobOpen = state.royalJobOpen or {};
            for _, jobName in ipairs(jobs) do
                local names = {};
                for name, set in pairs(state.sets) do
                    if (set._job or 'Any') == jobName then names[#names + 1] = name; end
                end
                if #names > 0 then
                    table.sort(names, function(a, b) return a:lower() < b:lower(); end);
                    if state.royalJobOpen[jobName] == nil then
                        state.royalJobOpen[jobName] = (jobName == state.job);
                    end
                    local expanded = state.royalJobOpen[jobName];
                    local jobLabel = jobName == 'Any' and 'ANY / SHARED' or jobName;
                    local arrow = expanded and 'v' or '>';
                    imgui.PushStyleColor(0, { 0.97, 0.84, 0.61, 1.0 });
                    imgui.PushStyleColor(21, expanded and { 0.23, 0.19, 0.13, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
                    imgui.PushStyleColor(22, { 0.21, 0.23, 0.27, 1.0 });
                    imgui.PushStyleColor(23, { 0.32, 0.24, 0.13, 1.0 });
                    imgui.PushStyleColor(5, { 0.72, 0.54, 0.29, 1.0 });
                    if imgui.Button(('  %s   %s                       %d SETS##gm_job_%s'):format(
                        arrow, jobLabel, #names, jobName), { 590, 40 }) then
                        state.royalJobOpen[jobName] = not expanded;
                    end
                    imgui.PopStyleColor(5);
                    if expanded then
                        imgui.Spacing();
                        for _, name in ipairs(names) do
                            local set = state.sets[name];
                            local count = 0;
                            for _, slot in ipairs(slots) do
                                if set[slot] ~= nil then count = count + 1; end
                            end
                            local selected = state.selectedSet == name;
                            imgui.Indent(16);
                            imgui.PushStyleColor(0, { 0.98, 0.92, 0.79, 1.0 });
                            imgui.PushStyleColor(21, selected and { 0.31, 0.23, 0.11, 1.0 } or { 0.060, 0.12, 0.20, 1.0 });
                            imgui.PushStyleColor(22, { 0.16, 0.23, 0.31, 1.0 });
                            imgui.PushStyleColor(23, { 0.31, 0.23, 0.11, 1.0 });
                            imgui.PushStyleColor(5, selected and { 0.90, 0.68, 0.32, 1.0 } or { 0.35, 0.30, 0.22, 1.0 });
                            local label = ('  %s %s\n     %s  /  %d of 16 slots##gm_set_%s_%s'):format(
                                selected and '*' or ' ', name, display_category(set._category), count, jobName, name);
                            if imgui.Button(label, { 454, 60 }) then
                                if state.selectedSet ~= name then
                                    gm_request_set_switch(name);
                                end
                            end
                            imgui.PopStyleColor(5);
                            imgui.SameLine();
                            imgui.PushStyleColor(21, { 0.17, 0.13, 0.13, 1.0 });
                            imgui.PushStyleColor(22, { 0.31, 0.19, 0.16, 1.0 });
                            imgui.PushStyleColor(23, { 0.40, 0.21, 0.17, 1.0 });
                            if state.pendingDelete == name then
                                if imgui.Button(('Confirm##delete_%s'):format(name), { 78, 28 }) then
                                    if state.libraryDraftName == name and gm_draft_dirty() then
                                        state.status = 'Unsaved edits: save or cancel editing before deleting this set.';
                                        state.pendingDelete = nil;
                                    else
                                    local removed = state.sets[name];
                                    state.sets[name] = nil;
                                    if save_sets() then
                                        if state.libraryDraftName == name then gm_clear_draft(); end
                                        state.pendingDelete = nil;
                                        if state.selectedSet == name then state.selectedSet = 'TP'; end
                                        state.status = ('Set "%s" deleted and backed up.'):format(name);
                                    else
                                        state.sets[name] = removed;
                                        state.status = 'Set deletion cancelled; save failed. ' .. state.status;
                                    end
                                    end
                                end
                                if imgui.Button(('Cancel##delete_%s'):format(name), { 78, 27 }) then state.pendingDelete = nil; end
                            else
                                if imgui.Button(('Delete##delete_%s'):format(name), { 78, 60 }) then state.pendingDelete = name; end
                            end
                            imgui.PopStyleColor(3);
                            imgui.Unindent(16);
                            imgui.Spacing();
                        end
                    end
                    imgui.Spacing();
                end
            end
            imgui.EndChild();
            imgui.BeginChild('gm_royal_item_info', { libraryLeft, 185 }, ImGuiChildFlags_Borders);
            imgui.TextColored({ 0.96, 0.79, 0.49, 1.0 }, 'ITEM INFO  /  SELECTED SLOT');
            imgui.Separator();
            local infoSet = state.libraryDraft or state.sets[state.selectedSet];
            local infoSlot = state.libraryEditSlot;
            local infoEntry = infoSet and infoSlot and infoSet[infoSlot];
            if infoSlot then
                imgui.TextColored({ 0.91, 0.81, 0.62, 1.0 }, infoSlot:upper());
                if infoEntry then
                    imgui.TextWrapped(tostring(infoEntry.name or item_name(infoEntry.id) or 'Unknown item'));
                    if infoEntry.container then imgui.Text('Location: ' .. tostring(infoEntry.container)); end
                    local okInfo, resourceInfo = pcall(function() return resources:GetItemById(infoEntry.id); end);
                    if okInfo and resourceInfo then
                        local description = gm_resource_description(resourceInfo);
                        if description then imgui.TextWrapped(description); end
                    end
                else imgui.Text('[Empty slot]'); end
            else
                imgui.TextWrapped('Select a slot in the Royal Set Editor to see its full item name and equipment details.');
            end
            imgui.EndChild();
            imgui.EndGroup();
            imgui.SameLine();
            imgui.BeginChild('gm_royal_set_details', { 0, libraryHeight }, ImGuiChildFlags_Borders);
            imgui.TextColored({ 0.96, 0.79, 0.49, 1.0 }, 'SET DETAILS  /  ROYAL SET EDITOR');
            imgui.Separator();
            local preview = state.sets[state.selectedSet];
            if preview then
                -- Draft is an isolated copy. Never touch the live set until SAVE.
                if state.libraryDraft and state.libraryDraftName ~= state.selectedSet then
                    state.libraryDraft = nil;
                    state.libraryDraftName = nil;
                    state.libraryEditSlot = nil;
                    state.librarySearch = { '' };
                end
                local editing = state.libraryDraft ~= nil;
                local shown = editing and state.libraryDraft or preview;
                imgui.TextColored({ 0.98, 0.91, 0.75, 1.0 }, state.selectedSet);
                imgui.SameLine();
                imgui.TextColored({ 0.70, 0.76, 0.85, 1.0 },
                    (' / %s / %s'):format(preview._job or 'Any', display_category(preview._category)));
                if not editing then
                    if imgui.Button('EDIT SET##gm_begin_edit', { 125, 29 }) then
                        local draft = {};
                        for k, v in pairs(preview) do
                            if type(v) == 'table' then
                                local itemCopy = {};
                                for ik, iv in pairs(v) do itemCopy[ik] = iv; end
                                draft[k] = itemCopy;
                            else draft[k] = v; end
                        end
                        state.libraryDraft = draft;
                        state.libraryDraftName = state.selectedSet;
                        state.libraryDraftCharacter = gm_character;
                        state.libraryEditSlot = nil;
                        state.librarySearch = { '' };
                    end
                else
                    imgui.PushStyleColor(21, { 0.29, 0.21, 0.10, 1.0 });
                    if imgui.Button('SAVE CHANGES##gm_editor_save', { 145, 30 }) then
                        gm_commit_draft();
                    end
                    imgui.PopStyleColor(1);
                    imgui.SameLine();
                    if imgui.Button('CANCEL##gm_editor_cancel', { 100, 30 }) then
                        if gm_draft_dirty() then
                            state.libraryPendingSwitch = nil;
                            state.libraryShowUnsaved = true;
                        else gm_clear_draft(); end
                    end
                end
                imgui.Spacing();
                -- Same 4x4 visual order as the Set Maker, including empty slots.
                local previewWidth = 145;
                pcall(function()
                    local avail = imgui.GetContentRegionAvail();
                    local w = type(avail) == 'table' and (avail.x or avail[1]) or avail;
                    if type(w) == 'number' and w > 0 then
                        previewWidth = math.max(115, math.floor((w - 30) / 4));
                    end
                end);
                for _, row in ipairs(slot_grid) do
                    for col, slot in ipairs(row) do
                        local entry = shown[slot];
                        local value = entry and (entry.name or (entry.id and item_name(entry.id))) or '[Empty]';
                        value = tostring(value or '[Empty]');
                        local maxChars = math.max(15, math.floor((previewWidth - 36) / 7));
                        local itemLine1, itemLine2 = value, '';
                        if #value > maxChars then
                            local split = value:sub(1, maxChars):match('^.*()%s');
                            split = split or maxChars;
                            itemLine1 = value:sub(1, split):gsub('%s+$', '');
                            itemLine2 = value:sub(split + 1):gsub('^%s+', '');
                            if #itemLine2 > maxChars then itemLine2 = itemLine2:sub(1, maxChars - 2) .. '..'; end
                        end
                        local active = editing and state.libraryEditSlot == slot;
                        imgui.PushStyleColor(21, active and { 0.31, 0.23, 0.11, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
                        imgui.PushStyleColor(5, active and { 0.94, 0.72, 0.33, 1.0 } or { 0.51, 0.40, 0.23, 1.0 });
                        if imgui.Button(('     %s\n     %s\n     %s##gm_preview_%s'):format(slot:upper(), itemLine1, itemLine2, slot), { previewWidth, 76 }) then
                            state.libraryEditSlot = slot;
                            state.librarySearch = { '' };
                        end
                        imgui.PopStyleColor(2);
                        -- Icon inside the tile, clear of the indented label.
                        pcall(function()
                            local tex = entry and entry.id and gm_item_texture(entry.id) or nil;
                            if not tex then tex = gm_png_get(slot); end
                            if tex then
                                local id = tonumber(gm_png_ffi.cast('uint32_t', tex));
                                local x, y = gm_vec2(imgui.GetItemRectMin());
                                if id and x and y then
                                    imgui.GetWindowDrawList():AddImage(id, { x + 7, y + 22 }, { x + 39, y + 54 });
                                end
                            end
                        end);
                        if col < 4 then imgui.SameLine(); end
                    end
                end
                imgui.Spacing();
                imgui.Separator();
                imgui.TextColored({ 0.96, 0.79, 0.49, 1.0 }, 'ITEM SEARCH  /  REPLACE');
                -- v0.9.35: Grow the editor search panel into the remaining space.
                -- Read the available height at this point, after the equipment grid.
                local gm_search_avail_h = select(2, gm_vec2(imgui.GetContentRegionAvail()));
                gm_search_avail_h = tonumber(gm_search_avail_h) or 185;
                local gm_search_panel_h = math.max(185, gm_search_avail_h - 8);
                imgui.BeginChild('gm_editor_search_panel', { 0, gm_search_panel_h }, ImGuiChildFlags_Borders);
                if editing then
                    if state.libraryEditSlot then
                        local slot = state.libraryEditSlot;
                        imgui.TextColored({ 0.96, 0.79, 0.49, 1.0 }, 'REPLACE ITEM  /  ' .. slot:upper());
                        if imgui.Button('CLEAR SLOT##gm_editor_clear', { 130, 28 }) then
                            state.libraryDraft[slot] = nil;
                        end
                        imgui.SameLine();
                        if imgui.Button('RESCAN##gm_editor_rescan', { 95, 28 }) then scan_inventory(); end
                        imgui.PushItemWidth(-1);
                        imgui.InputText('Search inventory##gm_editor_search', state.librarySearch, 128);
                        imgui.PopItemWidth();
                        -- Leave space for the draft notice below the scrolling list.
                        local gm_matches_avail_h = select(2, gm_vec2(imgui.GetContentRegionAvail()));
                        gm_matches_avail_h = tonumber(gm_matches_avail_h) or 130;
                        local gm_matches_h = math.max(100, gm_matches_avail_h - 35);
                        imgui.BeginChild('gm_editor_matches', { 0, gm_matches_h }, ImGuiChildFlags_Borders);
                        local query = (state.librarySearch[1] or ''):lower();
                        local shownCount = 0;
                        for i, item in ipairs(state.items) do
                            if slot_matches(item, slot) and (query == '' or item.name:lower():find(query, 1, true)) then
                                shownCount = shownCount + 1;
                                if imgui.Selectable(('%s  [%s]##gm_edit_item_%d'):format(item.name, item.container, i), false) then
                                    state.libraryDraft[slot] = {
                                        id = item.id, name = item.name, container = item.container,
                                        containerId = item.containerId, index = item.index,
                                    };
                                    state.status = 'Draft updated: ' .. slot .. ' -> ' .. item.name .. '. Save to persist.';
                                end
                            end
                        end
                        if shownCount == 0 then imgui.Text('No compatible items found.'); end
                        imgui.EndChild();
                    else
                        imgui.TextColored({ 0.70, 0.76, 0.85, 1.0 }, 'Click a slot to replace or clear its item.');
                    end
                    imgui.TextColored({ 0.87, 0.74, 0.50, 1.0 }, 'Draft only - no items will be equipped.');
                else
                    imgui.TextColored({ 0.70, 0.76, 0.85, 1.0 }, 'Select EDIT SET to change saved equipment.');
                end
                imgui.EndChild();
            else
                imgui.TextWrapped('Select a saved set on the left to inspect all 16 equipment slots.');
            end
            imgui.EndChild();
            imgui.PopStyleColor(2);
            imgui.Spacing();
            imgui.PushStyleColor(21, { 0.29, 0.21, 0.10, 1.0 });
            imgui.PushStyleColor(22, { 0.43, 0.32, 0.15, 1.0 });
            imgui.PushStyleColor(23, { 0.52, 0.37, 0.17, 1.0 });
            imgui.PushStyleColor(0, { 0.99, 0.91, 0.74, 1.0 });
            if imgui.Button('SAVE ALL SETS##gm_royal_save', { 185, 35 }) then
                if gm_draft_dirty() then
                    state.status = 'UNSAVED EDITOR DRAFT: use SAVE CHANGES in the editor first. Save All cancelled.';
                    state.libraryShowUnsaved = true;
                else
                    gm_save_or_warn();
                end
            end
            imgui.PopStyleColor(4);
        end
        -- Shared modal stays alive even when navigation or /gm requests an exit.
        if state.libraryShowUnsaved then
            imgui.OpenPopup('UNSAVED CHANGES##gm_library_confirm');
            state.libraryShowUnsaved = false;
        end
        if imgui.BeginPopupModal('UNSAVED CHANGES##gm_library_confirm', nil, ImGuiWindowFlags_AlwaysAutoResize) then
            imgui.TextColored({ 0.96, 0.79, 0.49, 1.0 }, 'UNSAVED CHANGES');
            imgui.Separator();
            imgui.TextWrapped('Changes in ' .. tostring(state.libraryDraftName or 'this set') .. ' have not been saved.');
            imgui.TextWrapped('Save or discard before continuing?');
            if imgui.Button('SAVE & CONTINUE##gm_confirm_save', { 180, 34 }) then
                if gm_commit_draft() then
                    if state.libraryPendingSwitch then state.selectedSet = state.libraryPendingSwitch; end
                    state.libraryPendingSwitch = nil;
                    gm_finish_editor_exit();
                    imgui.CloseCurrentPopup();
                end
            end
            imgui.SameLine();
            if imgui.Button('DISCARD##gm_confirm_discard', { 120, 34 }) then
                gm_clear_draft();
                if state.libraryPendingSwitch then state.selectedSet = state.libraryPendingSwitch; end
                state.libraryPendingSwitch = nil;
                gm_finish_editor_exit();
                imgui.CloseCurrentPopup();
            end
            if imgui.Button('KEEP EDITING##gm_confirm_cancel', { 180, 30 }) then
                state.libraryPendingSwitch = nil;
                state.libraryPendingExit = nil;
                imgui.CloseCurrentPopup();
            end
            imgui.EndPopup();
        end
        imgui.Separator();
        imgui.Text(state.status);
        imgui.SameLine();
        if imgui.Button('Close') and gm_request_editor_exit('hide') then
            state.visible = false; update_menu_cursor(false);
        end
        pcall(function()
            local x,y=gm_vec2(imgui.GetWindowPos());
            local w,h=gm_vec2(imgui.GetWindowSize());
            if x and y and w and h then
                gm_royal_v3_frame('window_frame',x+2,y+24,x+w-2,y+h-2);
            end
        end);
        gm_fantasy_header_decoration();
    end
    imgui.End();
    if gm_style_count > 0 then imgui.PopStyleColor(gm_style_count); end
end);

ashita.events.register('unload', 'gearmaster_unload', function()
    update_menu_cursor(false);
    -- Edits save immediately; do not overwrite user data just because addon unloads.
end);
