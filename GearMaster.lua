addon.name    = 'GearMaster';
addon.author  = 'Holyfreaky';
addon.version = '2.0.4';
addon.desc    = 'Gear sets and automatic gear swaps for Ashita v4 - no Lua required.';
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
                    -- v2.0.4: write a sibling first and only publish it when it is complete.
                    local part = new .. '.migrating';
                    local out = io.open(part, 'wb');
                    if not out then state.status = 'Migration failed: cannot write character profile.'; return false; end
                    local wrote, closed = out:write(content), nil;
                    closed = out:close();
                    local check = io.open(part, 'rb');
                    local confirmed = check and check:read('*a');
                    if check then check:close(); end
                    if not wrote or not closed or confirmed ~= content or not os.rename(part, new) then
                        os.remove(part);
                        state.status = 'Migration verification failed; original files retained (will retry).';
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
    local raw = f:read(65537); f:close();
    if not raw or #raw > 65536 then return; end
    -- v2.0.3: overlay.json is flat; refuse deep nesting before the decoder sees it.
    local depth = 0;
    for c in raw:gmatch('[%[%]{}]') do
        depth = depth + ((c == '{' or c == '[') and 1 or -1);
        if depth > 4 or depth < 0 then return; end
    end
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
    -- v1.6.0: timing options are remembered per character.
    if type(settings.precision) == 'boolean' then state.precision = settings.precision; end
    if type(settings.autoOrder) == 'boolean' then state.autoOrder = settings.autoOrder; end
    if type(settings.midLead) == 'number' and settings.midLead == settings.midLead then
        state.midLead = math.max(0.3, math.min(2.5, settings.midLead));
    end
    if settings.equipBatch == true or settings.equipBatch == false or settings.equipBatch == 'all' then
        state.equipBatch = settings.equipBatch;
    end
end

function state.sid()
    local ok, id = pcall(function() return AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0); end);
    if ok and type(id) == 'number' and id > 0 then return id; end
    return nil;
end

local function save_overlay_settings()
    local settings = state.overlaySettings;
    local ok, payload = pcall(json.encode, {
        x = settings.x, y = settings.y, size = settings.size,
        color = settings.color, visible = state.overlayVisible,
        equipmentIconMode = state.equipmentIconMode,
        precision = state.precision ~= false, equipBatch = state.equipBatch,
        autoOrder = state.autoOrder ~= false, midLead = state.midLead or 0.8,
    });
    if not ok or type(payload) ~= 'string' then
        state.status = 'Could not encode overlay settings.'; return false;
    end
    local path = overlay_settings_path();
    if not path then state.status = 'Character not identified; overlay save blocked.'; return false; end
    -- v2.0.4: never write into the folder of a character that is no longer logged in.
    if gm_detect_character() ~= gm_character
        or (state.charServerId and state.sid() and state.sid() ~= state.charServerId) then
        state.status = 'Overlay save blocked: waiting for character login.'; return false;
    end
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
    -- v2.0.4: replace in one step (the old file stays until the new one is in place).
    local okMove, moved = pcall(function()
        local ffi = require('ffi');
        pcall(ffi.cdef, 'int __stdcall MoveFileExA(const char *, const char *, unsigned long);');
        return ffi.C.MoveFileExA(tmp, path, 1) ~= 0;
    end);
    if okMove then
        if moved then state.status = 'Overlay options saved.'; return true; end
        os.remove(tmp);
        state.status = 'Could not replace overlay settings; original retained.'; return false;
    end
    if previous ~= nil then
        -- v2.0.4: no one-step replace available: keep the working file, never delete it first
        os.remove(tmp);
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
    local f, _, errno = io.open(path, 'rb');
    if not f then
        if errno == 2 then return nil; end
        return nil, 'Cannot open file';
    end
    local content, err = f:read(2097153);
    local closed = f:close();
    if err or not closed then return nil, 'Cannot read file'; end
    if not content then return ''; end
    if #content > 2097152 then return nil, 'File exceeds 2 MB'; end
    return content;
end

-- Bound recursion before the recursive JSON decoder sees untrusted data.
local function decode_profile(raw)
    if type(raw) ~= 'string' or #raw > 2097152 then return false; end
    local depth, quoted, escaped = 0, false, false;
    for i = 1, #raw do
        local c = raw:sub(i, i);
        if quoted then
            if escaped then escaped = false;
            elseif c == '\\' then escaped = true;
            elseif c == '"' then quoted = false; end
        elseif c == '"' then quoted = true;
        elseif c == '[' or c == '{' then
            depth = depth + 1;
            if depth > 12 then return false; end
        elseif c == ']' or c == '}' then
            depth = depth - 1;
            if depth < 0 then return false; end
        end
    end
    if quoted or depth ~= 0 then return false; end
    return pcall(json.decode, raw);
end

-- Publish a verified sibling file without deleting the original first.
local function publish_file(temp, path, replace)
    if not replace then return os.rename(temp, path); end
    local ok, moved = pcall(function()
        local ffi = require('ffi');
        pcall(ffi.cdef, 'int __stdcall MoveFileExA(const char *, const char *, unsigned long);');
        return ffi.C.MoveFileExA(temp, path, 1) ~= 0;
    end);
    return ok and moved;
end

-- Reserve a unique sibling so simultaneous writers never share staging files.
local function stage_file(path, content)
    local ok, temp = pcall(function()
        local ffi = require('ffi');
        pcall(ffi.cdef, 'unsigned int __stdcall GetTempFileNameA(const char *, const char *, unsigned int, char *);');
        local name = ffi.new('char[260]');
        local dir = path:match('^(.*)[/\\]');
        if not dir or #dir > 245 or ffi.C.GetTempFileNameA(dir, 'gmr', 0, name) == 0 then return nil; end
        return ffi.string(name);
    end);
    if not ok or not temp then return nil; end
    local f = io.open(temp, 'wb');
    if not f then os.remove(temp); return nil; end
    local wrote = f:write(content);
    local closed = f:close();
    if not wrote or not closed or read_file(temp) ~= content then os.remove(temp); return nil; end
    return temp;
end

local function write_file(path, content, createOnly)
    local temp = stage_file(path, content);
    if not temp then return false; end
    if publish_file(temp, path, not createOnly) then return true; end
    os.remove(temp);
    return false;
end

-- Validate persisted input before any profile state is replaced.
-- Limits are intentionally generous for legitimate character profiles.
local function gm_valid_string(value, limit)
    return type(value) == 'string' and #value <= limit;
end
local function gm_valid_int(value, min, max)
    return type(value) == 'number' and value == math.floor(value) and value >= min and value <= max;
end
local function gm_count_bounded(t, limit)
    if type(t) ~= 'table' then return false; end
    local n = 0;
    for _ in pairs(t) do n = n + 1; if n > limit then return false; end end
    return true;
end
local function gm_valid_tree(value, depth, budget)
    if depth > 12 then return false; end
    if type(value) ~= 'table' then
        return type(value) == 'nil' or type(value) == 'boolean'
            or (type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge)
            or gm_valid_string(value, 4096);
    end
    for k, v in pairs(value) do
        budget.n = budget.n + 1;
        if budget.n > 150000 or not (type(k) == 'number' or gm_valid_string(k, 128))
            or not gm_valid_tree(v, depth + 1, budget) then return false; end
    end
    return true;
end
local function validate_data(raw)
    if type(raw) ~= 'string' or raw == '' then return nil, 'Empty data'; end
    if #raw > 2097152 then return nil, 'File exceeds 2 MB'; end
    local ok, decoded = decode_profile(raw);
    if not ok or type(decoded) ~= 'table' then return nil, 'Invalid JSON'; end
    if not gm_valid_tree(decoded, 0, { n = 0 }) then
        return nil, 'Profile too large (over 150000 entries) or contains an invalid value';
    end
    local sets, actions, defaults;
    if decoded.sets ~= nil then
        sets = decoded.sets; actions = decoded.actions or {}; defaults = decoded.defaults or {};
    else
        sets = decoded; actions = {}; defaults = {};
    end
    local buffs = decoded.buffRules or {};
    -- v2.0.4: rule collections must be plain lists (1..n); anything else would load empty.
    local function is_list(t)
        if type(t) ~= 'table' then return false; end
        local n = 0;
        for _ in pairs(t) do n = n + 1; end
        for i = 1, n do if t[i] == nil then return false; end end
        return true;
    end
    if not is_list(actions) or not is_list(buffs) then return nil, 'Rule list has an unsupported layout'; end
    if not gm_count_bounded(sets, 1000) then return nil, 'more than 1000 sets (delete some sets)'; end
    if not gm_count_bounded(sets, 1000) or not gm_count_bounded(actions, 2000)
        or not gm_count_bounded(defaults, 100) or not gm_count_bounded(buffs, 2000) then
        return nil, 'Invalid data structure or too many entries';
    end
    local slots = { Main=true, Sub=true, Range=true, Ammo=true, Head=true, Neck=true,
        Ear1=true, Ear2=true, Body=true, Hands=true, Ring1=true, Ring2=true,
        Back=true, Waist=true, Legs=true, Feet=true };
    for name, set in pairs(sets) do
        if not gm_valid_string(name, 128) or type(set) ~= 'table' then return nil, 'Invalid set entry'; end
        for slot, item in pairs(set) do
            if slot == '_job' or slot == '_category' or slot == '_base' then
                if not gm_valid_string(item, 128) then return nil, 'Invalid set metadata'; end
            elseif not slots[slot] or type(item) ~= 'table' then
                return nil, 'Invalid equipment slot';
            else
                if not gm_valid_int(item.id, 1, 65535) then return nil, 'Invalid item ID'; end
                if item.index ~= nil and not gm_valid_int(item.index, 0, 255) then return nil, 'Invalid item index'; end
                if item.containerId ~= nil and not gm_valid_int(item.containerId, 0, 255) then return nil, 'Invalid container ID'; end
                if item.name ~= nil and not gm_valid_string(item.name, 256) then return nil, 'Invalid item name'; end
                if item.container ~= nil and not gm_valid_string(item.container, 128) then return nil, 'Invalid container name'; end
                if item.extraHex ~= nil then
                    -- v2.0.4: spaces between bytes (older array builds) are accepted.
                    local hx = gm_valid_string(item.extraHex, 384) and item.extraHex:gsub('%s+', '') or nil;
                    if not hx or #hx > 256 or #hx % 2 ~= 0 or hx:find('[^%x]') then
                        return nil, 'Invalid augment hex';
                    end
                end
            end
        end
    end
    for _, rule in pairs(actions) do
        if type(rule) ~= 'table' or not gm_valid_string(rule.actionType, 64)
            or not gm_valid_string(rule.name, 256) or not gm_valid_string(rule.set, 128)
            or (rule.enabled ~= nil and type(rule.enabled) ~= 'boolean')
            or (rule.job ~= nil and not gm_valid_string(rule.job, 32))
            or (rule.phase ~= nil and not gm_valid_string(rule.phase, 32))
            or (rule.scope ~= nil and not gm_valid_string(rule.scope, 32)) then
            return nil, 'Invalid action rule';
        end
    end
    for _, rule in pairs(buffs) do
        if type(rule) ~= 'table' or not gm_valid_int(rule.buffId, 1, 65535)
            or not gm_valid_string(rule.set, 128)
            or (rule.enabled ~= nil and type(rule.enabled) ~= 'boolean')
            or (rule.job ~= nil and not gm_valid_string(rule.job, 32))
            or (rule.priority ~= nil and (type(rule.priority) ~= 'number' or rule.priority ~= rule.priority)) then
            return nil, 'Invalid buff rule';
        end
    end
    for job, cfg in pairs(defaults) do
        if not gm_valid_string(job, 32) or type(cfg) ~= 'table' then return nil, 'Invalid defaults'; end
        for _, key in ipairs({ 'Idle', 'Engaged', 'Resting' }) do
            if cfg[key] ~= nil and not gm_valid_string(cfg[key], 128) then return nil, 'Invalid default set'; end
        end
        if cfg.TPVariants ~= nil and (type(cfg.TPVariants) ~= 'table' or not is_list(cfg.TPVariants)) then return nil, 'Invalid TP variants'; end
        for _, key in ipairs({ 'PetIdle', 'PetEngaged' }) do
            if cfg[key] ~= nil and not gm_valid_string(cfg[key], 128) then return nil, 'Invalid pet default set'; end
        end
        if cfg.PetIdleBy ~= nil then
            if type(cfg.PetIdleBy) ~= 'table' or not gm_count_bounded(cfg.PetIdleBy, 40) then return nil, 'Invalid pet idle sets'; end
            for k, v in pairs(cfg.PetIdleBy) do
                if not gm_valid_string(k, 64) or not gm_valid_string(v, 128) then return nil, 'Invalid pet idle set'; end
            end
        end
        if cfg.Modes ~= nil then
            if type(cfg.Modes) ~= 'table' or not gm_count_bounded(cfg.Modes, 20) then return nil, 'Invalid modes'; end
            for _, m in pairs(cfg.Modes) do
                if type(m) ~= 'table' or not gm_valid_string(m.name, 24) or not m.name:match('^[%w_%-]+$')
                    or type(m.values) ~= 'table' or #m.values < 1 or not gm_count_bounded(m.values, 12) then
                    return nil, 'Invalid mode';
                end
                for _, v in pairs(m.values) do
                    if not gm_valid_string(v, 32) then return nil, 'Invalid mode value'; end
                end
            end
        end
        if cfg.Situations ~= nil then
            if type(cfg.Situations) ~= 'table' or not gm_count_bounded(cfg.Situations, 300) or not is_list(cfg.Situations) then
                return nil, 'Invalid situations';
            end
            for _, r in pairs(cfg.Situations) do
                if type(r) ~= 'table' or not gm_valid_string(r.trigger, 32) or not gm_valid_string(r.set, 128)
                    or (r.name ~= nil and not gm_valid_string(r.name, 128))
                    or (r.enabled ~= nil and type(r.enabled) ~= 'boolean')
                    or (r.priority ~= nil and (type(r.priority) ~= 'number' or r.priority ~= r.priority))
                    or (r.cond ~= nil and type(r.cond) ~= 'table') then
                    return nil, 'Invalid situation rule';
                end
                if r.cond then
                    for k, v in pairs(r.cond) do
                        if type(k) ~= 'string' or not ((type(v) == 'string' and #v <= 64) or (type(v) == 'number' and v == v)) then
                            return nil, 'Invalid situation condition';
                        end
                    end
                end
            end
        end
    end
    return { sets = sets, actions = actions, defaults = defaults, buffRules = buffs };
end

local function count_sets(sets)
    local n = 0;
    for _ in pairs(sets) do n = n + 1; end
    return n;
end

-- Make a verified backup BEFORE committing the new profile. Windows rename
-- does not overwrite existing archives. Never discard damaged generations.
-- v2.0.3: "Ability" and "Job Ability" are the same kind of rule. Old profiles may hold
-- both for one action; they are merged here (the later rule wins, as it did in matching).
function state.normalizeActions(list)
    if type(list) ~= 'table' then return {}; end
    local out, seen = {}, {};
    for i = #list, 1, -1 do
        local r = list[i];
        if type(r) == 'table' then
            if r.actionType == 'Ability' then r.actionType = 'Job Ability'; end
            local key = table.concat({ tostring(r.actionType), tostring(r.name):lower(), tostring(r.job or 'Any'),
                tostring(r.phase or ''), tostring(r.scope or '') }, '|');
            if not seen[key] then seen[key] = true; table.insert(out, 1, r); end
        end
    end
    return out;
end

-- v2.0.4: one place that puts a validated profile into memory (load, restore, import).
-- Every open editor draft and pending confirmation is dropped: it belonged to the old data.
function state.applyProfile(decoded)
    state.sets = decoded.sets;
    state.actions = state.normalizeActions(decoded.actions);
    state.defaults = decoded.defaults;
    state.buffRules = decoded.buffRules or {};
    -- v2.0.4: modes stored under names (not as a list) are turned into a list.
    for _, cfg in pairs(state.defaults or {}) do
        if type(cfg) == 'table' and type(cfg.Modes) == 'table' and #cfg.Modes == 0 and next(cfg.Modes) ~= nil then
            local list, keys = {}, {};
            for k in pairs(cfg.Modes) do keys[#keys + 1] = tostring(k); end
            table.sort(keys);
            for _, k in ipairs(keys) do
                local m = cfg.Modes[k];
                if type(m) == 'table' then m.name = m.name or k; list[#list + 1] = m; end
            end
            cfg.Modes = list;
        end
    end
    -- v2.0.4: every editor form belongs to the old data; start them empty.
    if type(state.actionName) == 'table' then state.actionName[1] = ''; end
    state.spellPrecastSet, state.spellMidcastSet, state.spellInterim, state.actionSet = '', '', '', '';
    state.petEdit, state.petForm, state.tpCandidate = nil, nil, '';
    state.libraryDraft, state.libraryDraftName, state.libraryEditSlot = nil, nil, nil;
    state.pendingRestore, state.pendingDelete = nil, nil;
    state.dataRev = (state.dataRev or 0) + 1;
    state.setsRev = (state.setsRev or 0) + 1;
    state.sitForm, state.sitConfirmDelete, state.riForm = nil, nil, nil;
    state.editOrigin, state.buffEditOrigin, state.modeConfirm = nil, nil, nil;
end

local function rotate_backups(path)
    local current = read_file(path);
    if not current or not validate_data(current) then return false; end
    local files, history = {}, {};
    for i = 1, 5 do
        local file = path .. (i == 1 and '.bak' or '.bak' .. i);
        files[i] = file;
        local data, err = read_file(file);
        if err then return false; end
        if data then
            if validate_data(data) then
                -- v2.0.3: a failed earlier rotation can leave two identical neighbours;
                -- count them once so repeated failures never push older versions out.
                if history[#history] ~= data then history[#history + 1] = data; end
            else
                local moved = false;
                for n = 1, 100 do
                    if os.rename(file, file .. '.invalid.' .. n) then moved = true; break; end
                end
                if not moved then return false; end
                state.backupNotice = 'Damaged backup preserved as .invalid.N in the character folder.';
            end
        end
    end
    -- A failed final replacement can leave a complete backup. Retry without
    -- aging the history a second time.
    if history[1] ~= current then table.insert(history, 1, current); end
    -- v2.0.4: the generation that falls out of the history is kept as .bak.outgoing
    -- until the new profile is committed, so a failure halfway never loses it.
    if #history > 5 then
        local out = path .. '.bak.outgoing';
        local had, oerr = read_file(out);
        if oerr then return false; end
        if had == nil then
            if not write_file(out, history[6], true) then return false; end
        elseif had ~= history[6] then
            -- an earlier failed save already parked another generation: keep both
            local parked = false;
            for n = 2, 9 do
                local alt = out .. n;
                local cur = read_file(alt);
                if cur == history[6] then parked = true; break; end
                if cur == nil then
                    if not write_file(alt, history[6], true) then return false; end
                    parked = true; break;
                end
            end
            if not parked then return false; end
        end
    end
    for i = math.min(5, #history), 1, -1 do
        local before, err = read_file(files[i]);
        if err then return false; end
        if before ~= history[i] and not write_file(files[i], history[i], before == nil) then return false; end
        if read_file(files[i]) ~= history[i] then return false; end
    end
    return true;
end

local loaded_profile;
local function load_sets()
    loaded_profile = nil;
    state.backupNotice = nil;
    if not gm_character then return; end
    if not gm_prepare_profile() then state.saveBlocked = true; return; end
    local raw, problem = read_file(data_path());
    if problem then
        state.dataLoaded, state.saveBlocked = true, true;
        state.status = 'Saving blocked: sets.json - ' .. problem;
        return;
    end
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
    loaded_profile = raw;
    state.applyProfile(decoded);
    state.dataLoaded = true;
end

local function save_sets()
    if not gm_has_live_character() or gm_detect_character() ~= gm_character then
        state.status = 'Saving blocked: waiting for character login.';
        return false;
    end
    -- v2.0.4: same name, different character ID -> never write into the old folder.
    local sidNow = state.sid();
    if state.charServerId and sidNow and sidNow ~= state.charServerId then
        state.status = 'Saving blocked: character changed (waiting for the new profile).';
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
    local valid, why = nil, nil;
    if ok then valid, why = validate_data(payload); end
    if not ok or not valid then
        state.status = 'Saving blocked: ' .. (ok and tostring(why or 'profile check failed') or 'could not encode the profile') .. '.';
        return false;
    end
    local previous, problem = read_file(path);
    if problem or previous ~= loaded_profile or (previous and not validate_data(previous)) then
        state.saveBlocked = true;
        state.status = 'Saving blocked: on-disk sets.json changed or is corrupt.';
        return false;
    end
    -- Stage and verify new data BEFORE touching backup history.
    local temp = stage_file(path, payload);
    if not temp then
        state.status = 'Temporary file verification failed; save cancelled.';
        return false;
    end
    -- Old .bak.pending files remain available for explicit recovery.
    -- No new save depends on that filename.
    if previous ~= nil and not rotate_backups(path) then
        os.remove(temp);
        state.status = 'Backup failed. Check backup files and folder permissions. Profile unchanged.';
        return false;
    end
    local check, err = read_file(path);
    if err or check ~= previous or not gm_has_live_character() or gm_detect_character() ~= gm_character then
        os.remove(temp);
        state.status = 'Save cancelled: profile or character changed.';
        return false;
    end
    if not publish_file(temp, path, previous ~= nil) then
        os.remove(temp);
        state.status = 'Save failed; original profile retained.';
        return false;
    end
    loaded_profile = payload;
    os.remove(path .. '.bak.outgoing');
    for n = 2, 9 do os.remove(path .. '.bak.outgoing' .. n); end
    state.setsRev = (state.setsRev or 0) + 1;
    state.status = 'Saved ' .. count_sets(state.sets) .. ' sets.';
    return true;
end

-- For UI actions that intentionally keep unsaved edits visible for retry.
local function gm_save_or_warn()
    if save_sets() then return true; end
    state.status = 'NOT SAVED: ' .. tostring(state.status) .. ' (edits remain in memory; retry Save sets).';
    return false;
end

-- v2.0.4: for edits that are taken back when saving fails.
function state.saveOrRevert()
    if save_sets() then return true; end
    state.status = 'NOT SAVED: ' .. tostring(state.status) .. ' Nothing was changed - try again.';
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
    local original, problem = read_file(path);
    if problem then
        state.status = 'Restore blocked: preserve the unreadable file manually first.';
        return false;
    end
    -- Never overwrite the selected emergency copy before committing it.
    if original ~= nil and suffix == '.pre-restore' then
        if not write_file(path .. '.before-emergency-restore', original) then
            state.status = 'Restore cancelled: cannot preserve current profile.';
            return false;
        end
    elseif original ~= nil then
        -- Emergency copy is not part of the rotating history.
        if not write_file(path .. '.pre-restore', original) then
            state.status = 'Restore blocked: could not save pre-restore copy.';
            return false;
        end
    end
    local temp = stage_file(path, raw);
    if not temp then
        state.status = 'Restore blocked: temporary file verification failed.';
        return false;
    end
    local check, err = read_file(path);
    if err or check ~= original or not gm_has_live_character() or gm_detect_character() ~= gm_character then
        os.remove(temp);
        state.status = 'Restore cancelled: profile or character changed.';
        return false;
    end
    if not publish_file(temp, path, original ~= nil) then
        os.remove(temp);
        state.status = 'Restore failed; current profile retained.';
        return false;
    end
    loaded_profile = raw;
    if suffix == '.bak.pending' and read_file(path) == raw and read_file(path .. suffix) == raw then
        local archived = false;
        for i = 1, 100 do
            if os.rename(path .. suffix, path .. suffix .. '.recovered.' .. i) then
                archived = true; break;
            end
        end
        if not archived then state.backupNotice = 'Restored. Old .bak.pending retained as an extra copy.'; end
    end
    state.applyProfile(decoded);
    state.libraryDraft, state.libraryDraftName, state.libraryEditSlot = nil, nil, nil;
    state.libraryPendingExit, state.libraryPendingSwitch, state.libraryShowUnsaved = nil, nil, false;
    state.pendingDelete, state.selectedItem, state.lastDefault = nil, nil, nil;
    state.saveBlocked = false;
    state.dataLoaded = true;
    state.selectedSet = 'TP';
    state.pendingDelete = nil;
    state.pendingAction = nil;
    state.lastDefault = nil;
    state.gearReport, state.timeoutNote, state.slotIntent, state.castSummary = nil, nil, nil, nil;
    state.status = 'Restored ' .. count_sets(state.sets) .. ' sets from ' .. suffix .. '.';
    return true;
end

-- v2.0.4: read + validate a profile file at most every 2 s (and again after any save).
-- Returns: file exists, validated data (or nil).
function state.peekProfile(file)
    if type(file) ~= 'string' then return false, nil; end
    local c = state.peekCache or {};
    state.peekCache = c;
    local e, now = c[file], os.clock();
    if e and now - e.t < 2 and e.rev == state.setsRev then return e.exists, e.decoded; end
    local raw = read_file(file);
    local decoded = raw and validate_data(raw) or nil;
    c[file] = { t = now, rev = state.setsRev, exists = raw ~= nil, decoded = decoded };
    return raw ~= nil, decoded;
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
        local raw, decoded = state.peekProfile(path .. suffix);
        if decoded then
            imgui.Text(('%s - %d sets'):format(suffix, count_sets(decoded.sets)));
            imgui.SameLine();
            if state.pendingRestore == suffix then
                if imgui.Button('Confirm restore##' .. suffix) then
                    -- v2.0.4: only restore the exact version that was chosen
                    if read_file(path .. suffix) == state.pendingRestoreRaw then
                        restore_backup(suffix);
                    else
                        state.status = 'That backup changed since you chose it. Nothing restored - choose again.';
                    end
                    state.pendingRestore, state.pendingRestoreRaw = nil, nil;
                end
                imgui.SameLine();
                if imgui.Button('Cancel##restore' .. suffix) then state.pendingRestore = nil; end
            else
                if imgui.Button('Restore##' .. suffix) then state.pendingRestore, state.pendingRestoreRaw = suffix, read_file(path .. suffix); end
            end
        elseif raw then
            imgui.Text(suffix .. ' - invalid (cannot restore)');
        end
    end
    -- If a save completed but rotation failed, the prior valid version
    -- remains available here rather than silently disappearing.
    for _, extra in ipairs({ '.bak.pending', '.bak.outgoing', '.bak.outgoing2', '.bak.outgoing3', '.bak.outgoing4' }) do
        local pendingRaw, pendingData = state.peekProfile(path .. extra);
        if pendingRaw and pendingData then
            imgui.Text(extra .. ' - older version kept after an interrupted save (recovery)');
            imgui.SameLine();
            if state.pendingRestore == extra then
                if imgui.Button('Confirm restore##pending' .. extra) then
                    restore_backup(extra); state.pendingRestore = nil;
                end
                imgui.SameLine();
                if imgui.Button('Cancel##pending' .. extra) then state.pendingRestore = nil; end
            elseif imgui.Button('Restore##pending' .. extra) then state.pendingRestore = extra; end
        end
    end
    local hasPre, decoded = state.peekProfile(path .. '.pre-restore');
    if hasPre then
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
            os.remove(path .. '.bak.outgoing');
            state.peekCache, state.pendingRestore, state.pendingRestoreRaw = nil, nil, nil;
            state.status = 'Manual backup created.';
        else
            state.status = 'Backup failed. Check the profile, backup files and permissions.';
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
    return table.concat(parts, '');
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
    state.invDirty(0); -- v2.0.4: the equip lookup is rebuilt as well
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
    if name:sub(1, 1) == '@' then state.status = 'Set names cannot start with @ (reserved).'; return; end
    if state.sets[name] ~= nil then
        state.status = 'A set with this name already exists.';
        return;
    end
    state.sets[name] = { _category = state.selectedCategory or 'Custom', _job = state.selectedJob or 'Any' };
    if not state.saveOrRevert() then state.sets[name] = nil; return; end
    state.selectedSet = name;
    state.newSetName[1] = '';
    state.status = ('Created set "%s" in category "%s" (saved).'):format(name, state.selectedCategory);
end

local function set_category(name, category)
    local set = ensure_set(name);
    set._category = category;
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
                    extraHex = gm_extra_hex(item), -- v2.0.3: keeps the augment identity of this copy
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

    if name:sub(1, 1) == '@' then state.status = 'Set names cannot start with @ (reserved).'; return; end
    local before = state.sets[name];
    state.sets[name] = imported;
    if not save_sets() then
        state.sets[name] = before;
        state.status = 'Import NOT saved (nothing changed): ' .. state.status;
        return;
    end
    state.selectedSet = name;
    state.newSetName[1] = '';
    state.status = ('Imported %d equipped slots into new set "%s".'):format(count, name);
end

local action_types = { 'Weaponskill', 'Job Ability', 'Spell', 'Pet Ability' };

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
    if state.blockedByOtherRule(state.actionType, name, job, scope) then return; end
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
    if state.blockedByOtherRule('Spell', name, job, scope) then return; end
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
            local rule = {
                name = name, actionType = 'Spell', phase = pair[1],
                scope = scope, set = pair[2], job = job, enabled = true,
            };
            -- v1.8.0: late midcast and interim set.
            if pair[1] == 'Midcast' and state.spellMidLate and state.spellMidLate[1] then
                rule.late = true;
                if state.spellInterim and state.spellInterim ~= '' and state.sets[state.spellInterim] then rule.interim = state.spellInterim; end
            end
            state.actions[#state.actions + 1] = rule;
        end
    end
    if not save_sets() then state.actions = oldActions; return; end
    state.status = ('Saved spell "%s": Precast=%s, Midcast=%s.'):format(name,
        precast ~= '' and precast or 'None', midcast ~= '' and midcast or 'None');
end

-- v2.0.4: while editing rule A, saving it under the name of an existing rule B would
-- silently replace B. Refuse that; the user edits B directly or deletes it first.
function state.blockedByOtherRule(kind, name, job, scope)
    local o = state.editOrigin;
    if not o then return false; end
    if o.kind == kind and tostring(o.name):lower() == tostring(name):lower() and (o.job or 'Any') == job then return false; end
    for _, r in ipairs(state.actions) do
        if r.actionType == kind and type(r.name) == 'string' and r.name:lower() == tostring(name):lower()
            and (r.job or 'Any') == job then
            state.status = ('"%s" already has its own rule. Edit that rule, or delete it first. Nothing saved.'):format(name);
            return true;
        end
    end
    return false;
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
-- v2.0.3: short augment text for item lists ("STR+10, Attack+15 ..."); '' without augments.
function state.augmentShort(hex)
    local ok, text = pcall(gm_decode_augments, hex);
    if not ok or type(text) ~= 'string' or text == '' then return ''; end
    text = text:gsub('\n', ', ');
    if #text > 48 then text = text:sub(1, 45) .. '...'; end
    return '(' .. text .. ')';
end

local function gm_find_saved_item(saved, claimed, scan)
    local wanted_id = tonumber(saved.id);
    if not wanted_id then return nil, nil; end
    local wanted_hex = type(saved.extraHex) == 'string'
        and saved.extraHex:gsub('%s+', ''):upper() or nil;
    if wanted_hex == '' then wanted_hex = nil; end

    -- One fresh inventory index per transition, never retained across frames.
    if not scan.ready then
        scan.ready = true;
        scan.builtAt = os.clock();
        for _, container in ipairs(containers) do
            local bag = container.id;
            local ok, maximum = pcall(function() return inventory:GetContainerCountMax(bag); end);
            if ok and type(maximum) == 'number' then
                for pos = 0, maximum do
                    local good, id = pcall(function()
                        local item = inventory:GetContainerItem(bag, pos);
                        if item and (item.Count or 0) > 0 then return tonumber(item.Id); end
                    end);
                    if not good then scan.error = true;
                    elseif id and id > 0 and id < 65535 then
                        scan[id] = scan[id] or {};
                        table.insert(scan[id], {bag, pos});
                    end
                end
            elseif not ok then scan.error = true; end
        end
    end
    local matches, seenId, scanError = {}, false, scan.error;
    for _, pair in ipairs(scan[wanted_id] or {}) do
        if not claimed[pair[1] * 256 + pair[2]] then
            seenId = true;
            local match = true;
            if wanted_hex then
                local ok, extra = pcall(function()
                    return gm_extra_hex(inventory:GetContainerItem(pair[1], pair[2]));
                end);
                match = ok and extra and extra:gsub('%s+', ''):upper() == wanted_hex;
            end
            if match then matches[#matches+1] = pair; end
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
    -- v2.0.3: no augment identity saved (older sets). Copies whose extra data is
    -- identical are interchangeable; the saved bag/position wins if it still holds one.
    if #matches > 1 then
        local first, same = nil, true;
        for _, m in ipairs(matches) do
            local ok, extra = pcall(function() return gm_extra_hex(inventory:GetContainerItem(m[1], m[2])); end);
            -- v2.0.4: unreadable extra data is unknown, not "equal".
            if not ok or extra == nil then same = false; break; end
            extra = extra:gsub('%s+', ''):upper();
            if first == nil then first = extra; elseif extra ~= first then same = false; end
        end
        if same then
            local old_bag, old_idx = tonumber(saved.containerId), tonumber(saved.index);
            for _, m in ipairs(matches) do
                if m[1] == old_bag and m[2] == old_idx then return m[1], m[2]; end
            end
            return matches[1][1], matches[1][2];
        end
    end
    local reason = #matches > 1 and 'ambiguous' or (seenId and 'augment mismatch'
        or (scanError and 'scan incomplete' or 'not found'));
    return nil, nil, reason;
end

-- v1.1.0 reliability helpers. Everything lives on `state` on purpose: the main
-- chunk is close to Lua's limit of 200 local variables.
state.timeouts = {
    precastStart  = 3,   -- seconds to wait for "casting started" (0x28 cat 8); no start = refused by the game
    abilityDone   = 5,   -- seconds to wait for a WS / JA / pet ability packet
    midcastMin    = 12,  -- lower bound of the cast window
    midcastMax    = 30,  -- upper bound of the cast window
    midcastFallback = 20 -- used if the spell resource has no cast time
};

-- Optional diagnostics: /gm log on|off|clear  ->  data\<char>\debug.log
function state.log(text)
    if not state.logEnabled then return; end
    pcall(function()
        local dir = gm_profile_dir();
        if not dir then return; end
        local path = dir .. 'debug.log';
        local f = io.open(path, 'a');
        if not f then return; end
        if (f:seek('end') or 0) > 1048576 then
            f:close();
            f = io.open(path, 'w');
            if not f then return; end
        end
        f:write(('%s  %9.3f  %s\n'):format(os.date('%H:%M:%S'), os.clock(), tostring(text)));
        f:close();
    end);
end

-- Little-endian bit reader for FFXI packets (bit 0 = least significant bit of byte 0).
function state.bitsLE(data, offset, count)
    local value = 0;
    for k = 0, count - 1 do
        local bit = offset + k;
        local byte = data:byte(math.floor(bit / 8) + 1);
        if not byte then return nil; end
        if math.floor(byte / 2 ^ (bit % 8)) % 2 == 1 then value = value + 2 ^ k; end
    end
    return math.floor(value);
end

-- v2.0.4: while our own spell is being cast (start confirmed by the game), the game refuses
-- every new action. Such an action must not change gear or replace the running spell.
-- Upper bound: the spell's base cast time (fast cast only makes it shorter) + 0.5 s.
function state.busyCasting()
    local p = state.pendingAction;
    if not p or p.hold or p.kind ~= 'Spell' or p.phase ~= 'Midcast' or not p.castStartAt then return nil; end
    local base;
    pcall(function()
        local res = p.spellId and resources:GetSpellById(p.spellId) or nil;
        local ct = res and tonumber(res.CastTime);
        if ct and ct > 0 then base = ct / 4; end
    end);
    if os.clock() < p.castStartAt + (base or 3) + 0.5 then return 'still casting ' .. tostring(p.name); end
    return nil;
end

-- Time window for a spell after its cast started: the spell's cast time + margin,
-- clamped. Interrupts are detected separately, so this is only a safety net.
function state.castWindow(p)
    local t = state.timeouts;
    local seconds;
    pcall(function()
        local res = p.spellId and resources:GetSpellById(p.spellId) or nil;
        local ct = res and tonumber(res.CastTime);
        if ct and ct > 0 then seconds = ct / 4; end
    end);
    if not seconds then return t.midcastFallback; end
    return math.min(t.midcastMax, math.max(t.midcastMin, seconds + 5));
end

-- Inventory index cache. It is rebuilt lazily after inventory packets; the
-- "dirty" time lies slightly in the future so an index built before the client
-- has processed the packet is never trusted.
function state.invIndex()
    local c = state.invCache;
    if c and c.ready and not c.error and (c.builtAt or 0) > (state.invDirtyAt or 0) then
        return c;
    end
    c = {};
    state.invCache = c;
    return c;
end

function state.invDirty(delay)
    state.invDirtyAt = os.clock() + (delay or 0.15);
end

-- Zone transitions: drop everything in flight and pause automatic swaps until
-- the new zone's inventory and entity data are usable.
function state.zoneEvent(zoneOut)
    local now = os.clock();
    state.log((zoneOut and 'ZONE OUT' or 'ZONE IN') .. (state.pendingAction and ' (pending action cleared)' or ''));
    state.pendingAction, state.gearReport, state.slotIntent = nil, nil, nil;
    state.lastDefault, state.castSummary, state.petAction = nil, nil, nil;
    state.zoning = true;
    if zoneOut then state.weather = nil; end
    state.zoneResume = now + (zoneOut and 60 or 3.0);
    state.invDirty(zoneOut and 60 or 3.0);
end

-- Remember outstanding intent even when the previous item is still visible.
-- A newly requested phase supersedes the older one for that slot.
-- BEGIN-EQUIP
-- The item must still be where we found it (same ID, same raw augment bytes).
function state.slotCheck(target)
    local ok, result = pcall(function()
        local item = inventory:GetContainerItem(target.bag, target.idx);
        if not item or tonumber(item.Id) ~= target.id or (item.Count or 0) <= 0 then return false; end
        if target.hex and (gm_extra_hex(item) or ''):gsub('%s+', ''):upper() ~= target.hex then return false; end
        return true;
    end);
    return ok and result == true;
end

-- v2.0.3: hard ceiling for equipment packets (0x50/0x51): at most 80 in any second.
-- Normal play needs far less (a full set is one 0x51 or up to 16 x 0x50).
state.packetLog = {};
function state.packetAllow(n)
    local now = os.clock();
    local log, keep = state.packetLog, {};
    for _, t in ipairs(log) do if now - t < 1.0 then keep[#keep + 1] = t; end end
    if #keep + (n or 1) > 80 then
        state.packetLog = keep;
        if not state.packetLimitNoted or now - state.packetLimitNoted > 5 then
            state.packetLimitNoted = now;
            state.log('PACKET LIMIT reached (80 equip packets per second) - waiting');
        end
        return false;
    end
    for _ = 1, (n or 1) do keep[#keep + 1] = now; end
    state.packetLog = keep;
    return true;
end

function state.markSent(target, now)
    target.sentAt = now;
    state.slotIntent = state.slotIntent or {};
    state.slotIntent[target.slot] = { index = target.empty and 0 or (target.bag * 256 + target.idx), sent = now };
end

-- One slot, packet 0x50 (also used for the single retry).
function state.requestSlot(target, now)
    if target.empty then
        -- v1.7.0: "take off" entry of a set.
        if not state.requestUnequip(target.slot, target.bag or 0) then return false; end
        state.markSent(target, now);
        return true;
    end
    if not state.slotCheck(target) then return false; end
    if not state.packetAllow(1) then return false; end
    local ok, result = pcall(function()
        return AshitaCore:GetPacketManager():AddOutgoingPacket(0x50,
            { 0, 0, 0, 0, target.idx, target.slot, target.bag, 0 }) ~= false;
    end);
    if not ok or not result then return false; end
    state.markSent(target, now);
    return true;
end

-- v1.6.0: empty a slot (0x50 with item index 0). Used to free an item that is
-- worn in another slot before it is moved (e.g. a ring from Ring1 to Ring2).
function state.requestUnequip(slot, bag)
    if not state.packetAllow(1) then return false; end
    local ok, result = pcall(function()
        return AshitaCore:GetPacketManager():AddOutgoingPacket(0x50, { 0, 0, 0, 0, 0, slot, bag, 0 }) ~= false;
    end);
    return ok and result == true;
end

-- Several slots in ONE packet (0x51 "equipset": count at byte 5, then 4 bytes per
-- entry: index, slot, container, pad). Same layout LuAshitacast uses. If the
-- packet cannot be sent, every slot falls back to its own 0x50 packet.
-- Returns sent, failed, style.
function state.requestBatch(targets, now)
    local valid, sent, failed = {}, {}, {};
    for _, target in ipairs(targets) do
        if target.empty or state.slotCheck(target) then valid[#valid + 1] = target; else failed[#failed + 1] = target; end
    end
    if #valid == 0 then return sent, failed, 'none'; end
    if not state.packetAllow(1) then
        for _, target in ipairs(valid) do failed[#failed + 1] = target; end
        return sent, failed, 'limit';
    end
    local packet = {};
    for i = 1, 72 do packet[i] = 0; end
    packet[5] = #valid;
    for k, target in ipairs(valid) do
        local offset = 4 + k * 4 + 1;
        packet[offset], packet[offset + 1], packet[offset + 2] = target.empty and 0 or target.idx, target.slot, target.bag or 0;
    end
    local ok, result = pcall(function()
        return AshitaCore:GetPacketManager():AddOutgoingPacket(0x51, packet) ~= false;
    end);
    if ok and result then
        for _, target in ipairs(valid) do state.markSent(target, now); sent[#sent + 1] = target; end
        return sent, failed, 'set';
    end
    for _, target in ipairs(valid) do
        if state.requestSlot(target, now) then sent[#sent + 1] = target; else failed[#failed + 1] = target; end
    end
    return sent, failed, 'single (set packet failed)';
end
-- END-EQUIP

function state.recordPhase(phase)
    local r = state.gearReport;
    if not r or r.source ~= phase then return; end
    r.nextCheck = 0;
    state.checkGear(os.clock(), true);
    local msg = ('%s %d/%d'):format(r.name, r.confirmed, #r.targets);
    if #r.issues > 0 then msg = msg .. ' - ' .. table.concat(r.issues, '; '); end
    state.castSummary = state.castSummary or {};
    state.castSummary[phase] = msg;
end

-- v2.0.4: an old set without augment data cannot tell two different copies apart.
function state.copiesDiffer(id, scan)
    pcall(gm_find_saved_item, { id = id }, {}, scan); -- builds the scan once
    local list = scan[id];
    if type(list) ~= 'table' or #list < 2 then return false; end
    local first;
    for _, pair in ipairs(list) do
        local ok, extra = pcall(function() return gm_extra_hex(inventory:GetContainerItem(pair[1], pair[2])); end);
        if not ok or extra == nil then return true; end
        extra = extra:gsub('%s+', ''):upper();
        if first == nil then first = extra; elseif first ~= extra then return true; end
    end
    return false;
end

-- v2.0.4: what a set really puts on (after its bases), as one comparable text.
function state.setSig(name)
    local ok, flat = pcall(state.resolveSet, name);
    if not ok or type(flat) ~= 'table' then return nil; end
    local parts = {};
    for slot = 0, 15 do
        local e = flat[equipped_slot_map[slot]];
        if type(e) == 'table' then
            parts[#parts + 1] = ('%d:%s:%s:%s:%s'):format(slot, tostring(e.id), tostring(e.extraHex or ''),
                tostring(e.empty == true), tostring(e.priority or ''));
        end
    end
    return table.concat(parts, '|');
end

-- Keep requests separate from client-confirmed equipment. Never infer success
-- from the combat state, a saved set name or a queued change.
function state.checkGear(now, snapshot)
    local r = state.gearReport;
    if not r or now < r.nextCheck then return; end
    local pending = state.pendingAction;
    local casting = pending and pending.kind == 'Spell' and pending.phase == r.source;
    local short = casting or now - r.started < 1.5;
    r.nextCheck = now + (short and 0.016 or 0.25);
    if r.setsRev ~= state.setsRev and r.job == current_job() and state.sets[r.name] == r.set
        and r.sig and state.setSig(r.name) == r.sig then
        r.setsRev = state.setsRev; -- v2.0.4: another part of the profile was saved; this set is unchanged
    end
    if r.job ~= current_job() or state.sets[r.name] ~= r.set or r.setsRev ~= state.setsRev then
        state.gearReport = nil;
        state.lastDefault = nil;
        return;
    end
    local confirmed, issues = 0, {};
    for _, target in ipairs(r.targets) do
        local reason = target.reason;
        if not reason then
            local ok, result = pcall(function()
                local eq = inventory:GetEquippedItem(target.slot);
                if not eq then return 'unreadable'; end -- v2.0.4: no answer is not proof of "empty"
                local index = tonumber(eq.Index);
                if not index then return 'unreadable'; end
                if target.empty then
                    if index == 0 then return nil; end
                    return 'still equipped';
                end
                if not index or index == 0 then return 'empty'; end
                local actual = inventory:GetContainerItem(math.floor(index / 256) % 256, index % 256);
                if not actual or not actual.Id then return 'unreadable'; end
                if tonumber(actual.Id) ~= target.id then return 'different item'; end
                if target.hex then
                    local extra = gm_extra_hex(actual);
                    if not extra or extra:gsub('%s+', ''):upper() ~= target.hex then return 'different augment'; end
                end
                return nil;
            end);
            if not ok then reason = 'read failed'; else reason = result; end
            -- v1.7.0: a slot that is changed back (e.g. precast -> midcast in the same
            -- moment) still shows the final item until the server answers. Do not
            -- report it as confirmed before that answer can have arrived.
            if not reason and target.reversing and target.sentAt and now - target.sentAt < 0.3 then
                reason = 'waiting for server';
            end
        end
        -- A single targeted retry is allowed for a late/wrong response.
        -- Never repeat ambiguous lookups or revive an old phase.
        local due = target.sentAt and now - target.sentAt >= 0.55;
        if not snapshot and reason and not target.reason and not target.retried
            and (reason == 'different item' or reason == 'different augment' or reason == 'empty')
            and state.autoEquip and casting and pending.job == r.job and pending.deadline > now
            and (r.source == 'Midcast' or pending.prepared or pending.hold)
            and now - r.started < 1.20 and (due or (not target.sentAt and now - r.started >= 0.08))
            and not state.locks[equipped_slot_map[target.slot]] and not state.isEncumbered(target.slot)
            and gm_character and gm_detect_character() == gm_character then
            target.retried = true;
            if state.requestSlot(target, now) then
                r.retries = r.retries + 1;
            else
                target.reason, reason = 'retry cancelled: inventory changed or unavailable', 'retry cancelled';
            end
        end
        if not reason and state.slotIntent then
            local intent = state.slotIntent[target.slot];
            if intent and intent.index == (target.empty and 0 or (target.bag * 256 + target.idx)) then
                state.slotIntent[target.slot] = nil;
            end
        end
        if reason then
            issues[#issues + 1] = target.label .. ' - ' .. reason;
        else
            confirmed = confirmed + 1;
        end
    end
    r.issues, r.confirmed = issues, confirmed;
    if #r.targets == 0 then r.phase = 'empty set';
    elseif #issues == 0 then
        if not r.wasVerified then
            state.log(('VERIFIED %s [%s] %d/%d after %.0f ms'):format(r.name, r.source, confirmed, #r.targets, 1000 * (now - r.started)));
        end
        r.phase = 'verified'; r.wasVerified = true;
    elseif not r.wasVerified and now < r.started + 1.5 and r.unresolved == 0 then r.phase = 'checking';
    else
        if r.phase ~= 'partial' then
            state.log(('PARTIAL %s [%s] %d/%d confirmed: %s'):format(r.name, r.source, confirmed, #r.targets, table.concat(issues, '; ')));
        end
        r.phase = 'partial';
    end
end

function state.gearLabel()
    local r = state.gearReport;
    if not r then return state.autoEquip and 'unverified' or 'Auto OFF / unverified'; end
    local tag = state.autoEquip and r.source or 'Auto OFF';
    if r.phase == 'verified' then return r.name .. ' [' .. tag .. ']'; end
    return ('Target %s [%s / %s %d/%d]'):format(r.name, tag, r.phase, r.confirmed, #r.targets);
end

function state.gearDetails()
    local r = state.gearReport;
    if state.timeoutNote then imgui.TextWrapped(state.timeoutNote); end
    local lockedText = state.lockList();
    if lockedText ~= '' then imgui.TextColored({ 0.96, 0.79, 0.49, 1.0 }, 'Locked slots: ' .. lockedText); end
    if state.castSummary then
        for _, phase in ipairs({'Precast','Midcast'}) do
            local text = state.castSummary[phase];
            if text then imgui.TextWrapped(phase .. ' at boundary: ' .. text); end
        end
    end
    if r and r.retries > 0 then imgui.Text('Slot retries: ' .. r.retries); end
    if not r then return; end
    imgui.TextWrapped(('Gear check: %s (%d/%d confirmed)'):format(state.gearLabel(), r.confirmed, #r.targets));
    if #r.issues > 0 then
        imgui.BeginChild('gm_equipment_issues', { 0, math.min(125, 18 + 22 * #r.issues) }, ImGuiChildFlags_Borders);
        for _, line in ipairs(r.issues) do imgui.TextWrapped(line); end
        imgui.EndChild();
    end
end

-- v1.8.0: does an item fit the slot? Uses the item's own slot mask from the game data.
-- Unknown items are never blocked.
state.slotNameList = { [0] = 'Main', 'Sub', 'Range', 'Ammo', 'Head', 'Body', 'Hands', 'Legs', 'Feet',
    'Neck', 'Waist', 'Ear1', 'Ear2', 'Ring1', 'Ring2', 'Back' };
function state.itemSlotMask(id)
    id = tonumber(id);
    if not id or id <= 0 or id >= 65535 then return nil; end
    state.fitCache = state.fitCache or {};
    local mask = state.fitCache[id];
    if mask == nil then
        local ok, m = pcall(function()
            local res = resources:GetItemById(id);
            return res and tonumber(res.Slots);
        end);
        mask = (ok and type(m) == 'number' and m > 0) and m or false;
        state.fitCache[id] = mask;
    end
    return mask or nil;
end

function state.itemFits(id, slot)
    local mask = state.itemSlotMask(id);
    if not mask then return true; end
    return math.floor(mask / 2 ^ slot) % 2 == 1;
end

function state.fitSlotsText(id)
    local mask = state.itemSlotMask(id);
    if not mask then return '?'; end
    local list = {};
    for slot = 0, 15 do
        if math.floor(mask / 2 ^ slot) % 2 == 1 then list[#list + 1] = state.slotNameList[slot]; end
    end
    return #list > 0 and table.concat(list, '/') or '?';
end

-- All set entries whose item cannot be worn in that slot.
function state.checkSets()
    local problems = {};
    for setName, set in pairs(state.sets or {}) do
        if type(set) == 'table' then
            for slot = 0, 15 do
                local key = state.slotNameList[slot];
                local entry = set[key];
                if type(entry) == 'table' and not entry.empty and type(entry.id) == 'number'
                    and not state.itemFits(entry.id, slot) then
                    problems[#problems + 1] = { set = setName, slot = key, item = entry.name or ('Item #' .. entry.id),
                        belongs = state.fitSlotsText(entry.id) };
                end
            end
        end
    end
    table.sort(problems, function(a, b) return (a.set .. a.slot):lower() < (b.set .. b.slot):lower(); end);
    return problems;
end

function state.reportSetCheck(always)
    local problems = state.checkSets();
    if #problems == 0 then
        if always then print('[GearMaster] Set check: all items are in slots where they can be worn.'); end
        return;
    end
    print(('[GearMaster] Set check: %d item(s) are in a slot where they cannot be worn:'):format(#problems));
    for i, pr in ipairs(problems) do
        if i > 8 then print('[GearMaster]   ... see Action Manager > ADVANCED > SET CHECK'); break; end
        print(('[GearMaster]   %s / %s: %s  (belongs to %s)'):format(pr.set, pr.slot, pr.item, pr.belongs));
    end
end

-- v1.7.0 helpers ---------------------------------------------------------------
-- Slots the game has sealed (encumbrance, e.g. in Odyssey / Sheol), from packet 0x1B.
function state.isEncumbered(slot)
    return state.encumbered ~= nil and state.encumbered[slot] == true;
end

-- HP / MP bonus of an item, read from its description ("HP+50", "MP-20").
-- Pet, avatar, wyvern, automaton, luopan and set bonuses are ignored.
function state.itemHPMP(id)
    id = tonumber(id);
    if not id or id <= 0 or id >= 65535 then return 0, 0; end
    state.hpmpCache = state.hpmpCache or {};
    local c = state.hpmpCache[id];
    if c then return c[1], c[2]; end
    local hp, mp = 0, 0;
    pcall(function()
        local res = resources:GetItemById(id);
        local d = res and res.Description and (res.Description[1] or res.Description[0]);
        if type(d) ~= 'string' then return; end
        d = ' ' .. d:gsub('[\r\n]', ' ');
        local cut = #d + 1;
        for _, marker in ipairs({ 'Pet:', 'Avatar:', 'Wyvern:', 'Automaton:', 'Luopan:', 'Set:' }) do
            local at = d:find(marker, 1, true);
            if at and at < cut then cut = at; end
        end
        d = d:sub(1, cut - 1);
        for stat, sign, num, pct in d:gmatch('[^%a]([HM]P)([%+%-])(%d+)(%%?)') do
            if pct == '' then
                local v = tonumber(num) * (sign == '-' and -1 or 1);
                if stat == 'HP' then hp = hp + v; else mp = mp + v; end
            end
        end
    end);
    state.hpmpCache[id] = { hp, mp };
    return hp, mp;
end

-- Order of the equip packets: manual "Early/Late" first, weapons (Main, Sub, Range,
-- Ammo) next in slot order, then pieces that add HP/MP before pieces that remove it,
-- so the maximum never dips lower than necessary while swapping.
function state.orderQueue(queue, worn)
    if #queue < 2 then return; end
    for _, t in ipairs(queue) do
        t.orderPrio, t.orderDelta = t.prio or 0, 0;
        if state.autoOrder ~= false and t.slot >= 4 then
            local nh, nm = 0, 0;
            if not t.empty then nh, nm = state.itemHPMP(t.id); end
            local oh, om = 0, 0;
            local cur = worn[t.slot] or 0;
            if cur > 0 then
                pcall(function()
                    local it = inventory:GetContainerItem(math.floor(cur / 256) % 256, cur % 256);
                    if it and it.Id then oh, om = state.itemHPMP(it.Id); end
                end);
            end
            t.orderDelta = (nh - oh) + (nm - om);
        end
    end
    table.sort(queue, function(a, b)
        if a.orderPrio ~= b.orderPrio then return a.orderPrio > b.orderPrio; end
        local aw, bw = a.slot < 4, b.slot < 4;
        if aw ~= bw then return aw; end
        if a.orderDelta ~= b.orderDelta then return a.orderDelta > b.orderDelta; end
        return a.slot < b.slot;
    end);
end

local function equip_named_set(name, source)
    if not gm_character or gm_detect_character() ~= gm_character or not state.dataLoaded then return false; end
    if (state.sidMismatch or 0) > 0 then state.status = 'Character check pending: equip skipped.'; return false; end
    local set = state.sets[name];
    if not set then state.status = 'Missing set: ' .. tostring(name); return false; end
    local job = current_job();
    if job == 'Unknown' then state.status = 'Job unknown: equip skipped.'; return false; end
    local usable, why = state.setUsable(name, job);
    if not usable then
        state.status = ('Set %s not used: %s.'):format(name, tostring(why));
        return false;
    end
    local now = os.clock();
    local last = state.gearReport;
    if last and last.name == name and last.set == set and last.job == job and last.source == (source or 'Action')
        and last.setsRev == state.setsRev and last.invAt == state.invDirtyAt and now - last.started < 0.25 then
        last.source = source or 'Action';
        return true;
    end
    local report = { name = name, job = job, set = set, source = source or 'Action', setsRev = state.setsRev,
        sig = state.setSig(name), invAt = state.invDirtyAt,
        started = now, retries = 0, nextCheck = now, confirmed = 0, phase = 'checking', targets = {}, issues = {} };
    local changed, missing = 0, 0;
    local queue = {};
    local claimed, scan = {}, state.invIndex();
    local flat = state.resolveSet(name);
    -- v1.6.0: what is worn right now (slot -> bag*256+index, 0 = empty).
    local worn, keep = {}, {};
    for slot = 0, 15 do
        pcall(function()
            local eq = inventory:GetEquippedItem(slot);
            worn[slot] = eq and tonumber(eq.Index) or 0;
        end);
    end
    -- Locked slots keep their item reserved. Items already worn in the right slot
    -- are kept (like LuAshitacast): a second copy is never swapped in needlessly.
    for slot = 0, 15 do
        local key = equipped_slot_map[slot];
        local cur = worn[slot];
        if state.locks[key] or state.isEncumbered(slot) then
            if cur and cur > 0 then claimed[cur] = true; end
        else
            local entry = flat[key];
            local intent = state.slotIntent and state.slotIntent[slot];
            local removing = intent and intent.index == 0 and now - (intent.sent or 0) < 1.5; -- v2.0.4
            if cur and cur > 0 and not removing and type(entry) == 'table' and type(entry.id) == 'number' then
                local hex = entry.extraHex and entry.extraHex:gsub('%s+', ''):upper();
                local probe = { bag = math.floor(cur / 256) % 256, idx = cur % 256, id = entry.id, hex = (hex ~= '' and hex) or nil };
                if not probe.hex and state.copiesDiffer(entry.id, scan) then probe = nil; end
                if probe and not claimed[cur] and state.slotCheck(probe) then
                    claimed[cur] = true;
                    keep[slot] = probe;
                end
            end
        end
    end
    for slot = 0, 15 do
        local key = equipped_slot_map[slot];
        local entry = flat[key];
        if state.locks[key] or state.isEncumbered(slot) then
            -- Locked or encumbered slot: never touched, its current item stays reserved.
            entry = nil;
        end
        if type(entry) == 'table' and entry.empty == true then
            -- v1.7.0: this set takes the slot off.
            local cur = worn[slot] or 0;
            local t = { slot = slot, empty = true, bag = math.floor(cur / 256) % 256, idx = 0,
                prio = tonumber(entry.priority), label = key .. ': (take off)' };
            report.targets[#report.targets + 1] = t;
            local intent = state.slotIntent and state.slotIntent[slot];
            local reversing = intent and intent.index ~= 0 and now - intent.sent < 1.5;
            if cur > 0 or reversing then
                if cur == 0 and intent then t.bag = math.floor(intent.index / 256) % 256; end
                t.reversing = reversing and cur == 0;
                queue[#queue + 1] = t;
            end
        elseif type(entry) == 'table' and type(entry.id) == 'number' then
            local bag, idx, reason;
            if not state.itemFits(entry.id, slot) then
                -- v1.8.0: never send an item into a slot it cannot be worn in.
                reason = 'wrong slot: belongs to ' .. state.fitSlotsText(entry.id);
                state.log(('WRONG SLOT %s / %s: %s belongs to %s'):format(name, key, tostring(entry.name or entry.id), state.fitSlotsText(entry.id)));
            elseif keep[slot] then bag, idx = keep[slot].bag, keep[slot].idx;
            else bag, idx, reason = gm_find_saved_item(entry, claimed, scan); end
            local label = entry.name;
            if not label or label == '' then
                local ok, text = pcall(item_name, entry.id);
                label = ok and text or ('Item #' .. entry.id);
            end
            local hex = entry.extraHex and entry.extraHex:gsub('%s+', ''):upper();
            report.targets[#report.targets + 1] = {
                slot = slot, bag = bag, idx = idx, id = entry.id, hex = hex ~= '' and hex or nil, reason = reason,
                label = equipped_slot_map[slot] .. ': ' .. label, prio = tonumber(entry.priority)
            };
            if bag and idx then
                local desiredIndex = bag * 256 + idx;
                claimed[desiredIndex] = true;
                local readable, equipped = pcall(function() return inventory:GetEquippedItem(slot); end);
                if not readable then
                    report.targets[#report.targets].reason = 'read failed';
                    missing = missing + 1;
                else
                    local intent = state.slotIntent and state.slotIntent[slot];
                    local reversing = intent and intent.index ~= desiredIndex and now - intent.sent < 1.5;
                    if reversing or not equipped or tonumber(equipped.Index) ~= desiredIndex then
                        local t = report.targets[#report.targets];
                        t.reversing = reversing and equipped and tonumber(equipped.Index) == desiredIndex;
                        queue[#queue + 1] = t;
                    end
                end
            else
                missing = missing + 1;
            end
        end
    end
    -- v1.7.0: swap order (manual priority, weapons first, then HP/MP-safe order).
    state.orderQueue(queue, worn);
    -- v1.6.0: an item we want that is worn in ANOTHER slot is taken off first.
    local freed = 0;
    for _, target in ipairs(queue) do
        local want = target.empty and -1 or (target.bag * 256 + target.idx);
        for other = 0, 15 do
            if other ~= target.slot and worn[other] == want and not state.locks[equipped_slot_map[other]]
                and not state.isEncumbered(other) and (target.empty or state.slotCheck(target)) then
                -- v2.0.4: only free the other slot after the wanted item was checked live.
                if state.requestUnequip(other, target.bag) then
                    freed = freed + 1;
                    worn[other] = 0;
                    state.slotIntent = state.slotIntent or {};
                    state.slotIntent[other] = { index = 0, sent = now };
                end
            end
        end
    end
    if freed > 0 then state.log(('EQUIP %s: %d item(s) moved between slots (unequipped first)'):format(name, freed)); end
    -- Precast (and any change of 9+ slots) goes out as one set packet; everything
    -- else slot by slot. /gm batch off turns the set packet off.
    local style = 'single';
    if #queue > 0 then
        local useSet = state.equipBatch and (state.equipBatch == 'all' and #queue >= 2
            or report.source == 'Precast' or report.source == 'Preshot' or #queue >= 9);
        if #queue == 1 then useSet = false; end
        local failed = {};
        if useSet then
            local sentList;
            sentList, failed, style = state.requestBatch(queue, now);
            changed = changed + #sentList;
        else
            for _, target in ipairs(queue) do
                if state.requestSlot(target, now) then changed = changed + 1; else failed[#failed + 1] = target; end
            end
        end
        for _, target in ipairs(failed) do
            target.reason = 'request failed or item moved';
            missing = missing + 1;
        end
    end
    report.unresolved = missing;
    state.gearReport = report;
    state.checkGear(now, true);
    state.status = ('%s: %d requested, %d unresolved.'):format(name, changed, missing);
    state.log(('EQUIP %s [%s] requested=%d unresolved=%d packet=%s'):format(name, report.source, changed, missing, style));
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
    if status == 33 then return 'Resting'; end -- /heal; only swaps if a Resting set is configured
    return nil; -- Zoning and other states must not trigger a swap.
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
            and state.sets[rule.set] and state.setUsable(rule.set, job) then
            local value = (rule.job == job and 1000 or 0) + (tonumber(rule.priority) or 0);
            if value > score then best, score = rule, value; end
        end
    end
    state.buffDiagnostic = best and ('Active buff ID ' .. tostring(best.buffId) .. ' [' .. source .. ']') or ('No matching buff rule [' .. source .. ']');
    return best;
end

-- Which default set applies right now? A configured Resting set wins over buff
-- rules while resting (otherwise any active buff keeps the Idle/buff gear on and
-- /heal never swaps). Without a Resting set, buff rules apply as before.
function state.pickDefault(job, combat)
    -- v1.8.0: while the pet performs a move, its rule wins over the default sets.
    local pa = state.petAction;
    if pa and state.findActionRule then
        if os.clock() > pa.deadline then
            state.petAction = nil;
        else
            local rule = state.findActionRule('Pet Action', pa.name, nil, nil);
            if rule and state.sets[rule.set] then
                return rule.set, nil, { petAction = true, trigger = 'Pet Action', name = pa.name, set = rule.set };
            end
        end
    end
    local sit = state.situationForState(job, combat);
    if sit then return sit.set, nil, sit; end
    if combat == 'Resting' then
        local restName = default_set_name(job, 'Resting');
        if restName and state.sets[restName] then return restName, nil; end
    end
    local rule = active_buff_rule(job);
    -- v1.8.2: own Idle / Engaged set while a pet is out (per pet first, then any pet).
    if not rule and (combat == 'Idle' or combat == 'Engaged') then
        local cfg = state.defaults[job];
        if type(cfg) == 'table' and (cfg.PetIdle or cfg.PetEngaged or cfg.PetIdleBy) then
            local petName = state.petName and state.petName();
            if petName then
                local petSet;
                if combat == 'Idle' then
                    petSet = type(cfg.PetIdleBy) == 'table' and cfg.PetIdleBy[petName] or nil;
                    if not (petSet and state.sets[petSet]) then petSet = cfg.PetIdle; end
                else
                    petSet = cfg.PetEngaged;
                end
                if type(petSet) == 'string' and state.sets[petSet] then
                    return petSet, nil, { petOut = true, name = petName, set = petSet };
                end
            end
        end
    end
    local name = rule and rule.set or default_set_name(job, combat);
    if name and state.sets[name] then return name, rule; end
    return nil, nil;
end

local function apply_default(force)
    local job, combat = current_job(), combat_state();
    if job == 'Unknown' or not combat then return; end
    -- v2.0.4: a running set hold (/gm set <set> <seconds>) is never replaced automatically.
    if state.forceUntil and os.clock() < state.forceUntil then return; end
    local name, buffRule, sit = state.pickDefault(job, combat);
    if not name then return; end
    local source = sit and (sit.petAction and ('Pet ' .. tostring(sit.name))
            or sit.petOut and (combat .. ' with ' .. tostring(sit.name)) or ('Situation ' .. combat))
        or buffRule and ('Buff ' .. tostring(buffRule.buffId)) or combat;
    local key = job .. ':' .. combat .. ':' .. name .. ':' .. source;
    if force or state.lastDefault ~= key then
        if equip_named_set(name, source) then
            state.lastDefault = key;
            state.returnStatus = 'Default: ' .. name .. ' (' .. combat .. ')';
            -- v2.0.4: if items were missing, try again once the inventory changes.
            local r = state.gearReport;
            state.defaultIncomplete = (r and (r.unresolved or 0) > 0) and { key = key, inv = state.invDirtyAt or 0, at = os.clock() } or nil;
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
    local previous = state.defaults[job].Engaged;
    state.defaults[job].Engaged = name;
    if not save_sets() then
        -- v2.0.4: take the choice back; a later unrelated save must not store it.
        state.defaults[job].Engaged = previous;
        return false;
    end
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
    local now = os.clock();
    if (state.sidMismatch or 0) > 0 then return; end -- v2.0.4: character identity not confirmed
    if not state.autoEquip then
        if state.pendingAction and state.pendingAction.hold then state.cancelHold('Auto Equip OFF'); end
        state.checkGear(now, true); return;
    end
    if state.zoning then
        if state.zoneResume and now >= state.zoneResume then
            state.zoning, state.zoneResume, state.lastDefault = false, nil, nil;
            state.log('ZONE: automatic swaps resumed');
        else
            return;
        end
    end
    if state.forceUntil then
        if now < state.forceUntil then state.checkGear(now); return; end
        state.forceUntil, state.forceSet, state.lastDefault = nil, nil, nil;
        state.status = 'Set hold ended; automatic rules resumed.';
    end
    local job, combat = current_job(), combat_state();
    local pending = state.pendingAction;
    if pending and pending.hold then
        state.updateHold(pending, now, job, combat);
        if state.pendingAction then return; end
        pending = nil;
    end
    -- v2.0.4: check job and time limit first; an expired action never gets its late midcast.
    if pending and (pending.job ~= job or now >= pending.deadline) then
        state.timeoutNote = pending.job ~= job and 'Action cleared on job change.'
            or ('Timed out: ' .. pending.name .. '. Default rules resumed.');
        state.log('TIMEOUT ' .. tostring(pending.kind) .. ' ' .. tostring(pending.name) .. ' (phase ' .. tostring(pending.phase) .. ')');
        state.pendingAction, state.lastDefault = nil, nil;
        pending = nil;
    end
    if pending and pending.midDue and not pending.midDone and now >= pending.midDue then
        pending.midDone = true;
        state.log('MIDCAST LATE ' .. tostring(pending.name) .. ': swapping now');
        if equip_named_set(pending.midcastSet, 'Midcast') then state.returnStatus = 'Spell midcast (late): ' .. pending.name; end
    end
    state.checkGear(now);
    if state.petAction and now > state.petAction.deadline then state.petActionEnd('TIMEOUT'); end
    local changed = job ~= state.lastJob or combat ~= state.lastCombat;
    state.lastJob, state.lastCombat = job, combat;
    if changed then state.lastDefault = nil; end
    -- v2.0.4: modes start at their first value after a real job change (as the guide says).
    if job ~= 'Unknown' then
        if state.lastRealJob and state.lastRealJob ~= job then state.modeValues = {}; end
        state.lastRealJob = job;
    end
    local inc = state.defaultIncomplete;
    if inc and state.lastDefault == inc.key and ((state.invDirtyAt or 0) ~= inc.inv or (inc.at or 0) < inc.inv)
        and now >= (state.invDirtyAt or 0) then
        state.lastDefault, state.defaultIncomplete = nil, nil;
    end
    if state.pendingAction or not combat or job == 'Unknown' then return; end
    -- Coalesce buff polling and state changes into one evaluation per frame.
    if changed or not state.lastDefault or now - (state.lastBuffCheck or 0) >= 0.3 then
        state.lastBuffCheck = now;
        apply_default(false);
    end
end

-- v1.3.0: situations (conditional equipment) ---------------------------------
-- BEGIN-LOGIC
state.weatherNames = { [0] = 'Clear', [1] = 'Sunshine', [2] = 'Clouds', [3] = 'Fog',
    [4] = 'Fire', [5] = 'Fire', [6] = 'Water', [7] = 'Water', [8] = 'Earth', [9] = 'Earth',
    [10] = 'Wind', [11] = 'Wind', [12] = 'Ice', [13] = 'Ice', [14] = 'Thunder', [15] = 'Thunder',
    [16] = 'Light', [17] = 'Light', [18] = 'Dark', [19] = 'Dark' };
state.dayNames = { [0] = 'Firesday', 'Earthsday', 'Watersday', 'Windsday', 'Iceday', 'Lightningday', 'Lightsday', 'Darksday' };
state.weatherOptions = { 'Any', 'Clear / no weather',
    'Fire', 'Fire (double)', 'Water', 'Water (double)', 'Earth', 'Earth (double)', 'Wind', 'Wind (double)',
    'Ice', 'Ice (double)', 'Thunder', 'Thunder (double)', 'Light', 'Light (double)', 'Dark', 'Dark (double)' };
state.dayOptions = { 'Any', 'Firesday', 'Earthsday', 'Watersday', 'Windsday', 'Iceday', 'Lightningday', 'Lightsday', 'Darksday' };
state.todOptions = { 'Any', 'Daytime (06:00-18:00)', 'Nighttime (18:00-06:00)' };
state.petOptions = { 'Any', 'Active', 'None' };
state.elemOptions = { 'Any', 'Weather or day', 'Weather', 'Day' };
state.sitTriggers = { 'Idle', 'Engaged', 'Resting', 'Any state', 'Weaponskill', 'Job Ability', 'Pet Ability', 'Spell Precast', 'Spell Midcast', 'Ranged Preshot', 'Ranged Midshot', 'Item', 'Pet Action' };

-- Game clock and weather are read from the client's memory, using the same
-- signatures as LuAshitacast 2.14 (c) ThornyFFXI, MIT license (see
-- LICENSE_LuAshitacast.txt). If a signature is not found, GearMaster falls back to a
-- computed clock and to the weather packets.
state.stormWeather = { [178] = 4, [179] = 12, [180] = 10, [181] = 8, [182] = 14, [183] = 6, [184] = 16, [185] = 18,
    [589] = 5, [590] = 13, [591] = 11, [592] = 9, [593] = 15, [594] = 7, [595] = 17, [596] = 19 };

function state.memInit()
    state.memReady = true;
    local function scan(pattern)
        local ok, addr = pcall(function() return ashita.memory.find('FFXiMain.dll', 0, pattern, 0, 0); end);
        return (ok and type(addr) == 'number') and addr or 0;
    end
    state.pVanaTime = scan('B0015EC390518B4C24088D4424005068');
    state.pWeather = scan('66A1????????663D????72');
    state.log(('MEMORY clock=%s weather=%s'):format(state.pVanaTime ~= 0 and 'found' or 'NOT found',
        state.pWeather ~= 0 and 'found' or 'NOT found'));
end

function state.memTime()
    if not state.memReady then state.memInit(); end
    if not state.pVanaTime or state.pVanaTime == 0 then return nil; end
    local ok, raw = pcall(function()
        local ptr = ashita.memory.read_uint32(state.pVanaTime + 0x34);
        if type(ptr) ~= 'number' or ptr < 0x10000 or ptr > 0x7FFF0000 then return nil; end
        return ashita.memory.read_uint32(ptr + 0x0C) + 92514960;
    end);
    if ok and type(raw) == 'number' then return raw; end
end

function state.memWeather()
    if not state.memReady then state.memInit(); end
    if not state.pWeather or state.pWeather == 0 then return nil; end
    local ok, w = pcall(function()
        local ptr = ashita.memory.read_uint32(state.pWeather + 0x02);
        if type(ptr) ~= 'number' or ptr < 0x10000 or ptr > 0x7FFF0000 then return nil; end
        return ashita.memory.read_uint8(ptr);
    end);
    if ok and type(w) == 'number' and w <= 19 then return w; end
end

-- Day number (0 = Firesday) and hour of the Vana'diel clock.
function state.vana()
    local raw = state.memTime();
    if raw then
        state.clockSource = 'game memory';
        return math.floor(raw / 3456) % 8, math.floor(raw / 144) % 24;
    end
    state.clockSource = 'computed';
    local t = (os.time() - 1009810800) * 25;
    return math.floor(t / 86400) % 8, math.floor(t / 3600) % 24;
end

-- Effective weather: a Scholar storm buff replaces the zone weather. Returns id, source.
function state.currentWeather()
    local now = os.clock();
    local c = state.weatherCache;
    if c and now - c.t < 0.25 then return c.id, c.src; end
    local id, src;
    local buffs = live_buffs();
    if buffs then
        for buffId, weather in pairs(state.stormWeather) do
            if buffs[buffId] then id, src = weather, 'storm buff'; break; end
        end
    end
    if id == nil then
        local m = state.memWeather();
        if m ~= nil then id, src = m, 'game memory';
        elseif state.weather ~= nil then id, src = state.weather, 'packet'; end
    end
    if state.logEnabled and src ~= 'storm buff' and id ~= state.lastLoggedWeather then
        state.lastLoggedWeather = id;
        state.log('WEATHER now ' .. tostring(id) .. ' (' .. tostring(src) .. ')');
    end
    state.weatherCache = { t = now, id = id, src = src };
    return id, src;
end

function state.weatherText()
    local id, src = state.currentWeather();
    if id == nil then return 'unknown (no data yet)'; end
    local name = state.weatherNames[id] or ('#' .. tostring(id));
    if id >= 4 and id % 2 == 1 then name = name .. ' (double)'; end
    if src == 'storm buff' then name = name .. ' [storm buff]'; end
    return name;
end

-- v2.0.1: a weather condition can name several elements: "Fire,Ice" (any strength)
-- or "Fire!,Ice!" (double only); "Clear" = no elemental weather. The old single
-- values ("Fire", "Fire (double)", "Clear / no weather") keep working unchanged.
state.weatherElements = { 'Fire', 'Ice', 'Wind', 'Earth', 'Thunder', 'Water', 'Light', 'Dark' };
function state.weatherParse(want)
    local sel, double = {}, false;
    want = tostring(want or '');
    if want == '' or want == 'Any' then return sel, double; end
    if want == 'Clear / no weather' then sel.Clear = true; return sel, double; end
    local e = want:match('^(%a+) %(double%)$');
    if e then sel[e] = true; return sel, true; end
    for tok in want:gmatch('[^,]+') do
        tok = tok:match('^%s*(.-)%s*$');
        if tok:sub(-1) == '!' then double = true; tok = tok:sub(1, -2); end
        if tok ~= '' then sel[tok] = true; end
    end
    return sel, double;
end

function state.weatherBuild(sel, double)
    local list = {};
    if sel.Clear then list[#list + 1] = 'Clear'; end
    for _, e in ipairs(state.weatherElements) do if sel[e] then list[#list + 1] = e; end end
    if #list == 0 then return 'Any'; end
    if #list == 1 then
        if list[1] == 'Clear' then return 'Clear / no weather'; end
        return double and (list[1] .. ' (double)') or list[1];
    end
    for i, v in ipairs(list) do if double and v ~= 'Clear' then list[i] = v .. '!'; end end
    return table.concat(list, ',');
end

function state.weatherLabel(want)
    local sel, double = state.weatherParse(want);
    local list = {};
    if sel.Clear then list[#list + 1] = 'no weather'; end
    for _, e in ipairs(state.weatherElements) do if sel[e] then list[#list + 1] = e; end end
    if #list == 0 then return tostring(want); end
    return table.concat(list, ' or ') .. (double and ' (double only)' or '');
end

function state.weatherMatches(want)
    local id = state.currentWeather();
    if id == nil then return false; end
    if type(want) == 'string' and (want:find(',', 1, true) or want:sub(-1) == '!') then
        local sel, double = state.weatherParse(want);
        if id <= 3 then return sel.Clear == true; end
        local name = state.weatherNames[id];
        if not sel[name] then return false; end
        return not double or id % 2 == 1;
    end
    if want == 'Clear / no weather' then return id <= 3; end
    if id < 4 then return false; end
    local elem, double = want:match('^(%a+) %(double%)$');
    if elem then return state.weatherNames[id] == elem and id % 2 == 1; end
    return state.weatherNames[id] == want;
end

function state.liveValues(force)
    local now = os.clock();
    local c = state.liveCache;
    if c and not force and now - c.t < 0.25 then return c.v; end
    local v = {};
    local function try(fn) local ok, r = pcall(fn); if ok then return r; end end
    local mm = try(function() return AshitaCore:GetMemoryManager(); end);
    if mm then
        local party = try(function() return mm:GetParty(); end);
        local player = try(function() return mm:GetPlayer(); end);
        local entity = try(function() return mm:GetEntity(); end);
        local target = try(function() return mm:GetTarget(); end);
        if party then
            v.hp = try(function() return party:GetMemberHPPercent(0); end);
            v.mp = try(function() return party:GetMemberMPPercent(0); end);
            v.tp = try(function() return party:GetMemberTP(0); end);
            local zid = try(function() return party:GetMemberZone(0); end);
            if type(zid) == 'number' then
                local zname = try(function() return AshitaCore:GetResourceManager():GetString('zones.names', zid); end);
                v.zone = (type(zname) == 'string' and zname ~= '') and zname or ('Zone #' .. tostring(zid));
            end
            local mi = try(function() return party:GetMemberTargetIndex(0); end);
            if entity and type(mi) == 'number' and mi > 0 then
                local pi = try(function() return entity:GetPetTargetIndex(mi); end);
                if type(pi) == 'number' then v.pet = pi > 0; end
            end
        end
        if player then
            local sj = try(function() return player:GetSubJob(); end);
            if type(sj) == 'number' and sj >= 1 and sj <= 22 then v.subjob = jobs[sj + 1]; end
            v.level = try(function() return player:GetMainJobLevel(); end);
            v.mpMax = try(function() return player:GetMPMax(); end);
            v.pettp = try(function() return player:GetPetTP(); end);
        end
        if party then
            v.mpNow = try(function() return party:GetMemberMP(0); end);
            local n = 0;
            for i = 0, 5 do
                local active = try(function() return party:GetMemberIsActive(i); end);
                if active == true or (type(active) == 'number' and active ~= 0) then n = n + 1; end
            end
            v.party = n > 0 and n or nil;
            local mi = try(function() return party:GetMemberTargetIndex(0); end);
            if entity and type(mi) == 'number' and mi > 0 then
                local pi = try(function() return entity:GetPetTargetIndex(mi); end);
                if type(pi) == 'number' and pi > 0 then v.pethp = try(function() return entity:GetHPPercent(pi); end); end
            end
        end
        v.weapon = try(function()
            local eq = inventory:GetEquippedItem(0);
            local index = eq and tonumber(eq.Index);
            if not index or index == 0 then return nil; end
            local it = inventory:GetContainerItem(math.floor(index / 256) % 256, index % 256);
            local res = it and resources:GetItemById(it.Id);
            return res and res.Name and (res.Name[1] or res.Name[0]);
        end);
        if target and entity then
            local ti = try(function() return target:GetTargetIndex(0); end);
            if type(ti) == 'number' and ti > 0 then
                local tn = try(function() return entity:GetName(ti); end);
                if type(tn) == 'string' and tn ~= '' then v.target = tn; end
                v.thp = try(function() return entity:GetHPPercent(ti); end);
                local d2 = try(function() return entity:GetDistance(ti); end);
                if type(d2) == 'number' and d2 >= 0 then v.dist = math.floor(math.sqrt(d2) * 10 + 0.5) / 10; end
            end
        end
    end
    for _, k in ipairs({ 'hp', 'mp', 'tp', 'thp', 'level', 'mpMax', 'mpNow', 'pettp', 'pethp' }) do if type(v[k]) ~= 'number' then v[k] = nil; end end
    if type(v.weapon) ~= 'string' then v.weapon = nil; end
    if v.pethp == nil then v.pettp = nil; end
    state.liveCache = { t = now, v = v };
    return v;
end

-- One check per active condition: { label, ok, now }.
function state.condChecks(cond, live)
    local out = {};
    if type(cond) ~= 'table' then return out; end
    live = live or state.liveValues();
    local function add(label, ok, now) out[#out + 1] = { label = label, ok = ok == true, now = tostring(now) }; end
    -- v2.0.4: a condition this version does not know (or with a wrong value type) never
    -- counts as true - an unreadable rule must not turn into "always".
    for k, v in pairs(cond) do
        local kind = state.condKind(k);
        if not kind or (kind == 'num' and not tonumber(v)) or (kind ~= 'num' and type(v) ~= 'string') then
            add('Unknown or invalid condition: ' .. tostring(k), false, tostring(v));
            return out;
        end
    end
    if cond.countMin ~= nil and not cond.countBuff then
        add('Buff stacks without a buff name', false, '-');
        return out;
    end
    if cond.weather and cond.weather ~= 'Any' then
        add('Weather: ' .. state.weatherLabel(cond.weather), state.weatherMatches(cond.weather), state.weatherText());
    end
    if cond.day and cond.day ~= 'Any' then
        local d = state.vana();
        add('Day: ' .. cond.day, state.dayNames[d] == cond.day, state.dayNames[d]);
    end
    if cond.tod and cond.tod ~= 'Any' then
        local _, h = state.vana();
        local isDay = h >= 6 and h < 18;
        add('Time: ' .. cond.tod, (cond.tod:find('^Day') and isDay) or (cond.tod:find('^Night') and not isDay),
            ('%02d:00'):format(h));
    end
    local function range(key, label, value, below)
        local limit = tonumber(cond[key]);
        if limit then
            local ok = value ~= nil and ((below and value < limit) or (not below and value > limit));
            add(('%s %s %s'):format(label, below and '<' or '>', tostring(limit)), ok, value == nil and 'unknown' or value);
        end
    end
    range('hpBelow', 'HP%', live.hp, true);  range('hpAbove', 'HP%', live.hp, false);
    range('mpBelow', 'MP%', live.mp, true);  range('mpAbove', 'MP%', live.mp, false);
    range('tpBelow', 'TP', live.tp, true);   range('tpAbove', 'TP', live.tp, false);
    if cond.subjob and cond.subjob ~= 'Any' then
        add('Subjob: ' .. cond.subjob, live.subjob == cond.subjob, live.subjob or 'unknown');
    end
    if cond.pet and cond.pet ~= 'Any' then
        add('Pet: ' .. cond.pet, (cond.pet == 'Active' and live.pet == true) or (cond.pet == 'None' and live.pet == false),
            live.pet == nil and 'unknown' or (live.pet and 'active' or 'none'));
    end
    if type(cond.zone) == 'string' and cond.zone ~= '' then
        add('Zone contains "' .. cond.zone .. '"',
            live.zone ~= nil and live.zone:lower():find(cond.zone:lower(), 1, true) ~= nil, live.zone or 'unknown');
    end
    if type(cond.target) == 'string' and cond.target ~= '' then
        add('Target contains "' .. cond.target .. '"',
            live.target ~= nil and live.target:lower():find(cond.target:lower(), 1, true) ~= nil, live.target or 'no target');
    end
    -- v1.6.0 conditions ------------------------------------------------------
    range('thpBelow', 'Target HP%', live.thp, true);  range('thpAbove', 'Target HP%', live.thp, false);
    range('distBelow', 'Distance', live.dist, true);  range('distAbove', 'Distance', live.dist, false);
    range('lvlBelow', 'Level', live.level, true);
    if type(cond.mode) == 'string' and cond.mode ~= '' then
        local mname, mval = cond.mode:match('^(.-)=(.*)$');
        local cur = mname and state.modeGet(current_job(), mname) or nil;
        add('Mode ' .. (mname or '?') .. ' = ' .. (mval or '?'), cur ~= nil and mval ~= nil and cur:lower() == mval:lower(), cur or 'mode missing');
    end
    if type(cond.buff) == 'string' and cond.buff ~= '' then
        local names = state.activeBuffNames();
        add('Buff active: ' .. cond.buff, names ~= nil and state.hasBuffName(names, cond.buff), names and state.buffListText(names) or 'unknown');
    end
    if type(cond.nobuff) == 'string' and cond.nobuff ~= '' then
        local names = state.activeBuffNames();
        add('Buff missing: ' .. cond.nobuff, names ~= nil and not state.hasBuffName(names, cond.nobuff), names and state.buffListText(names) or 'unknown');
    end
    -- v1.7.0 conditions -------------------------------------------------------
    if cond.moonPhase and cond.moonPhase ~= 'Any' then
        local phase, pct = state.moon();
        add('Moon: ' .. cond.moonPhase, phase == cond.moonPhase, ('%s %d%%'):format(phase, pct));
    end
    if cond.moonBelow ~= nil or cond.moonAbove ~= nil then
        local _, pct = state.moon();
        range('moonBelow', 'Moon %', pct, true); range('moonAbove', 'Moon %', pct, false);
    end
    local hf, ht = tonumber(cond.hourFrom), tonumber(cond.hourTo);
    if hf or ht then
        local _, h = state.vana();
        hf, ht = hf or 0, ht or 24;
        local inside;
        if hf <= ht then inside = h >= hf and h < ht; else inside = h >= hf or h < ht; end
        add(('Hour %02d:00 - %02d:00'):format(hf, ht), inside, ('%02d:00'):format(h));
    end
    if cond.actTarget and cond.actTarget ~= 'Any' then
        local kind = state.targetKind(state.curTargetIndex);
        add('Action target: ' .. cond.actTarget, kind == cond.actTarget, kind or 'no action');
    end
    if cond.mppAfterBelow ~= nil then
        local after;
        if state.curMpCost and live.mpNow and live.mpMax and live.mpMax > 0 then
            after = math.floor((live.mpNow - state.curMpCost) * 100 / live.mpMax);
        end
        range('mppAfterBelow', 'MP% after cast', after, true);
    end
    if type(cond.weapon) == 'string' and cond.weapon ~= '' then
        add('Main weapon contains "' .. cond.weapon .. '"',
            live.weapon ~= nil and live.weapon:lower():find(cond.weapon:lower(), 1, true) ~= nil, live.weapon or 'none');
    end
    if type(cond.countBuff) == 'string' and cond.countBuff ~= '' then
        local n = state.buffCount(cond.countBuff);
        local need = tonumber(cond.countMin) or 1;
        add(('Buff "%s" at least %d'):format(cond.countBuff, need), n ~= nil and n >= need, n == nil and 'unknown' or n);
    end
    range('partyBelow', 'Party members', live.party, true);  range('partyAbove', 'Party members', live.party, false);
    range('petHpBelow', 'Pet HP%', live.pethp, true);  range('petHpAbove', 'Pet HP%', live.pethp, false);
    range('petTpAbove', 'Pet TP', live.pettp, false);
    if cond.elem and cond.elem ~= 'Any' then
        local el = state.curElement;
        local wid = state.currentWeather();
        local welem = (wid and wid >= 4) and state.weatherNames[wid] or nil;
        local delem = state.dayElements[(state.vana())];
        local ok = el ~= nil and (((cond.elem == 'Weather or day' or cond.elem == 'Weather') and welem == el)
            or ((cond.elem == 'Weather or day' or cond.elem == 'Day') and delem == el));
        add('Element matches ' .. cond.elem:lower(), ok, ('%s / weather %s / day %s'):format(el or 'no element', welem or 'none', delem or '?'));
    end
    return out;
end

-- v1.6.0: active buffs by name (lower case), cached briefly.
function state.activeBuffNames()
    local now = os.clock();
    local c = state.buffNameCache;
    if c and now - c.t < 0.25 then return c.names; end
    local ids = live_buffs();
    local names;
    if ids then
        names = {};
        for id in pairs(ids) do
            local ok, n = pcall(function() return resources:GetString('buffs.names', id); end);
            names[#names + 1] = { id = id, name = (ok and type(n) == 'string' and n ~= '') and n:lower() or ('#' .. id) };
        end
    end
    state.buffNameCache = { t = now, names = names };
    return names;
end

function state.hasBuffName(names, want)
    want = tostring(want or ''):lower():match('^%s*(.-)%s*$');
    local wantId = tonumber(want);
    for _, b in ipairs(names) do
        if b.name == want or (wantId and b.id == wantId) then return true; end
    end
    return false;
end

function state.buffListText(names)
    local parts = {};
    for i, b in ipairs(names) do
        if i > 6 then parts[#parts + 1] = '...'; break; end
        parts[#parts + 1] = b.name;
    end
    return #parts > 0 and table.concat(parts, ', ') or 'no buffs';
end

-- v1.6.0 MODES --------------------------------------------------------------
-- A mode is a named switch with a list of values (e.g. Accuracy: Normal/Mid/High).
-- The definitions are saved per job; the current value lives in memory only and
-- starts at the first value after a reload.
function state.modeList(job)
    local cfg = state.defaults[job];
    return (type(cfg) == 'table' and type(cfg.Modes) == 'table') and cfg.Modes or {};
end

function state.modeFind(job, name)
    name = tostring(name or ''):lower();
    for i, m in ipairs(state.modeList(job)) do
        if type(m) == 'table' and type(m.name) == 'string' and m.name:lower() == name then return m, i; end
    end
end

function state.modeGet(job, name)
    local m = state.modeFind(job, name);
    if not m or type(m.values) ~= 'table' or #m.values == 0 then return nil; end
    local jv = state.modeValues and state.modeValues[job];
    local v = jv and jv[m.name:lower()];
    for _, x in ipairs(m.values) do if x == v then return v; end end
    return m.values[1];
end

-- value nil = next value. Returns mode name and new value, or nil.
function state.modeSet(job, name, value)
    local m = state.modeFind(job, name);
    if not m or type(m.values) ~= 'table' or #m.values == 0 then return nil; end
    local cur = state.modeGet(job, m.name);
    local new;
    if value == nil or value == '' then
        for i, x in ipairs(m.values) do if x == cur then new = m.values[(i % #m.values) + 1]; break; end end
        new = new or m.values[1];
    else
        for _, x in ipairs(m.values) do if x:lower() == tostring(value):lower() then new = x; break; end end
        if not new then return nil; end
    end
    state.modeValues = state.modeValues or {};
    state.modeValues[job] = state.modeValues[job] or {};
    state.modeValues[job][m.name:lower()] = new;
    state.lastDefault, state.defaultNameCache, state.liveCache = nil, nil, nil;
    state.log('MODE ' .. m.name .. ' = ' .. new);
    return m.name, new;
end

function state.modesText(job)
    local parts = {};
    for _, m in ipairs(state.modeList(job)) do
        if type(m) == 'table' and m.name then parts[#parts + 1] = m.name .. ': ' .. tostring(state.modeGet(job, m.name)); end
    end
    return table.concat(parts, '  |  ');
end

function state.modeChoices(job)
    local list = { 'Any' };
    for _, m in ipairs(state.modeList(job)) do
        if type(m) == 'table' and type(m.values) == 'table' then
            for _, v in ipairs(m.values) do list[#list + 1] = m.name .. '=' .. v; end
        end
    end
    return list;
end

function state.drawModes()
    local gold, dim, good = { 0.96, 0.79, 0.49, 1.0 }, { 0.62, 0.72, 0.84, 1.0 }, { 0.55, 0.88, 0.55, 1.0 };
    local job = current_job();
    if job == 'Unknown' then imgui.Text('Waiting for main job detection.'); return; end
    imgui.TextWrapped('A mode is your own switch, for example "Accuracy" with the values Normal, Mid and High. Change it with a click or a macro, then use it as a condition in SITUATIONS (condition "Mode"). This replaces the variables that LuAshitacast users write in Lua.');
    imgui.TextColored(dim, 'Modes start at their first value after a reload or job change.');
    imgui.Spacing();
    local list = state.modeList(job);
    if #list == 0 then imgui.TextColored(dim, 'No modes for ' .. job .. ' yet. Create one below.'); end
    for i, m in ipairs(list) do
        if type(m) == 'table' and type(m.values) == 'table' then
            local cur = state.modeGet(job, m.name);
            imgui.TextColored(gold, m.name);
            imgui.SameLine();
            for k, v in ipairs(m.values) do
                local active = v == cur;
                imgui.PushStyleColor(21, active and { 0.26, 0.33, 0.16, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
                if imgui.Button(v .. '##gm_mode_' .. i .. '_' .. k) then state.modeSet(job, m.name, v); end
                imgui.PopStyleColor(1);
                imgui.SameLine();
            end
            if state.modeConfirm == job .. ':' .. m.name then
                if imgui.Button('CONFIRM DELETE##gm_mode_del_' .. i) then
                    local removed = table.remove(list, i);
                    if not state.saveOrRevert() then table.insert(list, i, removed); end
                    state.modeConfirm = nil; state.lastDefault = nil;
                    break;
                end
                imgui.SameLine();
                if imgui.Button('CANCEL##gm_mode_cancel_' .. i) then state.modeConfirm = nil; end
            elseif imgui.Button('DELETE##gm_mode_ask_' .. i) then
                state.modeConfirm = job .. ':' .. m.name;
            end
            imgui.TextColored(dim, ('   Macro:  /gm mode %s     or     /gm mode %s %s'):format(m.name, m.name, m.values[#m.values]));
        end
    end
    imgui.Spacing(); imgui.Separator(); imgui.Spacing();
    local f = state.modeForm or { name = { '' }, values = { '' } };
    state.modeForm = f;
    imgui.TextColored(gold, 'NEW MODE');
    imgui.PushItemWidth(300);
    imgui.InputText('Name (letters, digits, - _)##gm_mode_name', f.name, 24);
    imgui.InputText('Values, separated by commas##gm_mode_values', f.values, 200);
    imgui.PopItemWidth();
    imgui.TextColored(dim, 'Example:  Name = Accuracy     Values = Normal, Mid, High');
    if imgui.Button('ADD MODE##gm_mode_add', { 160, 28 }) then
        local name = (f.name[1] or ''):match('^%s*(.-)%s*$');
        local values, seen = {}, {};
        for part in tostring(f.values[1] or ''):gmatch('[^,]+') do
            local v = part:match('^%s*(.-)%s*$');
            if v ~= '' and #v <= 32 and not seen[v:lower()] then seen[v:lower()] = true; values[#values + 1] = v; end
        end
        if name == '' or #name > 24 or not name:match('^[%w_%-]+$') then
            state.status = 'Mode name: 1-24 letters, digits, - or _ (no spaces).';
        elseif #values < 2 or #values > 12 then
            state.status = 'A mode needs 2 to 12 different values.';
        elseif state.modeFind(job, name) then
            state.status = 'A mode with this name already exists.';
        elseif #list >= 20 then
            state.status = 'At most 20 modes per job.';
        else
            if type(state.defaults[job]) ~= 'table' then state.defaults[job] = {}; end
            local cfg = state.defaults[job];
            if type(cfg.Modes) ~= 'table' then cfg.Modes = {}; end
            cfg.Modes[#cfg.Modes + 1] = { name = name, values = values };
            if state.saveOrRevert() then
                state.status = 'Mode ' .. name .. ' created.';
                f.name[1], f.values[1] = '', '';
            else
                cfg.Modes[#cfg.Modes] = nil;
            end
        end
    end
    local active = state.modesText(job);
    if active ~= '' then imgui.Spacing(); imgui.TextColored(good, 'Now: ' .. active); end
end

-- v1.7.0: a rule matches when ALL its conditions are true, or ANY of them with logic = 'any'.
function state.ruleMatch(rule, live)
    local checks = state.condChecks(rule.cond, live);
    if rule.logic == 'any' and #checks > 0 then
        for _, c in ipairs(checks) do if c.ok then return true; end end
        return false;
    end
    for _, c in ipairs(checks) do if not c.ok then return false; end end
    return true;
end

-- Moon phase and percent, same 84-day cycle as LuAshitacast's tables.
function state.moon()
    local raw = state.memTime();
    local day = raw and math.floor(raw / 3456) or math.floor((os.time() - 1009810800) * 25 / 86400);
    local i = (day + 26) % 84;
    local pct = math.floor(math.abs(i - 42) * 100 / 42 + 0.5);
    local phase;
    if i <= 2 or i >= 80 then phase = 'Full Moon';
    elseif i <= 16 then phase = 'Waning Gibbous';
    elseif i <= 24 then phase = 'Last Quarter';
    elseif i <= 37 then phase = 'Waning Crescent';
    elseif i <= 44 then phase = 'New Moon';
    elseif i <= 57 then phase = 'Waxing Crescent';
    elseif i <= 65 then phase = 'First Quarter';
    else phase = 'Waxing Gibbous'; end
    return phase, pct;
end

-- How often a buff is active right now (e.g. runes: Ignis x3).
function state.buffCount(want)
    want = tostring(want or ''):lower():match('^%s*(.-)%s*$');
    local wantId = tonumber(want);
    local ok, n = pcall(function()
        local player = AshitaCore:GetMemoryManager():GetPlayer();
        local buffs = player:GetBuffs();
        local ids = {};
        if type(buffs) == 'table' then
            for _, v in pairs(buffs) do ids[#ids + 1] = tonumber(v); end
        else
            for slot = 0, 31 do
                local good, v = pcall(function() return buffs[slot]; end);
                if good then ids[#ids + 1] = tonumber(v); end
            end
        end
        local count = 0;
        for _, id in ipairs(ids) do
            if id and id > 0 and id ~= 255 and id < 65535 then
                if wantId and id == wantId then count = count + 1;
                elseif not wantId then
                    local nm = resources:GetString('buffs.names', id);
                    if type(nm) == 'string' and nm:lower() == want then count = count + 1; end
                end
            end
        end
        return count;
    end);
    if ok then return n; end
    return nil;
end

function state.condMatch(cond, live)
    for _, check in ipairs(state.condChecks(cond, live)) do
        if not check.ok then return false; end
    end
    return true;
end

function state.condText(cond)
    local parts = {};
    for _, check in ipairs(state.condChecks(cond, {})) do parts[#parts + 1] = check.label; end
    return #parts > 0 and table.concat(parts, ', ') or 'always';
end

-- Best matching situation rule. `accept(rule)` decides whether the trigger and
-- name fit. Highest priority wins, then more conditions, then a specific name.
function state.pickSituation(job, accept)
    local cfg = state.defaults[job];
    local list = type(cfg) == 'table' and cfg.Situations or nil;
    if type(list) ~= 'table' then return nil; end
    local live = state.liveValues();
    local best, bestScore;
    for _, rule in ipairs(list) do
        if type(rule) == 'table' and rule.enabled ~= false and type(rule.set) == 'string'
            and state.sets[rule.set] and state.setUsable(rule.set, job) and accept(rule) and state.ruleMatch(rule, live) then
            -- v2.0.4: count real conditions (an hour range is one condition, not two fields).
            local n = #state.condChecks(rule.cond, live);
            local named = type(rule.name) == 'string' and rule.name ~= '' and rule.name ~= '*';
            local score = (tonumber(rule.priority) or 0) * 1000 + n * 10 + (named and 5 or 0);
            if not bestScore or score > bestScore then best, bestScore = rule, score; end
        end
    end
    if not best then return nil; end
    return { set = best.set, situation = true, enabled = true, job = job, trigger = best.trigger, name = best.name,
        late = best.late == true, interim = best.interim, rule = best };
end

function state.situationForState(job, combat)
    return state.pickSituation(job, function(rule)
        return rule.trigger == combat or rule.trigger == 'Any state';
    end);
end

function state.situationForAction(job, kind, name, phase, group)
    local trigger = kind == 'Spell' and ('Spell ' .. tostring(phase or 'Precast')) or kind;
    if kind == 'Ranged' then trigger = phase == 'Midcast' and 'Ranged Midshot' or 'Ranged Preshot'; end
    local lname = type(name) == 'string' and name:lower() or '';
    local lgroup = type(group) == 'string' and group:lower() or nil;
    return state.pickSituation(job, function(rule)
        if rule.trigger ~= trigger then return false; end
        local rn = type(rule.name) == 'string' and rule.name:lower() or '';
        return rn == '' or rn == '*' or rn == lname or (lgroup ~= nil and rn == lgroup);
    end);
end

function state.envText(live)
    live = live or state.liveValues(true);
    local d, h = state.vana();
    return ('Weather: %s   |   Day: %s (%02d:00 Vana\'diel, %s)\nHP %s%%   MP %s%%   TP %s   |   Subjob: %s   |   Pet: %s\nZone: %s   |   Target: %s'):format(
        state.weatherText(), state.dayNames[d], h, tostring(state.clockSource or '?'),
        tostring(live.hp or '?'), tostring(live.mp or '?'), tostring(live.tp or '?'),
        tostring(live.subjob or '?'), live.pet == nil and '?' or (live.pet and 'yes' or 'no'),
        tostring(live.zone or '?'), tostring(live.target or '-'));
end
-- END-LOGIC

function state.sitReset()
    state.sitForm = { index = nil, trigger = 'Engaged', name = { '' }, set = '', priority = { '0' },
        weather = 'Any', day = 'Any', tod = 'Any', subjob = 'Any', pet = 'Any',
        hpBelow = { '' }, hpAbove = { '' }, mpBelow = { '' }, mpAbove = { '' }, tpBelow = { '' }, tpAbove = { '' },
        zone = { '' }, target = { '' },
        elem = 'Any', mode = 'Any', buff = { '' }, nobuff = { '' },
        thpBelow = { '' }, thpAbove = { '' }, distBelow = { '' }, distAbove = { '' }, lvlBelow = { '' },
        moonPhase = 'Any', actTarget = 'Any', moonBelow = { '' }, moonAbove = { '' }, hourFrom = { '' }, hourTo = { '' },
        mppAfterBelow = { '' }, countMin = { '' }, partyBelow = { '' }, partyAbove = { '' },
        petHpBelow = { '' }, petHpAbove = { '' }, petTpAbove = { '' }, weapon = { '' }, countBuff = { '' },
        anyLogic = { false }, late = { false }, interim = '', shown = {} };
end
state.sitNumberKeys = { 'hpBelow', 'hpAbove', 'mpBelow', 'mpAbove', 'tpBelow', 'tpAbove',
    'thpBelow', 'thpAbove', 'distBelow', 'distAbove', 'lvlBelow',
    'moonBelow', 'moonAbove', 'hourFrom', 'hourTo', 'mppAfterBelow', 'countMin', 'partyBelow', 'partyAbove',
    'petHpBelow', 'petHpAbove', 'petTpAbove' };
state.sitChoiceKeys = { 'weather', 'day', 'tod', 'subjob', 'pet', 'elem', 'mode', 'moonPhase', 'actTarget' };
state.sitTextKeys = { 'zone', 'target', 'buff', 'nobuff', 'weapon', 'countBuff' };
state.moonOptions = { 'Any', 'New Moon', 'Waxing Crescent', 'First Quarter', 'Waxing Gibbous', 'Full Moon',
    'Waning Gibbous', 'Last Quarter', 'Waning Crescent' };
state.actTargetOptions = { 'Any', 'Self', 'Ally / player', 'Enemy / NPC' };
-- v2.0.4: 'num' | 'choice' | 'text' for every known condition key, nil for unknown keys.
function state.condKind(key)
    if not state.condKinds then
        state.condKinds = {};
        for _, k in ipairs(state.sitNumberKeys) do state.condKinds[k] = 'num'; end
        for _, k in ipairs(state.sitChoiceKeys) do state.condKinds[k] = 'choice'; end
        for _, k in ipairs(state.sitTextKeys) do state.condKinds[k] = 'text'; end
    end
    return state.condKinds[key];
end

function state.sitLoad(index, rule)
    state.sitReset();
    local f, c = state.sitForm, type(rule.cond) == 'table' and rule.cond or {};
    f.index, f.trigger, f.set = index, rule.trigger, rule.set;
    f.ref = rule; -- v2.0.4: the exact rule being edited
    f.name[1] = rule.name or '';
    f.priority[1] = tostring(rule.priority or 0);
    for _, key in ipairs(state.sitChoiceKeys) do f[key] = c[key] ~= nil and tostring(c[key]) or 'Any'; end
    for _, key in ipairs(state.sitNumberKeys) do
        f[key][1] = c[key] ~= nil and tostring(c[key]) or '';
    end
    for _, key in ipairs(state.sitTextKeys) do f[key][1] = c[key] ~= nil and tostring(c[key]) or ''; end
    f.anyLogic[1] = rule.logic == 'any';
    f.late[1] = rule.late == true;
    f.interim = rule.interim or '';
    -- v2.0.4: conditions this version cannot edit are kept unchanged when saving.
    f.extra = {};
    local known = {};
    for _, list in ipairs({ state.sitChoiceKeys, state.sitNumberKeys, state.sitTextKeys }) do
        for _, key in ipairs(list) do known[key] = true; end
    end
    for k, v in pairs(c) do if not known[k] then f.extra[k] = v; end end
    -- v2.0.0: show exactly the conditions this rule uses.
    for _, cc in ipairs(state.sitCatalog) do
        local used = false;
        for _, k in ipairs(cc.keys) do if c[k] ~= nil and c[k] ~= 'Any' and c[k] ~= '' then used = true; end end
        if used then f.shown[#f.shown + 1] = cc.id; end
    end
end

function state.sitBuild()
    local f = state.sitForm;
    if f.set == '' or not state.sets[f.set] then return nil, 'Choose a set first.'; end
    local rule = { trigger = f.trigger, set = f.set, enabled = true, cond = {} };
    local isAction = f.trigger:find('^Weaponskill') or f.trigger:find('^Job') or f.trigger:find('^Pet') or f.trigger:find('^Spell')
        or f.trigger:find('^Ranged') or f.trigger:find('^Item');
    local name = (f.name[1] or ''):match('^%s*(.-)%s*$');
    if f.trigger:find('^Ranged') then name = ''; end
    if isAction then rule.name = name ~= '' and name or '*'; end
    local prio = (f.priority[1] or ''):match('^%s*(.-)%s*$');
    rule.priority = prio == '' and 0 or tonumber(prio);
    if not rule.priority then return nil, 'Priority must be a number.'; end
    for _, key in ipairs(state.sitChoiceKeys) do
        if f[key] ~= 'Any' then rule.cond[key] = f[key]; end
    end
    for _, key in ipairs(state.sitNumberKeys) do
        local text = (f[key][1] or ''):match('^%s*(.-)%s*$');
        if text ~= '' then
            local n = tonumber(text);
            if not n then return nil, key .. ' must be a number.'; end
            rule.cond[key] = n;
        end
    end
    for _, key in ipairs(state.sitTextKeys) do
        local text = (f[key][1] or ''):match('^%s*(.-)%s*$');
        if text ~= '' then rule.cond[key] = text:sub(1, 60); end
    end
    for k, v in pairs(f.extra or {}) do if rule.cond[k] == nil then rule.cond[k] = v; end end
    for _, key in ipairs({ 'hourFrom', 'hourTo' }) do
        local v = rule.cond[key];
        if v ~= nil and (v < 0 or v > 24 or v ~= math.floor(v)) then return nil, 'Hours must be whole numbers from 0 to 24.'; end
    end
    if rule.cond.countMin ~= nil and not rule.cond.countBuff then return nil, 'Enter the buff name for "Buff stacks".'; end
    -- v2.0.4: every added condition needs a value, otherwise the rule would match always.
    for _, id in ipairs(f.shown or {}) do
        for _, cc in ipairs(state.sitCatalog or {}) do
            if cc.id == id then
                local has = false;
                for _, k in ipairs(cc.keys) do if rule.cond[k] ~= nil then has = true; end end
                if not has then return nil, 'Enter a value for "' .. cc.label .. '" or remove it with X.'; end
            end
        end
    end
    if f.anyLogic[1] then rule.logic = 'any'; end
    if f.trigger == 'Spell Midcast' and f.late[1] then
        rule.late = true;
        if f.interim ~= '' and state.sets[f.interim] then rule.interim = f.interim; end
    end
    return rule;
end

function state.pick(label, current, options)
    local picked;
    if imgui.BeginCombo(label, current) then
        for _, option in ipairs(options) do
            if imgui.Selectable(option, option == current) then picked = option; end
        end
        imgui.EndCombo();
    end
    return picked;
end

-- v2.0.0 SITUATIONS -----------------------------------------------------------------
-- Conditions are added one by one from groups; only added ones are shown.
state.sitCatalog = {
    { id = 'hpBelow', group = 'Me', label = 'My HP % below', keys = { 'hpBelow' }, kind = 'num' },
    { id = 'hpAbove', group = 'Me', label = 'My HP % above', keys = { 'hpAbove' }, kind = 'num' },
    { id = 'mpBelow', group = 'Me', label = 'My MP % below', keys = { 'mpBelow' }, kind = 'num' },
    { id = 'mpAbove', group = 'Me', label = 'My MP % above', keys = { 'mpAbove' }, kind = 'num' },
    { id = 'tpBelow', group = 'Me', label = 'My TP below', keys = { 'tpBelow' }, kind = 'num' },
    { id = 'tpAbove', group = 'Me', label = 'My TP above', keys = { 'tpAbove' }, kind = 'num' },
    { id = 'mppAfterBelow', group = 'Me', label = 'MP % after this spell below', keys = { 'mppAfterBelow' }, kind = 'num' },
    { id = 'lvlBelow', group = 'Me', label = 'My level below (sync)', keys = { 'lvlBelow' }, kind = 'num' },
    { id = 'subjob', group = 'Me', label = 'My subjob is', keys = { 'subjob' }, kind = 'choice' },
    { id = 'buff', group = 'Me', label = 'Buff active', keys = { 'buff' }, kind = 'text' },
    { id = 'nobuff', group = 'Me', label = 'Buff missing', keys = { 'nobuff' }, kind = 'text' },
    { id = 'countBuff', group = 'Me', label = 'Buff stacks', keys = { 'countBuff', 'countMin' }, kind = 'stacks' },
    { id = 'weapon', group = 'Me', label = 'Main weapon contains', keys = { 'weapon' }, kind = 'text' },
    { id = 'thpBelow', group = 'Target', label = 'Target HP % below', keys = { 'thpBelow' }, kind = 'num' },
    { id = 'thpAbove', group = 'Target', label = 'Target HP % above', keys = { 'thpAbove' }, kind = 'num' },
    { id = 'distBelow', group = 'Target', label = 'Distance below', keys = { 'distBelow' }, kind = 'num' },
    { id = 'distAbove', group = 'Target', label = 'Distance above', keys = { 'distAbove' }, kind = 'num' },
    { id = 'target', group = 'Target', label = 'Target name contains', keys = { 'target' }, kind = 'text' },
    { id = 'actTarget', group = 'Target', label = 'Action is used on', keys = { 'actTarget' }, kind = 'choice' },
    { id = 'weather', group = 'Weather & Day', label = 'Weather is', keys = { 'weather' }, kind = 'weather' },
    { id = 'day', group = 'Weather & Day', label = 'Day is', keys = { 'day' }, kind = 'choice' },
    { id = 'elem', group = 'Weather & Day', label = 'Spell element matches', keys = { 'elem' }, kind = 'choice' },
    { id = 'tod', group = 'Time & Moon', label = 'Time of day', keys = { 'tod' }, kind = 'choice' },
    { id = 'hours', group = 'Time & Moon', label = 'Vana\'diel hours', keys = { 'hourFrom', 'hourTo' }, kind = 'hours' },
    { id = 'moonPhase', group = 'Time & Moon', label = 'Moon phase is', keys = { 'moonPhase' }, kind = 'choice' },
    { id = 'moonBelow', group = 'Time & Moon', label = 'Moon % below', keys = { 'moonBelow' }, kind = 'num' },
    { id = 'moonAbove', group = 'Time & Moon', label = 'Moon % above', keys = { 'moonAbove' }, kind = 'num' },
    { id = 'pet', group = 'Pet', label = 'Pet is', keys = { 'pet' }, kind = 'choice' },
    { id = 'petHpBelow', group = 'Pet', label = 'Pet HP % below', keys = { 'petHpBelow' }, kind = 'num' },
    { id = 'petHpAbove', group = 'Pet', label = 'Pet HP % above', keys = { 'petHpAbove' }, kind = 'num' },
    { id = 'petTpAbove', group = 'Pet', label = 'Pet TP above', keys = { 'petTpAbove' }, kind = 'num' },
    { id = 'partyBelow', group = 'Party & Zone', label = 'Party members below', keys = { 'partyBelow' }, kind = 'num' },
    { id = 'partyAbove', group = 'Party & Zone', label = 'Party members above', keys = { 'partyAbove' }, kind = 'num' },
    { id = 'zone', group = 'Party & Zone', label = 'Zone name contains', keys = { 'zone' }, kind = 'text' },
    { id = 'mode', group = 'Mode', label = 'Mode is', keys = { 'mode' }, kind = 'choice' },
};
state.sitGroups = { 'Me', 'Target', 'Weather & Day', 'Time & Moon', 'Pet', 'Party & Zone', 'Mode' };
state.sitTriggerText = {
    ['Idle'] = 'When I am Idle', ['Engaged'] = 'When I am Engaged', ['Resting'] = 'When I am Resting', ['Any state'] = 'Any time',
    ['Weaponskill'] = 'When I use the weaponskill', ['Job Ability'] = 'When I use the ability', ['Pet Ability'] = 'When I give the pet command',
    ['Spell Precast'] = 'When I start casting', ['Spell Midcast'] = 'While I cast', ['Ranged Preshot'] = 'When I start a ranged attack',
    ['Ranged Midshot'] = 'While my ranged attack flies', ['Item'] = 'When I use the item', ['Pet Action'] = 'When my pet uses',
};

function state.sitChoiceOptions(key, job)
    if key == 'subjob' then
        local list = { 'Any' };
        for k = 2, #jobs do list[#list + 1] = jobs[k]; end
        return list;
    end
    if key == 'mode' then return state.modeChoices(job); end
    return ({ weather = state.weatherOptions, day = state.dayOptions, tod = state.todOptions, pet = state.petOptions,
        elem = state.elemOptions, moonPhase = state.moonOptions, actTarget = state.actTargetOptions })[key] or { 'Any' };
end

-- The rule as short lines of a sentence.
function state.sitSentence(rule)
    local when = state.sitTriggerText[rule.trigger] or ('When ' .. tostring(rule.trigger));
    if rule.name and rule.name ~= '' then when = when .. ' ' .. (rule.name == '*' and 'anything' or ('"' .. rule.name .. '"')); end
    local lines = { when };
    local checks = state.condChecks(rule.cond);
    for i, c in ipairs(checks) do
        lines[#lines + 1] = ((i == 1) and 'and ' or (rule.logic == 'any' and 'or ' or 'and ')) .. c.label;
    end
    lines[#lines + 1] = 'wear ' .. tostring(rule.set) .. (rule.late and ' (late midcast)' or '');
    return lines;
end

function state.sitImportance(prio)
    prio = tonumber(prio) or 0;
    if prio == -10 then return 'Low'; elseif prio == 0 then return 'Normal'; elseif prio == 10 then return 'High'; end
    return nil;
end

function state.drawSitCondition(cc, f, job, live, width)
    local dim, good, bad = { 0.62, 0.72, 0.84, 1.0 }, { 0.44, 0.82, 0.48, 1.0 }, { 0.91, 0.47, 0.44, 1.0 };
    imgui.Text(cc.label);
    imgui.SameLine(230);
    local inputW = math.max(120, width - 420);
    imgui.PushItemWidth(cc.kind == 'num' and 90 or inputW);
    local k1 = cc.keys[1];
    if cc.kind == 'weather' then
        -- v2.0.1: one toggle per element, several at once; "double only" for all of them.
        imgui.PopItemWidth(); imgui.PushItemWidth(90);
        imgui.NewLine(); -- buttons get their own line so the row stays narrow
        local sel, double = state.weatherParse(f.weather);
        local changed = false;
        local function tog(label, key, id)
            imgui.PushStyleColor(21, sel[key] and { 0.54, 0.42, 0.21, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
            if imgui.SmallButton(label .. '##gm_sitw_' .. id) then sel[key] = not sel[key]; changed = true; end
            imgui.PopStyleColor(1);
        end
        for i, e in ipairs(state.weatherElements) do
            if i > 1 then imgui.SameLine(); end
            tog(e, e, e);
        end
        imgui.SameLine();
        tog('None', 'Clear', 'clear');
        imgui.SameLine();
        local d = { double };
        if imgui.Checkbox('double only##gm_sitw_double', d) then double = d[1]; changed = true; end
        if changed then f.weather = state.weatherBuild(sel, double); end
    elseif cc.kind == 'choice' then
        local opts = state.sitChoiceOptions(k1, job);
        if imgui.BeginCombo('##gm_sitc_' .. cc.id, f[k1]) then
            for _, o in ipairs(opts) do
                if o ~= 'Any' and imgui.Selectable(o .. '##gm_sitc_' .. cc.id .. o, o == f[k1]) then f[k1] = o; end
            end
            imgui.EndCombo();
        end
    elseif cc.kind == 'stacks' then
        imgui.PopItemWidth(); imgui.PushItemWidth(math.max(100, inputW - 120));
        imgui.InputText('##gm_sitc_cb', f.countBuff, 64);
        imgui.SameLine(); imgui.Text('at least'); imgui.SameLine();
        imgui.PopItemWidth(); imgui.PushItemWidth(60);
        imgui.InputText('##gm_sitc_cm', f.countMin, 8);
    elseif cc.kind == 'hours' then
        imgui.PopItemWidth(); imgui.PushItemWidth(60);
        imgui.Text('from'); imgui.SameLine();
        imgui.InputText('##gm_sitc_hf', f.hourFrom, 8);
        imgui.SameLine(); imgui.Text('to'); imgui.SameLine();
        imgui.InputText('##gm_sitc_ht', f.hourTo, 8);
    else
        imgui.InputText('##gm_sitc_' .. cc.id, f[k1], cc.kind == 'num' and 8 or 64);
    end
    imgui.PopItemWidth();
    -- Live check for just this condition
    local cond = {};
    for _, k in ipairs(cc.keys) do
        local v = f[k];
        if type(v) == 'table' then v = (v[1] or ''):match('^%s*(.-)%s*$'); end
        if v ~= nil and v ~= '' and v ~= 'Any' then
            if state.sitNumberKeysSet[k] then v = tonumber(v); end
            cond[k] = v;
        end
    end
    local checks = state.condChecks(cond, live);
    imgui.SameLine(width - 175);
    if #checks == 0 then
        imgui.TextColored(dim, 'enter a value');
    else
        local ok = true;
        for _, c in ipairs(checks) do if not c.ok then ok = false; end end
        local now = checks[1].now or '';
        if #now > 12 then now = now:sub(1, 11) .. '.'; end
        imgui.TextColored(ok and good or bad, ('now %s %s'):format(now, ok and 'yes' or 'no'));
    end
    imgui.SameLine(width - 40);
    if imgui.SmallButton('X##gm_sitc_del_' .. cc.id) then
        for _, k in ipairs(cc.keys) do
            if type(f[k]) == 'table' then f[k][1] = ''; else f[k] = 'Any'; end
        end
        for i, id in ipairs(f.shown) do if id == cc.id then table.remove(f.shown, i); break; end end
    end
end

function state.drawSituations()
    local gold, dim, good, bad, white = { 0.96, 0.79, 0.49, 1.0 }, { 0.62, 0.72, 0.84, 1.0 }, { 0.44, 0.82, 0.48, 1.0 },
        { 0.91, 0.47, 0.44, 1.0 }, { 0.87, 0.91, 0.95, 1.0 };
    local job = current_job();
    if job == 'Unknown' then imgui.Text('Waiting for main job detection.'); return; end
    if not state.sitForm then state.sitReset(); end
    local f = state.sitForm;
    f.shown = f.shown or {};
    -- v2.0.4: a draft belongs to one job and (when editing) to one exact rule. After a job
    -- change, a restore or a deletion elsewhere it is dropped instead of hitting another rule.
    do
        local c0 = state.defaults[job];
        local l0 = type(c0) == 'table' and type(c0.Situations) == 'table' and c0.Situations or {};
        if (f.job and f.job ~= job) or (f.index and l0[f.index] ~= f.ref) then
            state.sitReset(); state.sitConfirmDelete = nil;
            f = state.sitForm; f.shown = {};
        end
        f.job = job;
    end
    local live = state.liveValues(true);
    if not state.sitNumberKeysSet then
        state.sitNumberKeysSet = {};
        for _, k in ipairs(state.sitNumberKeys) do state.sitNumberKeysSet[k] = true; end
    end
    imgui.TextColored(dim, 'Now: ' .. state.envText(live));
    imgui.Spacing();

    local cfg = state.defaults[job];
    local list = type(cfg) == 'table' and type(cfg.Situations) == 'table' and cfg.Situations or {};
    local avail = imgui.GetContentRegionAvail();
    local aw = tonumber(type(avail) == 'table' and (avail.x or avail[1]) or avail) or 1100;
    local leftW = math.max(320, math.min(440, math.floor(aw * 0.36)));

    -- Left: my situations as sentences --------------------------------------
    imgui.BeginChild('gm_sit_list', { leftW, 0 }, ImGuiChildFlags_Borders);
    imgui.TextColored(gold, 'MY SITUATIONS');
    imgui.SameLine(leftW - 80);
    if imgui.Button('+ NEW##gm_sit_new', { 64, 0 }) then state.sitReset(); state.sitForm.trigger = 'Idle'; end
    imgui.TextColored(dim, 'The most important one wins when several match.');
    imgui.Spacing();
    if #list == 0 then imgui.TextColored(dim, 'No situations yet. Build one on the right.'); end
    local act = state.situationForState(job, combat_state() or 'Idle');
    for i, rule in ipairs(list) do
        local matches = state.ruleMatch(rule, live);
        local lines = state.sitSentence(rule);
        local editing = f.index == i;
        local off = rule.enabled == false;
        local holding = state.forceUntil and os.clock() < state.forceUntil;
        local active = not off and state.autoEquip and not holding and act ~= nil and act.rule == rule;
        imgui.PushStyleColor(3, editing and { 0.17, 0.13, 0.06, 1.0 } or active and { 0.07, 0.19, 0.12, 1.0 } or { 0.04, 0.09, 0.16, 1.0 }); -- ChildBg
        imgui.BeginChild('gm_sit_card_' .. i, { 0, 34 + 18 * #lines }, ImGuiChildFlags_Borders);
        local en = { not off };
        if imgui.Checkbox('##gm_sit_en_' .. i, en) then
            rule.enabled = en[1];
            if not state.saveOrRevert() then rule.enabled = not en[1]; end
            state.lastDefault = nil;
        end
        imgui.SameLine();
        -- v2.0.4: ACTIVE NOW only for the situation that is really worn right now.
        local tag = off and 'OFF' or editing and 'EDITING' or (active and 'ACTIVE NOW' or (matches and 'conditions met' or 'waiting'));
        imgui.TextColored(off and dim or editing and gold or (active and good or dim), tag);
        imgui.SameLine();
        imgui.TextColored(dim, '  ' .. (state.sitImportance(rule.priority) or ('priority ' .. tostring(rule.priority or 0))));
        imgui.SameLine(leftW - 70);
        if imgui.SmallButton('Edit##gm_sit_edit_' .. i) then state.sitLoad(i, rule); state.sitConfirmDelete = nil; end
        for li, line in ipairs(lines) do
            imgui.TextColored(off and dim or (li == #lines and gold or (li == 1 and white or dim)), line);
        end
        imgui.EndChild();
        imgui.PopStyleColor(1);
    end
    imgui.EndChild();
    imgui.SameLine();

    -- Right: builder ----------------------------------------------------------
    imgui.BeginChild('gm_sit_edit', { 0, 0 }, ImGuiChildFlags_Borders);
    local rw = math.max(420, aw - leftW - 30);
    imgui.TextColored(gold, f.index and ('EDIT SITUATION ' .. f.index) or 'NEW SITUATION');
    imgui.Spacing();
    local function step(n, title, hint)
        imgui.TextColored(gold, ('%d  %s'):format(n, title));
        if hint then imgui.SameLine(); imgui.TextColored(dim, '   ' .. hint); end
    end
    local function choice_button(label, on, id)
        imgui.PushStyleColor(21, on and { 0.54, 0.42, 0.21, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
        local c = imgui.Button(label .. '##' .. id);
        imgui.PopStyleColor(1);
        return c;
    end

    step(1, 'WHEN');
    for i, t in ipairs({ 'Idle', 'Engaged', 'Resting', 'Any state' }) do
        if i > 1 then imgui.SameLine(); end
        if choice_button(t, f.trigger == t, 'gm_sit_tr_' .. t) then f.trigger = t; end
    end
    for i, t in ipairs({ { 'Weaponskill', 'Weaponskill' }, { 'Job Ability', 'Ability' }, { 'Spell Precast', 'Spell start' }, { 'Spell Midcast', 'Spell midcast' } }) do
        if i > 1 then imgui.SameLine(); end
        if choice_button(t[2], f.trigger == t[1], 'gm_sit_tr_' .. t[1]) then f.trigger = t[1]; end
    end
    imgui.SameLine();
    imgui.PushItemWidth(170);
    local more = { 'Pet Ability', 'Pet Action', 'Ranged Preshot', 'Ranged Midshot', 'Item' };
    local isMore = false;
    for _, t in ipairs(more) do if t == f.trigger then isMore = true; end end
    if imgui.BeginCombo('##gm_sit_tr_more', isMore and f.trigger or 'More...') then
        for _, t in ipairs(more) do
            if imgui.Selectable(t .. '##gm_sit_trm_' .. t, t == f.trigger) then f.trigger = t; end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();
    local isAction = f.trigger:find('^Weaponskill') or f.trigger:find('^Job') or f.trigger:find('^Pet') or f.trigger:find('^Spell')
        or f.trigger:find('^Item');
    if isAction then
        imgui.Text('Which one'); imgui.SameLine(110);
        imgui.PushItemWidth(260);
        imgui.InputText('##gm_sit_name', f.name, 128);
        imgui.PopItemWidth();
        imgui.SameLine();
        imgui.TextColored(dim, f.trigger:find('^Spell') and 'empty = all, a spell or a group ("Elemental Magic")'
            or (f.trigger == 'Pet Action' and 'empty = all, e.g. "Predator Claws"' or 'empty = all, exact name'));
    end
    imgui.Spacing(); imgui.Separator(); imgui.Spacing();

    step(2, 'AND ALSO', 'only the conditions you add are checked');
    local shownSet = {};
    for _, id in ipairs(f.shown) do shownSet[id] = true; end
    if #f.shown == 0 then imgui.TextColored(dim, 'No extra condition: the rule applies every time step 1 happens.'); end
    for _, id in ipairs(f.shown) do
        for _, cc in ipairs(state.sitCatalog) do
            if cc.id == id then state.drawSitCondition(cc, f, job, live, rw); break; end
        end
    end
    imgui.TextColored(dim, '+ Add:');
    for gi, g in ipairs(state.sitGroups) do
        if gi ~= 1 and gi ~= 5 then imgui.SameLine(); end
        imgui.PushItemWidth(gi == 3 and 150 or 125);
        if imgui.BeginCombo('##gm_sit_add_' .. gi, '+ ' .. g) then
            local any = false;
            for _, cc in ipairs(state.sitCatalog) do
                if cc.group == g and not shownSet[cc.id] then
                    any = true;
                    if imgui.Selectable(cc.label .. '##gm_sit_addc_' .. cc.id) then
                        f.shown[#f.shown + 1] = cc.id;
                        if cc.kind == 'choice' then
                            local opts = state.sitChoiceOptions(cc.keys[1], job);
                            f[cc.keys[1]] = opts[2] or 'Any';
                        elseif cc.kind == 'weather' then
                            f.weather = 'Any';
                        end
                    end
                end
            end
            if not any then imgui.TextColored(dim, 'all added'); end
            imgui.EndCombo();
        end
        imgui.PopItemWidth();
    end
    if #f.shown > 1 then
        imgui.Text('Needs');
        imgui.SameLine();
        if choice_button('all of them', not f.anyLogic[1], 'gm_sit_all') then f.anyLogic[1] = false; end
        imgui.SameLine();
        if choice_button('any one', f.anyLogic[1], 'gm_sit_any') then f.anyLogic[1] = true; end
    end
    imgui.Spacing(); imgui.Separator(); imgui.Spacing();

    step(3, 'THEN WEAR');
    imgui.PushItemWidth(260);
    local setNames = state.setChoices(job);
    if imgui.BeginCombo('##gm_sit_set', f.set ~= '' and f.set or '(choose a set)') then
        for _, n in ipairs(setNames) do
            if imgui.Selectable(n .. '##gm_sit_set_' .. n, n == f.set) then f.set = n; end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();
    imgui.SameLine();
    imgui.TextColored(dim, '  Importance');
    local cur = state.sitImportance(f.priority[1]);
    for _, pr in ipairs({ { 'Low', '-10' }, { 'Normal', '0' }, { 'High', '10' } }) do
        imgui.SameLine();
        if choice_button(pr[1], cur == pr[1], 'gm_sit_prio_' .. pr[1]) then f.priority[1] = pr[2]; end
    end
    if not cur then imgui.SameLine(); imgui.TextColored(dim, '(custom ' .. tostring(f.priority[1]) .. ')'); end
    if f.trigger == 'Spell Midcast' then
        imgui.Checkbox('Swap Midcast just before the spell finishes##gm_sit_late', f.late);
        if f.late[1] then
            imgui.SameLine();
            imgui.PushItemWidth(200);
            if imgui.BeginCombo('Interim set##gm_sit_interim', f.interim ~= '' and f.interim or '(none)') then
                if imgui.Selectable('(none)##gm_sit_int_none', f.interim == '') then f.interim = ''; end
                for _, n in ipairs(setNames) do
                    if imgui.Selectable(n .. '##gm_sit_int_' .. n, n == f.interim) then f.interim = n; end
                end
                imgui.EndCombo();
            end
            imgui.PopItemWidth();
        end
    end
    imgui.Spacing(); imgui.Separator(); imgui.Spacing();

    -- Preview sentence and buttons
    local preview, err = state.sitBuild();
    if preview then
        local lines = state.sitSentence(preview);
        imgui.TextColored(white, '"' .. table.concat(lines, ' ') .. '."');
        local yes = state.ruleMatch(preview, live);
        imgui.TextColored(yes and good or dim, 'Conditions right now: ' .. (yes and 'yes' or 'no'));
    else
        imgui.TextColored(dim, tostring(err));
    end
    imgui.Spacing();
    imgui.PushStyleColor(21, { 0.79, 0.60, 0.30, 1.0 });
    imgui.PushStyleColor(0, { 0.02, 0.06, 0.12, 1.0 });
    local save = imgui.Button((f.index and 'SAVE CHANGES' or 'SAVE SITUATION') .. '##gm_sit_save', { 200, 36 });
    imgui.PopStyleColor(2);
    if save then
        local rule, berr = state.sitBuild();
        if not rule then
            state.status = berr;
        else
            if type(state.defaults[job]) ~= 'table' then state.defaults[job] = {}; end
            local c = state.defaults[job];
            if type(c.Situations) ~= 'table' then c.Situations = {}; end
            local previous = f.index and c.Situations[f.index] or nil;
            if f.index and previous ~= f.ref then
                state.status = 'This situation changed meanwhile - nothing saved. Open it again.';
                state.sitReset();
            else
                if previous then rule.enabled = previous.enabled; c.Situations[f.index] = rule;
                else c.Situations[#c.Situations + 1] = rule; end
                if state.saveOrRevert() then
                    state.status = 'Situation saved.';
                    state.sitReset(); state.lastDefault = nil;
                else
                    if previous then c.Situations[f.index] = previous; else c.Situations[#c.Situations] = nil; end
                end
            end
        end
    end
    imgui.SameLine();
    if imgui.Button('Cancel##gm_sit_clear', { 110, 36 }) then state.sitReset(); state.sitConfirmDelete = nil; end
    if f.index and list[f.index] then
        imgui.SameLine();
        local confirm = state.sitConfirmDelete ~= nil and state.sitConfirmDelete == f.ref and list[f.index] == f.ref;
        imgui.PushStyleColor(0, { 0.91, 0.47, 0.44, 1.0 });
        if imgui.Button((confirm and 'Really delete?' or 'Delete') .. '##gm_sit_del', { 130, 36 }) then
            if confirm then
                local idx = f.index;
                local removed = table.remove(list, idx);
                if not state.saveOrRevert() then table.insert(list, idx, removed); end
                state.sitReset(); state.sitConfirmDelete = nil; state.lastDefault = nil;
            else
                state.sitConfirmDelete = f.ref;
            end
        end
        imgui.PopStyleColor(1);
    end
    imgui.EndChild();
end

-- v1.2.0: layered sets and slot locks -------------------------------------
-- A set may have a base (set._base): either another set's name or the special
-- value '@default' (= whatever default set is active right now: Idle / TP /
-- Resting / buff set). The set then only needs the slots it changes.
state.locks = state.locks or {};
if state.equipBatch == nil then state.equipBatch = true; end

-- v1.6.0: RANGED & ITEMS page ------------------------------------------------
function state.setChoices(job)
    local names = {};
    for name, set in pairs(state.sets) do
        if type(set) == 'table' and ((set._job or 'Any') == 'Any' or (set._job or 'Any') == job) then names[#names + 1] = name; end
    end
    table.sort(names);
    return names;
end

-- Items in Inventory and Temporary items, for the item picker.
function state.usableItems()
    local now = os.clock();
    local c = state.usableCache;
    if c and now - c.t < 3 then return c.list; end
    local list, seen = {}, {};
    for _, bag in ipairs({ 0, 3 }) do
        pcall(function()
            local maximum = inventory:GetContainerCountMax(bag) or 80;
            for pos = 1, maximum do
                local item = inventory:GetContainerItem(bag, pos);
                if item and (item.Count or 0) > 0 and (item.Id or 0) > 0 and item.Id < 65535 then
                    local res = resources:GetItemById(item.Id);
                    local n = res and res.Name and (res.Name[1] or res.Name[0]);
                    if type(n) == 'string' and n ~= '' and not seen[n] then seen[n] = true; list[#list + 1] = n; end
                end
            end
        end);
    end
    table.sort(list);
    state.usableCache = { t = now, list = list };
    return list;
end

function state.ruleScope(r)
    local sc = r.scope;
    if sc == 'abilityType' or sc == 'all' or sc == 'group' then return sc; end
    return 'one';
end

function state.saveActionRule(rule)
    if state.blockedByOtherRule(rule.actionType, rule.name, rule.job or 'Any') then return false; end
    local old = {};
    for i, r in ipairs(state.actions) do old[i] = r; end
    for i = #state.actions, 1, -1 do
        local r = state.actions[i];
        -- v2.0.4: a group rule ("All Ready") and the single move of the same name are different rules
        if r.actionType == rule.actionType and type(r.name) == 'string' and r.name:lower() == rule.name:lower()
            and state.ruleScope(r) == state.ruleScope(rule)
            and (r.job or 'Any') == (rule.job or 'Any') and (r.phase or '') == (rule.phase or '') then
            table.remove(state.actions, i);
        end
    end
    if rule.set ~= '' then state.actions[#state.actions + 1] = rule; end
    if not state.saveOrRevert() then state.actions = old; return false; end
    state.lastDefault = nil;
    return true;
end

function state.petName()
    local idx = state.petInfo();
    if not idx then return nil; end
    local n;
    pcall(function() n = AshitaCore:GetMemoryManager():GetEntity():GetName(idx); end);
    return (type(n) == 'string' and n ~= '') and n or 'Pet';
end

-- Rules of this page for one job: own-command groups and pet-move rules.
function state.petPageRules(job)
    local list = {};
    for i, r in ipairs(state.actions) do
        if (r.actionType == 'Pet Action' or ((r.actionType == 'Job Ability' or r.actionType == 'Ability') and r.scope == 'abilityType'))
            and ((r.job or 'Any') == 'Any' or r.job == job) then
            list[#list + 1] = { index = i, rule = r };
        end
    end
    table.sort(list, function(a, b)
        local ka = (a.rule.actionType == 'Pet Action' and '2' or '1') .. (a.rule.name == '*' and '~' or a.rule.name:lower());
        local kb = (b.rule.actionType == 'Pet Action' and '2' or '1') .. (b.rule.name == '*' and '~' or b.rule.name:lower());
        return ka < kb;
    end);
    return list;
end

function state.petGroupCombo(label, group, job, width)
    local current = '';
    for _, r in ipairs(state.actions) do
        if (r.actionType == 'Job Ability' or r.actionType == 'Ability') and r.scope == 'abilityType'
            and r.name == group and (r.job or 'Any') == job then current = r.set or ''; end
    end
    imgui.Text(label);
    imgui.SameLine(210);
    imgui.PushItemWidth(width);
    if imgui.BeginCombo('##gm_pet_grp_' .. group, current ~= '' and current or '(none)') then
        if imgui.Selectable('(none)##gm_pet_grp_none_' .. group, current == '') and current ~= '' then
            state.saveActionRule({ actionType = 'Job Ability', name = group, scope = 'abilityType', set = '', job = job });
        end
        for _, n in ipairs(state.setChoices(job)) do
            if imgui.Selectable(n .. '##gm_pet_grp_' .. group .. n, n == current) and n ~= current then
                if state.saveActionRule({ actionType = 'Job Ability', name = group, scope = 'abilityType', set = n, job = job, enabled = true }) then
                    state.status = group .. ' -> ' .. n;
                end
            end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();
end

-- v1.8.2: which Idle / Engaged set to wear while a pet is out.
function state.petDefaultCombo(id, current, job, width, onPick)
    imgui.PushItemWidth(width);
    if imgui.BeginCombo('##gm_petdef_' .. id, (current and current ~= '') and current or '(normal set)') then
        if imgui.Selectable('(normal set)##gm_petdef_none_' .. id, not current or current == '') then onPick(nil); end
        for _, n in ipairs(state.setChoices(job)) do
            if imgui.Selectable(n .. '##gm_petdef_' .. id .. '_' .. n, n == current) then onPick(n); end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();
end

function state.drawPetDefaults(job, pet)
    local gold, dim, good = { 0.96, 0.79, 0.49, 1.0 }, { 0.66, 0.72, 0.80, 1.0 }, { 0.44, 0.82, 0.48, 1.0 };
    if type(state.defaults[job]) ~= 'table' then state.defaults[job] = {}; end
    local cfg = state.defaults[job];
    local function store(key, value, sub)
        local before = sub and (type(cfg.PetIdleBy) == 'table' and cfg.PetIdleBy[sub]) or cfg[key];
        if sub then
            cfg.PetIdleBy = type(cfg.PetIdleBy) == 'table' and cfg.PetIdleBy or {};
            cfg.PetIdleBy[sub] = value;
            if next(cfg.PetIdleBy) == nil then cfg.PetIdleBy = nil; end
        else
            cfg[key] = value;
        end
        if state.saveOrRevert() then
            state.lastDefault = nil;
            state.status = value and ('Pet out: ' .. (sub or key) .. ' -> ' .. value) or 'Pet out: back to the normal set.';
        elseif sub then
            cfg.PetIdleBy = cfg.PetIdleBy or {};
            cfg.PetIdleBy[sub] = before;
        else
            cfg[key] = before;
        end
    end
    local list = {};
    if type(cfg.PetIdleBy) == 'table' then
        for k, v in pairs(cfg.PetIdleBy) do list[#list + 1] = { pet = k, set = v }; end
        table.sort(list, function(a, b) return a.pet < b.pet; end);
    end
    local h = 104 + (#list > 0 and (22 * #list + 6) or 0);
    imgui.BeginChild('gm_pet_defaults', { 0, h }, ImGuiChildFlags_Borders);
    imgui.TextColored(gold, 'WHILE A PET IS OUT');
    imgui.SameLine();
    imgui.TextColored(dim, '  replaces your normal Idle / TP set (e.g. perpetuation gear). Buff sets and Situations still win.');
    local avail = imgui.GetContentRegionAvail();
    local aw = tonumber(type(avail) == 'table' and (avail.x or avail[1]) or avail) or 1100;
    local half = math.floor(aw / 2);
    local comboW = math.max(150, half - 190);
    imgui.Text('Idle (any pet)');
    imgui.SameLine(170);
    state.petDefaultCombo('idle', cfg.PetIdle, job, comboW, function(v) store('PetIdle', v); end);
    imgui.SameLine(half);
    imgui.Text('Engaged (any pet)');
    imgui.SameLine(half + 170);
    state.petDefaultCombo('engaged', cfg.PetEngaged, job, comboW, function(v) store('PetEngaged', v); end);
    if pet then
        local own = type(cfg.PetIdleBy) == 'table' and cfg.PetIdleBy[pet] or nil;
        imgui.Text('Idle with ' .. pet);
        imgui.SameLine(170);
        state.petDefaultCombo('by_' .. pet, own, job, comboW, function(v) store(nil, v, pet); end);
        imgui.SameLine(half);
        imgui.TextColored(dim, own and 'Own set for this pet.' or 'Uses "Idle (any pet)" unless you pick one.');
    else
        imgui.TextColored(dim, 'Call a pet to give it its own Idle set (e.g. Carbuncle, Garuda).');
    end
    for i, it in ipairs(list) do
        imgui.TextColored(it.pet == pet and good or dim, ('   %s  ->  %s'):format(it.pet, it.set));
        imgui.SameLine();
        if imgui.SmallButton('x##gm_petdef_del_' .. i) then store(nil, nil, it.pet); break; end
    end
    imgui.EndChild();
end

function state.drawPetActions()
    local gold, dim, good, white = { 0.96, 0.79, 0.49, 1.0 }, { 0.66, 0.72, 0.80, 1.0 }, { 0.44, 0.82, 0.48, 1.0 }, { 1, 1, 1, 1 };
    local job = current_job();
    if job == 'Unknown' then imgui.Text('Waiting for main job detection.'); return; end
    local pa = state.petAction;

    -- Status line
    imgui.BeginChild('gm_pet_status', { 0, 58 }, ImGuiChildFlags_Borders);
    local pet = state.petName();
    imgui.TextColored(pet and good or dim, pet and 'o' or '-');
    imgui.SameLine();
    imgui.Text('Pet:');
    imgui.SameLine();
    imgui.TextColored(pet and white or dim, pet or 'none out');
    imgui.SameLine();
    imgui.TextColored(dim, '  |  Right now:');
    imgui.SameLine();
    if pa then
        local rule = state.findActionRule and state.findActionRule('Pet Action', pa.name, nil, nil);
        imgui.TextColored(good, pa.name .. (rule and (' -> wearing "' .. tostring(rule.set) .. '"') or ' (no rule)'));
    else
        imgui.TextColored(dim, 'no pet move');
    end
    imgui.TextColored(dim, 'Last move seen:');
    imgui.SameLine();
    imgui.TextColored(white, state.lastPetActionName or '-');
    imgui.EndChild();
    imgui.Spacing();
    state.drawPetDefaults(job, pet);
    imgui.Spacing();

    local avail = imgui.GetContentRegionAvail();
    local aw = tonumber(type(avail) == 'table' and (avail.x or avail[1]) or avail) or 1100;
    local leftW = math.max(380, math.min(460, math.floor(aw * 0.4)));
    local f = state.petForm or { name = { '' }, set = '', job = job, all = true };
    state.petForm = f;

    -- Left column ------------------------------------------------------------
    imgui.BeginChild('gm_pet_left', { leftW, 430 }, ImGuiChildFlags_None);
    imgui.BeginChild('gm_pet_card1', { 0, 132 }, ImGuiChildFlags_Borders);
    imgui.TextColored(gold, '1   WHEN YOU USE THE COMMAND');
    imgui.TextColored(dim, 'Delay gear: on for a moment when you press it.');
    local comboW = math.max(140, leftW - 240);
    if job == 'SMN' then
        state.petGroupCombo('All Blood Pacts: Rage', 'Blood Pact: Rage', job, comboW);
        state.petGroupCombo('All Blood Pacts: Ward', 'Blood Pact: Ward', job, comboW);
    elseif job == 'BST' then
        state.petGroupCombo('All Ready moves', 'Ready', job, comboW);
    else
        imgui.TextWrapped('For SMN (Blood Pacts) and BST (Ready). Other pet commands, e.g. maneuvers: SPELLS & ABILITIES.');
    end
    imgui.EndChild();
    imgui.Spacing();

    imgui.BeginChild('gm_pet_card2', { 0, 280 }, ImGuiChildFlags_Borders);
    -- The rule being edited is kept by reference, so other changes cannot shift it.
    local editIndex;
    if state.petEdit then
        for i, r in ipairs(state.actions) do if r == state.petEdit then editIndex = i; end end
        if not editIndex then state.petEdit = nil; end
    end
    local editing = editIndex ~= nil;
    imgui.TextColored(gold, editing and '2   EDIT RULE' or '2   WHILE THE PET PERFORMS THE MOVE');
    local function mode_button(label, on)
        imgui.PushStyleColor(21, on and { 0.54, 0.42, 0.21, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
        local c = imgui.Button(label, { math.floor((leftW - 34) / 2), 30 });
        imgui.PopStyleColor(1);
        return c;
    end
    if mode_button('All moves##gm_pet_mode_all', f.all) then f.all = true; end
    imgui.SameLine();
    if mode_button('One move##gm_pet_mode_one', not f.all) then f.all = false; end
    local fieldW = math.max(140, leftW - 150);
    if not f.all then
        imgui.Text('Move'); imgui.SameLine(110);
        imgui.PushItemWidth(fieldW - 60);
        imgui.InputText('##gm_pet_name', f.name, 96);
        imgui.PopItemWidth();
        imgui.SameLine();
        if imgui.Button('Last##gm_pet_last', { 52, 0 }) then
            if state.lastPetActionName then f.name[1] = state.lastPetActionName;
            else state.status = 'No pet move seen yet: let your pet use one move first.'; end
        end
    end
    imgui.Text('Wear set'); imgui.SameLine(110);
    imgui.PushItemWidth(fieldW);
    if imgui.BeginCombo('##gm_pet_set', f.set ~= '' and f.set or '(choose)') then
        for _, n in ipairs(state.setChoices(job)) do
            if imgui.Selectable(n .. '##gm_pet_set_' .. n, n == f.set) then f.set = n; end
        end
        imgui.EndCombo();
    end
    imgui.Text('For job'); imgui.SameLine(110);
    if imgui.BeginCombo('##gm_pet_job', f.job == 'Any' and 'All jobs' or (f.job .. ' only')) then
        for _, j in ipairs({ job, 'Any' }) do
            if imgui.Selectable((j == 'Any' and 'All jobs' or (j .. ' only')) .. '##gm_pet_job_' .. j, j == f.job) then f.job = j; end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();
    imgui.Spacing();
    local n = (f.name[1] or ''):match('^%s*(.-)%s*$');
    local function save_form()
        if f.set == '' or not state.sets[f.set] then state.status = 'Choose a set for the pet rule.'; return false; end
        if not f.all and n == '' then state.status = 'Type the move name, or press Last.'; return false; end
        return state.saveActionRule({ actionType = 'Pet Action', name = f.all and '*' or n, scope = f.all and 'all' or nil,
            set = f.set, job = f.job, enabled = true });
    end
    if editing then
        if imgui.Button('SAVE CHANGES##gm_pet_save', { 150, 34 }) then
            local old = state.petEdit;
            local idx = editIndex;
            -- v2.0.4: renaming onto another existing pet rule would delete that rule
            local newName = (f.all and '*' or n):lower();
            local clash = false;
            for _, r in ipairs(state.actions) do
                if r ~= old and r.actionType == 'Pet Action' and type(r.name) == 'string' and r.name:lower() == newName
                    and (r.job or 'Any') == (f.job or 'Any') then clash = true; end
            end
            if clash then
                state.status = ('"%s" already has its own pet rule. Edit that rule, or delete it first. Nothing saved.'):format(f.all and 'All moves' or n);
                idx = nil;
            end
            if idx then
            table.remove(state.actions, idx);
            if save_form() then
                state.status = 'Pet rule changed.';
                state.petEdit, state.petForm = nil, nil;
            else
                table.insert(state.actions, idx, old);
            end
            end
        end
        imgui.SameLine();
        if imgui.Button('REMOVE##gm_pet_del', { 100, 34 }) then
            local removed = table.remove(state.actions, editIndex);
            if state.saveOrRevert() then
                state.status = 'Pet rule removed.';
                state.petEdit, state.petForm, state.lastDefault = nil, nil, nil;
            else
                table.insert(state.actions, editIndex, removed);
            end
        end
        imgui.SameLine();
        if imgui.Button('CANCEL##gm_pet_cancel', { 90, 34 }) then state.petEdit, state.petForm = nil, nil; end
    else
        imgui.PushStyleColor(21, { 0.79, 0.60, 0.30, 1.0 });
        imgui.PushStyleColor(0, { 0.02, 0.06, 0.12, 1.0 });
        if imgui.Button('+ ADD RULE##gm_pet_add', { leftW - 30, 36 }) and save_form() then
            state.status = 'Pet rule saved: ' .. (f.all and 'all pet moves' or n) .. ' -> ' .. f.set;
            f.name[1] = '';
        end
        imgui.PopStyleColor(2);
    end
    imgui.EndChild();
    imgui.EndChild();

    -- Right column -------------------------------------------------------------
    imgui.SameLine();
    imgui.BeginChild('gm_pet_right', { 0, 430 }, ImGuiChildFlags_Borders);
    imgui.TextColored(gold, 'SAVED PET RULES (' .. job .. ')');
    imgui.SameLine(math.max(260, aw - leftW - 290));
    imgui.TextColored(dim, 'A named move wins over "All moves"');
    imgui.Separator();
    local cW = math.max(300, aw - leftW - 40);
    local c2, c3, c4, c5 = math.floor(cW * 0.24), math.floor(cW * 0.50), math.floor(cW * 0.74), cW - 64;
    imgui.TextColored(dim, 'When'); imgui.SameLine(c2); imgui.TextColored(dim, 'Move');
    imgui.SameLine(c3); imgui.TextColored(dim, 'Set'); imgui.SameLine(c4); imgui.TextColored(dim, 'Job');
    imgui.Separator();
    -- Which pet rule is in use right now?
    local activeIndex;
    if pa then
        for _, it in ipairs(state.petPageRules(job)) do
            local r = it.rule;
            if r.actionType == 'Pet Action' and r.name ~= '*' and r.name:lower() == pa.name:lower() then activeIndex = it.index; end
        end
        if not activeIndex then
            for _, it in ipairs(state.petPageRules(job)) do
                if it.rule.actionType == 'Pet Action' and it.rule.name == '*' then activeIndex = it.index; end
            end
        end
    end
    local rows = state.petPageRules(job);
    for _, it in ipairs(rows) do
        local r = it.rule;
        local isPet = r.actionType == 'Pet Action';
        local col = it.index == activeIndex and good or white;
        imgui.TextColored(col, (it.index == activeIndex and '> ' or '') .. (isPet and 'Pet performs' or 'Your command'));
        imgui.SameLine(c2);
        imgui.TextColored(r.name == '*' and dim or col, isPet and (r.name == '*' and 'All moves' or r.name)
            or (r.name == 'Ready' and 'All Ready' or ('All ' .. (r.name:match(': (.+)$') or r.name))));
        imgui.SameLine(c3);
        imgui.TextColored(gold, tostring(r.set));
        imgui.SameLine(c4);
        imgui.TextColored(col, (r.job or 'Any') == 'Any' and 'All' or r.job);
        imgui.SameLine(c5);
        if isPet then
            if imgui.SmallButton('Edit##gm_pet_edit_' .. it.index) then
                state.petEdit = r;
                state.petForm = { name = { r.name == '*' and '' or r.name }, set = r.set or '', job = r.job or 'Any', all = r.name == '*' };
            end
        else
            imgui.TextColored(dim, '(box 1)');
        end
    end
    if #rows == 0 then imgui.TextColored(dim, 'No pet rules yet. Start on the left.'); end
    imgui.Spacing();
    imgui.TextColored(dim, 'Green = in use right now. Remove a rule with Edit.');
    imgui.EndChild();

    imgui.Spacing();
    if imgui.CollapsingHeader('How does this work?##gm_pet_help') then
        imgui.TextWrapped('1  YOUR COMMAND: when you press a Blood Pact (SMN) or a Ready move (BST), GearMaster puts on the delay set before the command reaches the server, like a precast set.');
        imgui.TextWrapped('2  THE PET\'S MOVE: a moment later your pet starts the move. GearMaster sees it in the game data and wears the set of the matching rule until the pet is finished (or 4 seconds for abilities, cast time + 1 second for pet spells). Then your normal set comes back.');
        imgui.TextWrapped('WHILE A PET IS OUT: as long as a pet is out, its Idle set (or the one for any pet) replaces your normal Idle set; same for Engaged. When the pet is released or dies, your normal sets come back.');
        imgui.TextWrapped('A rule with a move name wins over "All moves". For extra conditions (weather, HP, mode ...) use SITUATIONS with the trigger "Pet Action".');
    end
end

function state.drawRangedItems()
    local gold, dim = { 0.96, 0.79, 0.49, 1.0 }, { 0.62, 0.72, 0.84, 1.0 };
    local job = current_job();
    if job == 'Unknown' then imgui.Text('Waiting for main job detection.'); return; end
    local f = state.riForm or { pre = '', mid = '', job = job, item = { '' }, itemSet = '', itemJob = job, search = { '' } };
    state.riForm = f;
    -- v2.0.3: the form always starts from what is saved for the chosen job, so saving
    -- one phase never wipes the other one.
    local function saved_ranged(forJob, phase)
        for _, r in ipairs(state.actions) do
            if r.actionType == 'Ranged' and (r.job or 'Any') == forJob and (r.phase or 'Precast') == phase then return r.set or ''; end
        end
        return '';
    end
    local loadKey = f.job .. '|' .. job .. '|' .. tostring(state.dataRev or 0) .. '|' .. tostring(state.setsRev or 0);
    if f.loadedFor ~= loadKey then
        f.pre, f.mid = saved_ranged(f.job, 'Precast'), saved_ranged(f.job, 'Midcast');
        f.loadedFor = loadKey;
    end
    local names = state.setChoices(job);
    local function setCombo(label, current, allowNone)
        local picked;
        if imgui.BeginCombo(label, current ~= '' and current or '(None)') then
            if allowNone and imgui.Selectable('(None)##' .. label, current == '') then picked = ''; end
            for _, n in ipairs(names) do
                if imgui.Selectable(n .. '##' .. label, n == current) then picked = n; end
            end
            imgui.EndCombo();
        end
        return picked;
    end
    local function jobCombo(label, current)
        local picked;
        if imgui.BeginCombo(label, current) then
            for _, j in ipairs({ 'Any', job }) do
                if imgui.Selectable(j .. '##' .. label, j == current) then picked = j; end
            end
            imgui.EndCombo();
        end
        return picked;
    end

    -- RANGED ---------------------------------------------------------------
    imgui.TextColored(gold, 'RANGED ATTACK  /  PRESHOT & MIDSHOT');
    imgui.TextWrapped('Preshot is worn when you start shooting (Snapshot, Rapid Shot). Midshot is worn while the shot flies (Ranged Accuracy, Ranged Attack, damage). In precision mode both are sent together with the shot, in the right order.');
    for i, r in ipairs(state.actions) do
        if r.actionType == 'Ranged' and ((r.job or 'Any') == 'Any' or r.job == job) then
            imgui.TextColored(dim, ('  saved: %s  ->  %s  [%s]'):format(r.phase == 'Midcast' and 'Midshot' or 'Preshot', tostring(r.set), tostring(r.job or 'Any')));
            imgui.SameLine();
            if imgui.SmallButton('Remove##gm_ri_rdel_' .. i) then
                local removed = table.remove(state.actions, i);
                if state.saveOrRevert() then
                    state.status = 'Ranged rule removed.';
                    f.loadedFor, state.lastDefault = nil, nil;
                else
                    table.insert(state.actions, i, removed);
                end
                break;
            end
        end
    end
    imgui.PushItemWidth(300);
    local pick = setCombo('Preshot set##gm_ri_pre', f.pre, true); if pick then f.pre = pick; end
    pick = setCombo('Midshot set##gm_ri_mid', f.mid, true); if pick then f.mid = pick; end
    pick = jobCombo('Job##gm_ri_job', f.job); if pick and pick ~= f.job then f.job = pick; f.loadedFor = nil; end
    imgui.PopItemWidth();
    if imgui.Button('SAVE RANGED SETS##gm_ri_save', { 190, 28 }) then
        -- One save for both phases: either both are stored or nothing changes.
        local old = {};
        for i, r in ipairs(state.actions) do old[i] = r; end
        for i = #state.actions, 1, -1 do
            local r = state.actions[i];
            if r.actionType == 'Ranged' and (r.job or 'Any') == f.job then table.remove(state.actions, i); end
        end
        if f.pre ~= '' then state.actions[#state.actions + 1] = { actionType = 'Ranged', name = 'Ranged', phase = 'Precast', scope = 'all', set = f.pre, job = f.job, enabled = true }; end
        if f.mid ~= '' then state.actions[#state.actions + 1] = { actionType = 'Ranged', name = 'Ranged', phase = 'Midcast', scope = 'all', set = f.mid, job = f.job, enabled = true }; end
        if save_sets() then
            state.status = ('Ranged sets saved (%s): Preshot %s, Midshot %s.'):format(f.job, f.pre ~= '' and f.pre or 'none', f.mid ~= '' and f.mid or 'none');
            state.lastDefault = nil;
        else
            state.actions = old;
            state.status = 'NOT SAVED: ' .. tostring(state.status) .. ' Nothing was changed - press SAVE RANGED SETS again.';
        end
    end
    imgui.Spacing(); imgui.Separator(); imgui.Spacing();

    -- ITEMS -----------------------------------------------------------------
    imgui.TextColored(gold, 'ITEMS');
    imgui.TextWrapped('Gear that is worn while you use an item, e.g. a Holy Water set or gear that improves potions. Type an item name, or tick "All items" for every item.');
    imgui.PushItemWidth(300);
    imgui.InputText('Item name##gm_ri_item', f.item, 96);
    imgui.SameLine();
    local allBox = { f.itemAll == true };
    if imgui.Checkbox('All items##gm_ri_iall', allBox) then f.itemAll = allBox[1]; if f.itemAll then f.item[1] = ''; end end
    if f.itemAll and (f.item[1] or ''):match('%S') then f.itemAll = false; end
    imgui.InputText('Search your usable items##gm_ri_search', f.search, 64);
    imgui.PopItemWidth();
    imgui.BeginChild('gm_ri_items', { 0, 120 }, ImGuiChildFlags_Borders);
    local q = (f.search[1] or ''):lower();
    local shown = 0;
    for _, n in ipairs(state.usableItems()) do
        if q == '' or n:lower():find(q, 1, true) then
            if imgui.Selectable(n .. '##gm_ri_pick', f.item[1] == n) then f.item[1] = n; end
            shown = shown + 1;
            if shown >= 60 then break; end
        end
    end
    if shown == 0 then imgui.TextColored(dim, 'No usable items found in Inventory / Temporary.'); end
    imgui.EndChild();
    imgui.PushItemWidth(300);
    pick = setCombo('Item set##gm_ri_iset', f.itemSet, false); if pick then f.itemSet = pick; end
    pick = jobCombo('Job##gm_ri_ijob', f.itemJob); if pick then f.itemJob = pick; end
    imgui.PopItemWidth();
    if imgui.Button('ADD ITEM RULE##gm_ri_iadd', { 190, 28 }) then
        local n = (f.item[1] or ''):match('^%s*(.-)%s*$');
        if f.itemAll then n = ''; end
        if f.itemSet == '' or not state.sets[f.itemSet] then state.status = 'Choose a set for the item rule.';
        elseif n == '' and not f.itemAll then state.status = 'Enter an item name, or tick "All items".';
        elseif n == '*' then state.status = 'For every item tick "All items" instead of typing *.';
        elseif state.saveActionRule({ actionType = 'Item', name = n ~= '' and n or '*', scope = n == '' and 'all' or nil,
            set = f.itemSet, job = f.itemJob, enabled = true }) then
            state.status = 'Item rule saved: ' .. (n ~= '' and n or 'all items') .. ' -> ' .. f.itemSet;
            f.item[1], f.itemAll = '', false;
        end
    end
    for i, r in ipairs(state.actions) do
        if r.actionType == 'Item' and ((r.job or 'Any') == 'Any' or r.job == job) then
            imgui.Text(('%s  ->  %s  [%s]'):format(r.name == '*' and 'All items' or r.name, tostring(r.set), tostring(r.job or 'Any')));
            imgui.SameLine();
            if imgui.SmallButton('Remove##gm_ri_del_' .. i) then
                local removed = table.remove(state.actions, i);
                if not state.saveOrRevert() then table.insert(state.actions, i, removed); end
                break;
            end
        end
    end
end

function state.currentDefaultName(maxAge)
    local now = os.clock();
    local c = state.defaultNameCache;
    if maxAge and c and now - c.t < maxAge then return c.name; end
    local job, combat = current_job(), combat_state();
    local name;
    if job ~= 'Unknown' and combat then
        name = state.pickDefault(job, combat);
    end
    state.defaultNameCache = { t = now, name = name };
    return name;
end

-- Flatten a set and its base chain into slotName -> item entry.
function state.resolveSet(name, depth, seen, maxAge)
    depth, seen = depth or 0, seen or {};
    local set = state.sets[name];
    if type(set) ~= 'table' or seen[name] or depth > 12 then return {}; end
    seen[name] = true;
    local flat = {};
    local base = set._base;
    if type(base) == 'string' and base ~= '' then
        local baseName = base == '@default' and state.currentDefaultName(maxAge) or base;
        if baseName then
            for key, entry in pairs(state.resolveSet(baseName, depth + 1, seen, maxAge)) do flat[key] = entry; end
        end
    end
    for slot = 0, 15 do
        local key = equipped_slot_map[slot];
        if type(set[key]) == 'table' then flat[key] = set[key]; end
    end
    return flat;
end

-- Would giving `setName` the base `baseName` create a loop, or a chain deeper than
-- resolveSet follows (v2.0.4: both use the same limit of 12 levels)?
function state.wouldCycle(setName, baseName)
    -- v2.0.4: count the sets that build on setName too; the whole chain must stay resolvable.
    local function above(name, depth)
        if depth > 13 then return depth; end
        local best = 0;
        for key, set in pairs(state.sets) do
            if type(set) == 'table' and set._base == name and key ~= name then
                local d = 1 + above(key, depth + 1);
                if d > best then best = d; end
            end
        end
        return best;
    end
    local guard = 1;
    while type(baseName) == 'string' and baseName ~= '' and baseName ~= '@default' do
        if baseName == setName or guard > 12 then return true; end
        local nextSet = state.sets[baseName];
        baseName = type(nextSet) == 'table' and nextSet._base or nil;
        guard = guard + 1;
    end
    -- guard-1 sets below + this set + the sets above must fit the 13-set resolve limit
    return (guard - 1) + 1 + above(setName, 0) > 13;
end

-- v2.0.4: a set can be worn by `job` only if it and every base below it allow that job.
function state.setUsable(name, job)
    local guard = 0;
    local first = true;
    while type(name) == 'string' and name ~= '' and guard <= 12 do
        if name == '@default' and not first then
            -- v2.0.4: a layer on "current default" is checked against that default set
            if state.resolvingDefault then break; end
            state.resolvingDefault = true;
            local ok, d = pcall(state.currentDefaultName, 0.5);
            state.resolvingDefault = nil;
            if not ok or type(d) ~= 'string' or d == '' then break; end
            name = d;
        end
        first = false;
        local set = state.sets[name];
        if type(set) ~= 'table' then return false, name .. ' is missing'; end
        if set._job ~= nil and set._job ~= 'Any' and set._job ~= job then
            return false, ('%s belongs to %s, not %s'):format(name, set._job, job);
        end
        name = set._base;
        guard = guard + 1;
    end
    return true;
end

-- v2.0.4: everything that still points at a set (used before deleting it).
function state.setUsers(target)
    local users = {};
    for name, set in pairs(state.sets) do
        if name ~= target and type(set) == 'table' and set._base == target then users[#users + 1] = 'set ' .. name .. ' (base)'; end
    end
    for _, r in ipairs(state.actions or {}) do
        if r.set == target or r.interim == target then users[#users + 1] = 'rule ' .. tostring(r.actionType) .. ' ' .. tostring(r.name); end
    end
    for _, r in ipairs(state.buffRules or {}) do
        if r.set == target then users[#users + 1] = 'buff rule #' .. tostring(r.buffId); end
    end
    for job, cfg in pairs(state.defaults or {}) do
        if type(cfg) == 'table' then
            for _, key in ipairs({ 'Idle', 'Engaged', 'Resting', 'PetIdle', 'PetEngaged' }) do
                if cfg[key] == target then users[#users + 1] = job .. ' ' .. key; end
            end
            for pet, v in pairs(type(cfg.PetIdleBy) == 'table' and cfg.PetIdleBy or {}) do
                if v == target then users[#users + 1] = job .. ' pet ' .. tostring(pet); end
            end
            for _, v in ipairs(type(cfg.TPVariants) == 'table' and cfg.TPVariants or {}) do
                if v == target then users[#users + 1] = job .. ' TP variant'; end
            end
            for _, r in ipairs(type(cfg.Situations) == 'table' and cfg.Situations or {}) do
                if type(r) == 'table' and (r.set == target or r.interim == target) then users[#users + 1] = job .. ' situation'; end
            end
        end
    end
    return users;
end

state.slotAliases = {
    ears = { 'Ear1', 'Ear2' }, ear = { 'Ear1', 'Ear2' },
    rings = { 'Ring1', 'Ring2' }, ring = { 'Ring1', 'Ring2' },
    weapons = { 'Main', 'Sub', 'Range', 'Ammo' }, weapon = { 'Main', 'Sub', 'Range', 'Ammo' },
    armor = { 'Head', 'Body', 'Hands', 'Legs', 'Feet' },
    ranged = { 'Range', 'Ammo' },
};

function state.slotNames(token)
    token = tostring(token or ''):lower();
    local list = {};
    if token == 'all' then
        for slot = 0, 15 do list[#list + 1] = equipped_slot_map[slot]; end
        return list;
    end
    if state.slotAliases[token] then return state.slotAliases[token]; end
    for slot = 0, 15 do
        if equipped_slot_map[slot]:lower() == token then return { equipped_slot_map[slot] }; end
    end
    if token == 'ranged' or token == 'range' then return { 'Range' }; end
    return nil;
end

function state.setLock(token, lock)
    local list = state.slotNames(token);
    if not list then state.status = 'Unknown slot: ' .. tostring(token); return false; end
    for _, key in ipairs(list) do state.locks[key] = lock and true or nil; end
    state.lastDefault = nil; -- re-evaluate: unlocked slots catch up with the current set
    if not lock and not state.pendingAction then state.gearReport = nil; end
    state.log((lock and 'LOCK ' or 'UNLOCK ') .. tostring(token));
    return true;
end

function state.lockList()
    local names = {};
    for slot = 0, 15 do
        local key = equipped_slot_map[slot];
        if state.locks[key] then names[#names + 1] = key; end
    end
    return table.concat(names, ', ');
end

function state.drawLayers()
    local gold, dim = { 0.96, 0.79, 0.49, 1.0 }, { 0.62, 0.72, 0.84, 1.0 };
    -- SLOT LOCKS ------------------------------------------------------------
    imgui.TextColored(gold, 'SLOT LOCKS');
    imgui.TextWrapped('A locked slot keeps its current item. Automatic swaps skip it until you unlock it. (Also: /gm lock <slot>, /gm unlock <slot|all>)');
    for slot = 0, 15 do
        local key = equipped_slot_map[slot];
        local locked = state.locks[key] == true;
        imgui.PushStyleColor(21, locked and { 0.52, 0.30, 0.12, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
        if imgui.Button((locked and 'LOCKED  ' or '') .. key .. '##gm_lock_' .. key, { 118, 28 }) then
            state.setLock(key, not locked);
        end
        imgui.PopStyleColor(1);
        if slot % 4 ~= 3 then imgui.SameLine(); end
    end
    if imgui.Button('UNLOCK ALL##gm_lock_all', { 150, 28 }) then state.setLock('all', false); end
    if (state.encumberedText or '') ~= '' then
        imgui.TextColored({ 0.90, 0.50, 0.45, 1.0 }, 'Sealed by the game right now (encumbrance): ' .. state.encumberedText);
        imgui.TextColored(dim, 'GearMaster skips these slots automatically until the seal is gone.');
    end
    imgui.Spacing();
    imgui.Separator();
    imgui.Spacing();

    -- LAYERED SETS ----------------------------------------------------------
    local job = current_job();
    imgui.TextColored(gold, 'LAYERED SETS');
    imgui.TextWrapped('Give a set a base. The set then only needs the slots it changes; everything else comes from the base. Example: an overlay with just Neck, Waist and Ring for a weaponskill, with the base set to "Current default", is worn on top of whatever Idle or TP set you have on.');
    local names = {};
    for name, set in pairs(state.sets) do
        if type(set) == 'table' and ((set._job or 'Any') == 'Any' or (set._job or 'Any') == job) then names[#names + 1] = name; end
    end
    table.sort(names);
    if not state.sets[state.layerSet or ''] then
        state.layerSet = state.sets[state.selectedSet or ''] and state.selectedSet or names[1];
    end
    if not state.layerSet then imgui.TextColored(dim, 'No sets yet. Create one in Set Maker first.'); return; end

    imgui.PushItemWidth(300);
    if imgui.BeginCombo('Set##gm_layer_set', state.layerSet) then
        for _, name in ipairs(names) do
            if imgui.Selectable(name, name == state.layerSet) then state.layerSet = name; end
        end
        imgui.EndCombo();
    end
    local set = state.sets[state.layerSet];
    local base = type(set._base) == 'string' and set._base ~= '' and set._base or nil;
    local baseLabel = '(none)';
    if base == '@default' then baseLabel = 'Current default (Idle / TP / Resting)';
    elseif base then baseLabel = base .. (state.sets[base] and '' or '  (missing!)'); end
    if imgui.BeginCombo('Base##gm_layer_base', baseLabel) then
        if imgui.Selectable('(none)', base == nil) then
            set._base = nil; gm_save_or_warn(); state.lastDefault = nil;
        end
        if imgui.Selectable('Current default (Idle / TP / Resting)', base == '@default') then
            set._base = '@default'; gm_save_or_warn(); state.lastDefault = nil;
        end
        for _, name in ipairs(names) do
            if name ~= state.layerSet then
                if state.wouldCycle(state.layerSet, name) then
                    imgui.TextColored(dim, '   ' .. name .. '  (would loop or be deeper than 12 layers)');
                elseif imgui.Selectable(name, base == name) then
                    set._base = name; gm_save_or_warn(); state.lastDefault = nil;
                end
            end
        end
        imgui.EndCombo();
    end
    imgui.PopItemWidth();

    -- Preview of the resulting equipment.
    imgui.Spacing();
    imgui.TextColored(gold, 'RESULT WHEN EQUIPPED');
    if base == '@default' then
        imgui.TextColored(dim, 'Base follows your active default: ' .. tostring(state.currentDefaultName(0.5) or '(none right now)'));
    end
    local flat = state.resolveSet(state.layerSet, nil, nil, 0.5);
    for slot = 0, 15 do
        local key = equipped_slot_map[slot];
        local entry = flat[key];
        local own = type(set[key]) == 'table';
        local text, color;
        if not entry then text, color = '-', { 0.45, 0.50, 0.58, 1.0 };
        else
            local label = entry.name;
            if not label or label == '' then
                local ok, resolved = pcall(item_name, entry.id);
                label = ok and resolved or ('Item #' .. tostring(entry.id));
            end
            text = label .. (own and '   (this set)' or '   (from base)');
            color = own and { 0.98, 0.86, 0.55, 1.0 } or { 0.62, 0.78, 0.92, 1.0 };
        end
        imgui.TextColored(color, ('%-6s  %s%s'):format(key, text, state.locks[key] and '   [LOCKED]' or ''));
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
    -- Conditional situation rules (weather, day, HP/MP/TP ...) win over plain rules.
    local situation = state.situationForAction(job, kind, name, phase, spellGroup);
    if situation then return situation; end
    local best, bestScore = nil, -1;
    for _, rule in ipairs(state.actions) do
        local ruleKind = rule.actionType == 'Ability' and 'Job Ability' or rule.actionType;
        local rulePhase = rule.phase or 'Precast';
        -- v1.8.1: "All Blood Pacts: Rage/Ward" and "All Ready moves" work whichever way the game sends them.
        if rule.scope == 'abilityType' and kind == 'Pet Ability' and ruleKind == 'Job Ability' then ruleKind = kind; end
        if ruleKind == kind and type(rule.name) == 'string'
            and ((kind ~= 'Spell' and kind ~= 'Ranged') or rulePhase == phase)
            and (rule.job == nil or rule.job == 'Any' or rule.job == job)
            and rule.enabled ~= false and (rule.set == '' or state.setUsable(rule.set, job)) then
            local isGroup = kind == 'Spell' and rule.scope == 'group';
            local isAll = kind ~= 'Spell' and rule.scope == 'all';
            local isType = rule.scope == 'abilityType';
            local matches;
            if isType then
                matches = state.curAbilityType ~= nil and rule.name:lower() == state.curAbilityType:lower();
            else
                matches = (isGroup and spellGroup and rule.name:lower() == spellGroup:lower())
                    or isAll or (not isGroup and rule.name:lower() == name:lower());
            end
            if matches then
                local score = (isType and 5 or (isGroup or isAll) and 0 or 10) + (rule.job == job and 1 or 0);
                if score > bestScore then best, bestScore = rule, score; end
            end
        end
    end
    return best;
end

state.findActionRule = find_action_rule;

-- A virtual default never modifies the player's stored action rules.
function state.isFastCast(name)
    return type(name)=='string' and name:lower():gsub('[%s_%-]', '') == 'fastcast';
end

function state.precastFor(name, group, job)
    local rule = find_action_rule('Spell', name, 'Precast', group);
    if rule or state.fastCastRulesOnly then return rule; end
    local exact = state.sets.FastCast;
    if type(exact)=='table' and state.setUsable('FastCast', job) then
        return {set='FastCast', automatic=true};
    end
    local fallback;
    for key, set in pairs(state.sets) do
        if state.isFastCast(key) and type(set)=='table' and state.setUsable(key, job) then
            if fallback then return nil; end
            fallback = key;
        end
    end
    if fallback then return {set=fallback, automatic=true}; end
end

local function match_action(kind, name, spellId)
    if not name or not state.autoEquip then return; end
    local job = current_job();
    if job == 'Unknown' then return; end
    state.timeoutNote = nil;
    state.lastAction = kind .. ': ' .. name;
    if state.forceUntil and os.clock() < state.forceUntil then return; end
    local phase = kind == 'Spell' and 'Precast' or nil;
    local spellGroup = kind == 'Spell' and spell_group_for_id(spellId) or nil;
    local rule;
    state.curElement = kind == 'Spell' and state.actionElement('Spell', spellId) or nil;
    if kind == 'Spell' then rule = state.precastFor(name, spellGroup, job);
    else rule = find_action_rule(kind, name, phase, spellGroup); end
    local prep = state.pendingAction;
    local prepared = prep and prep.prepared and prep.name:lower() == name:lower() and prep.job == job
        and prep.deadline > os.clock() and rule and state.gearReport and state.gearReport.name == rule.set;
    if prep and prep.prepared then
        state.pendingAction, state.lastDefault = nil, nil;
    end
    -- Track spells even when only a Midcast rule exists.
    if kind == 'Spell' then
        local mid = find_action_rule(kind, name, 'Midcast', spellGroup);
        state.curElement = nil;
        if not rule and not mid then return; end
        state.castSummary = {};
        if rule and not prepared and not equip_named_set(rule.set, phase) then return; end
        state.pendingAction = { kind = kind, name = name, job = job,
            precast=rule, group=spellGroup, preparedGear=prepared,
            deadline = os.clock() + state.timeouts.precastStart, phase = 'Precast',
            midcastSet = mid and mid.set or nil, spellId = spellId,
            late = mid and mid.late == true or nil, interim = mid and mid.interim or nil };
        state.returnStatus = 'Spell precast: ' .. name;
    elseif rule and equip_named_set(rule.set) then
        state.pendingAction = { kind = kind, name = name, job = job, deadline = os.clock() + state.timeouts.abilityDone };
        state.returnStatus = 'Waiting for action completion: ' .. name;
    end
end

-- Optional advance preparation. The player still initiates the spell.
-- Preparation by itself never starts a spell.
function state.prepareCast(name)
    if not state.autoEquip or state.pendingAction or not combat_state() then
        state.status = 'Prepare requires Auto Equip, a ready player and no action in progress.'; return;
    end
    local rule = find_action_rule('Spell', name, 'Precast', nil);
    if not rule then state.status = 'No matching Precast rule.'; return; end
    state.castSummary, state.timeoutNote = nil, nil;
    if equip_named_set(rule.set, 'Precast') then
        state.pendingAction = { kind='Spell', name=name, job=current_job(), phase='Precast',
            prepared=true, deadline=os.clock()+3 };
    end
end

-- A single short-lived request belongs to the current Precast only.
function state.cancelHold(reason)
    local name = state.pendingAction and state.pendingAction.name or 'Spell';
    state.pendingAction, state.lastDefault = nil, nil;
    state.timeoutNote = name .. ' cancelled: ' .. reason;
    state.returnStatus = state.timeoutNote;
    print('[GearMaster] ' .. state.timeoutNote);
end

-- A macro may address a party member or the caster while an enemy is selected.
-- Preserve the actual recipient. Never redirect a held spell to a new selection.
function state.castTarget(data, actor, name, previous)
    local ok, target = pcall(function()
        local index = data:byte(9) + 256 * data:byte(10);
        local id = le_u32(data, 4);
        if index <= 0 or id <= 0 then return nil; end
        local mm = AshitaCore:GetMemoryManager();
        local entity = mm:GetEntity();
        if entity:GetServerId(index) ~= id then return nil; end
        local hp = entity:GetHPPercent(index);
        local raise = name:lower():match('^raise') or name:lower()=='arise'
            or name:lower()=='tractor';
        if not hp or (hp <= 0 and not raise) then return nil; end
        if previous then
            if previous.selected and mm:GetTarget():GetTargetIndex(0) ~= index then return nil; end
            if previous.down ~= (hp <= 0) then return nil; end
            return previous;
        end
        return { selected=id ~= actor and mm:GetTarget():GetTargetIndex(0)==index, down=hp<=0 };
    end);
    if ok then return target; end
end

function state.updateHold(p, now, job, combat)
    local h, r = p.hold, state.gearReport;
    if now >= p.deadline then return state.cancelHold('FastCast timeout'); end
    if combat ~= h.combat or p.job ~= job or h.actor ~= player_server_id()
        or not gm_character or gm_detect_character() ~= gm_character
        or not state.castTarget(h.data,h.actor,p.name,h.target) then
        return state.cancelHold('player or target changed');
    end
    if r ~= h.report or state.sets[r.name] ~= r.set or h.actions ~= state.actions
        or p.precast.enabled == false or p.precast.set ~= r.name then
        return state.cancelHold('rule or set changed');
    end
    -- Check on every rendered frame while held, including on high refresh displays.
    r.nextCheck = 0;
    state.checkGear(now);
    if state.gearReport ~= r or r.confirmed ~= h.total then return; end
    -- v2.0.4: decide again with the SAME facts as at the start (target, element, cost).
    state.setActionContext('Spell', h.id, h.data, 0x1A);
    state.curElement = state.actionElement('Spell', h.id);
    local rule = state.precastFor(p.name, p.group, job);
    state.curElement = nil;
    state.clearActionContext();
    if not rule or rule.set ~= r.name or rule.automatic ~= p.precast.automatic then
        return state.cancelHold('rule changed');
    end
    -- Detach before calling Ashita, including synchronous packet callbacks.
    p.hold, p.deadline, p.released = nil, now + 4, h.data:sub(5,14);
    local ok, result = pcall(function()
        local bytes = { h.data:byte(1, #h.data) };
        -- Keep the original action header and payload, never the trailing buffer.
        return AshitaCore:GetPacketManager():AddOutgoingPacket(0x1A, bytes);
    end);
    if not ok or result == false then return state.cancelHold('send failed'); end
    state.returnStatus = ('%s released at %d/%d after %.0f ms'):format(p.name,h.total,h.total,1000 * (now - h.start));
end

-- The event may expose a padded backing buffer. Retain the single action only.
function state.actionBytes(e, data)
    local n = tonumber(e.size);
    local declared = math.floor(data:byte(2) / 2) * 4;
    if not n or n == 0 then n = declared > 0 and declared or #data; end
    if n < 16 or n > 64 or n % 4 ~= 0 or n > #data
        or (declared > 0 and declared ~= n) then return nil; end
    return data:sub(1, n);
end

-- v1.6.0 PRECISION MODE ----------------------------------------------------
-- Same principle as LuAshitacast 2.14 (c) ThornyFFXI, MIT license, see
-- LICENSE_LuAshitacast.txt: the outgoing action is held back, the equipment
-- packets are queued first, then the action itself is re-sent, and for spells
-- and ranged attacks the Midcast / Midshot set follows right behind it. The
-- server therefore receives: precast gear -> action -> midcast gear, always in
-- this order and without waiting for a round trip. Implementation is GearMaster's own.
if state.precision == nil then state.precision = true; end
state.elementNames = { [0] = 'Fire', [1] = 'Ice', [2] = 'Wind', [3] = 'Earth', [4] = 'Thunder', [5] = 'Water', [6] = 'Light', [7] = 'Dark' };
state.dayElements = { [0] = 'Fire', [1] = 'Earth', [2] = 'Water', [3] = 'Wind', [4] = 'Ice', [5] = 'Thunder', [6] = 'Light', [7] = 'Dark' };

-- Element of the action being evaluated (spells, and weaponskills that carry one).
function state.actionElement(kind, id)
    local ok, element = pcall(function()
        local res;
        if kind == 'Spell' then res = resources:GetSpellById(id);
        elseif kind == 'Weaponskill' then res = resources:GetAbilityById(id); end
        return res and tonumber(res.Element);
    end);
    if ok and element and state.elementNames[element] then return state.elementNames[element]; end
    return nil;
end

-- Item used by an outgoing 0x37 packet: index at 0x0E, container at 0x10.
function state.itemFromPacket(data)
    local index, bag = data:byte(0x0E + 1), data:byte(0x10 + 1);
    if not index or not bag then return nil; end
    local ok, id, name, castTime = pcall(function()
        local item = inventory:GetContainerItem(bag, index);
        if not item or (item.Count or 0) <= 0 then return nil; end
        local res = resources:GetItemById(item.Id);
        local n = res and res.Name and (res.Name[1] or res.Name[0]);
        return tonumber(item.Id), n, res and tonumber(res.CastTime);
    end);
    if ok and type(name) == 'string' and name ~= '' then return id, name, castTime; end
    return nil;
end

-- A copy of the outgoing packet, limited to its declared size.
function state.packetBytes(e, data)
    local n = tonumber(e.size);
    local declared = math.floor((data:byte(2) or 0) / 2) * 4;
    if not n or n == 0 then n = declared > 0 and declared or #data; end
    if n < 8 or n > 128 or n % 4 ~= 0 or n > #data or (declared > 0 and declared ~= n) then return nil; end
    return data:sub(1, n);
end

function state.inject(id, data)
    local ok, result = pcall(function()
        return AshitaCore:GetPacketManager():AddOutgoingPacket(id, { data:byte(1, #data) }) ~= false;
    end);
    return ok and result == true;
end

-- v1.8.0 LATE MIDCAST ------------------------------------------------------------
-- A Midcast rule with "late" swaps the Midcast set shortly before the spell ends;
-- until then the precast set or an "interim" set (e.g. DT / spell interruption) stays on.
-- Like gFunc.SetMidDelay + InterimEquipSet in LuAshitacast, but without typing numbers:
-- GearMaster measures each spell's real cast time (cast start -> finish) and keeps the
-- shortest of the last five, so Fast Cast, buffs and server speed are already included.
state.castLearn = state.castLearn or {};
function state.learnedCastTime(spellId)
    local list = spellId and state.castLearn[spellId];
    if type(list) ~= 'table' or #list == 0 then return nil; end
    local best = list[1];
    for _, v in ipairs(list) do if v < best then best = v; end end
    return best;
end

function state.rememberCastTime(spellId, seconds)
    if not spellId or type(seconds) ~= 'number' or seconds <= 0 or seconds > 30 then return; end
    local list = state.castLearn[spellId] or {};
    list[#list + 1] = seconds;
    while #list > 5 do table.remove(list, 1); end
    state.castLearn[spellId] = list;
end

-- Called when the cast has started. Plans the late swap or equips right away.
function state.planMidcast(p, now)
    if not p.midcastSet or p.midDone then return; end
    local learned = state.learnedCastTime(p.spellId);
    if p.late and learned then
        local due = now + learned - (state.midLead or 0.8);
        if due > now + 0.05 then
            p.midDue = due;
            state.log(('MIDCAST LATE %s in %.2f s (learned cast %.2f s)'):format(p.name, due - now, learned));
            return;
        end
    elseif p.late then
        state.log('MIDCAST LATE ' .. tostring(p.name) .. ': first cast, measuring the cast time - midcast now');
    end
    p.midDone = true;
    if equip_named_set(p.midcastSet, 'Midcast') then state.returnStatus = 'Spell midcast: ' .. p.name; end
end

-- v1.7.0: facts about the action being evaluated, for Situation conditions.
function state.setActionContext(kind, actionId, data, packetId)
    state.curTargetIndex, state.curMpCost, state.curAbilityType = nil, nil, nil;
    if (kind == 'Job Ability' or kind == 'Pet Ability') and actionId then
        state.curAbilityType = state.abilityTypeOf(actionId);
    end
    if type(data) == 'string' then
        local lo, hi;
        if packetId == 0x37 then lo, hi = data:byte(0x0C + 1), data:byte(0x0D + 1);
        else lo, hi = data:byte(0x08 + 1), data:byte(0x09 + 1); end
        if lo and hi then state.curTargetIndex = lo + hi * 256; end
    end
    if kind == 'Spell' and actionId then
        pcall(function()
            local res = resources:GetSpellById(actionId);
            state.curMpCost = res and tonumber(res.ManaCost or res.MPCost or res.MpCost) or nil;
        end);
    end
end

function state.clearActionContext()
    state.curTargetIndex, state.curMpCost, state.curAbilityType = nil, nil, nil;
end

-- v2.0.4: automatic action handling only with a confirmed character and outside a zone change.
-- Otherwise the player's own action passes untouched.
function state.actionsReady()
    if state.zoning then return false; end
    if not gm_character or not state.dataLoaded then return false; end
    if (state.sidMismatch or 0) > 0 then return false; end
    return gm_detect_character() == gm_character;
end

-- v1.8.1: ability groups by recast timer, the same table LuAshitacast uses.
state.abilityTypes = { [173] = 'Blood Pact: Rage', [174] = 'Blood Pact: Ward', [102] = 'Ready' };
function state.abilityTypeOf(actionId)
    local t;
    pcall(function()
        local res = resources:GetAbilityById(actionId + 0x200);
        t = res and state.abilityTypes[tonumber(res.RecastTimerId) or -1];
    end);
    return t;
end

function state.targetKind(index)
    if type(index) ~= 'number' or index <= 0 then return nil; end
    local me;
    pcall(function() me = AshitaCore:GetMemoryManager():GetParty():GetMemberTargetIndex(0); end);
    if index == me then return 'Self'; end
    if index >= 0x400 then return 'Ally / player'; end
    return 'Enemy / NPC';
end

-- Returns true when the packet was handled (blocked and re-sent behind the gear).
function state.precisionOut(e, kind, name, actionId)
    if not state.precision or not name then return false; end
    if state.forceUntil and os.clock() < state.forceUntil then return false; end
    local job = current_job();
    if job == 'Unknown' then return false; end
    local data = state.packetBytes(e, e.data_modified or e.data);
    if not data then return false; end
    local now = os.clock();
    -- Identical packet again (client resend): it was already sent behind the gear.
    if state.lastActionPacket == data and now - (state.lastActionAt or 0) < 1.5 then
        e.blocked = true;
        return true;
    end
    local group = kind == 'Spell' and spell_group_for_id(actionId) or nil;
    state.curElement = state.actionElement(kind, actionId);
    state.setActionContext(kind, actionId, data, e.id);
    local pre, mid;
    if kind == 'Spell' then
        pre = state.precastFor(name, group, job);
        mid = find_action_rule('Spell', name, 'Midcast', group);
    elseif kind == 'Ranged' then
        pre = find_action_rule('Ranged', 'Ranged', 'Precast', nil);
        mid = find_action_rule('Ranged', 'Ranged', 'Midcast', nil);
    else
        pre = find_action_rule(kind, name, nil, nil);
    end
    state.curElement = nil;
    state.clearActionContext();
    state.timeoutNote = nil;
    state.lastAction = kind .. ': ' .. name;
    if not pre and not mid then return false; end

    state.pendingAction, state.lastDefault = nil, nil;
    state.castSummary = {};
    local preSource = (kind == 'Spell' and 'Precast') or (kind == 'Ranged' and 'Preshot') or nil;
    local preNote;
    if pre then
        if not equip_named_set(pre.set, preSource) then
            preNote = 'gear skipped (' .. tostring(state.status) .. ')';
        else
            local rr = state.gearReport;
            if rr and rr.name == pre.set and #rr.targets > 0 and (rr.unresolved or 0) >= #rr.targets then
                preNote = 'gear missing';
            end
        end
    end
    -- v1.7.0: the original is only blocked AFTER the copy was queued successfully.
    -- (A packet event is never set back to "not blocked".)
    if not state.inject(e.id, data) then
        state.log('PRECISION inject failed for ' .. kind .. ' ' .. name .. ' - original passes unchanged');
        return true;
    end
    e.blocked = true;
    state.lastActionPacket, state.lastActionAt = data, now;
    local midSource = (kind == 'Spell' and 'Midcast') or (kind == 'Ranged' and 'Midshot') or nil;
    local lateMid = kind == 'Spell' and mid and mid.late == true;
    local midNote;
    if lateMid then
        if type(mid.interim) == 'string' and state.sets[mid.interim] then equip_named_set(mid.interim, 'Interim'); end
    elseif mid and midSource then
        if not equip_named_set(mid.set, midSource) then
            midNote = 'midcast gear skipped (' .. tostring(state.status) .. ')';
        else
            local rr = state.gearReport;
            if rr and rr.name == mid.set and #rr.targets > 0 and (rr.unresolved or 0) >= #rr.targets then
                midNote = 'midcast gear missing';
            end
        end
    end
    state.log(('PRECISION %s %s  pre=%s  mid=%s'):format(kind, name, pre and pre.set or '-', mid and mid.set or '-'));

    local p = { kind = kind, name = name, job = job, precision = true, spellId = kind == 'Spell' and actionId or nil,
        group = group, precast = pre, midcastSet = mid and mid.set or nil, midSent = mid ~= nil,
        late = lateMid or nil, midDone = (mid ~= nil and not lateMid) or nil };
    if kind == 'Spell' or kind == 'Ranged' then
        p.phase, p.deadline = 'Precast', now + state.timeouts.precastStart;
    elseif kind == 'Item' then
        p.deadline = now + math.min(30, math.max(4, (tonumber(state.itemCastTime) or 0) / 4 + 3));
    else
        p.deadline = now + state.timeouts.abilityDone;
    end
    state.pendingAction = p;
    state.returnStatus = (lateMid and 'Precast sent, midcast later: ' or mid and 'Precast + midcast sent: ' or 'Gear sent before action: ') .. name;
    if preNote or midNote then
        local notes = {}; if preNote then notes[#notes + 1] = preNote; end; if midNote then notes[#notes + 1] = midNote; end
        state.returnStatus = name .. ': ' .. table.concat(notes, ', ') .. ' - action sent anyway';
    end
    return true;
end

-- v1.8.0 PET ACTIONS ------------------------------------------------------------
-- When the pet starts a move (Blood Pact, Ready, automaton or luopan action) its
-- incoming action packet 0x28 names the move. While it runs, a matching
-- "Pet Action" rule replaces the default set (like HandleDefault + GetPetAction in
-- LuAshitacast). It ends on the pet's completion packet, an interrupt or a timer.
function state.petInfo()
    local ok, idx, sid = pcall(function()
        local mm = AshitaCore:GetMemoryManager();
        local me = mm:GetParty():GetMemberTargetIndex(0);
        local pi = mm:GetEntity():GetPetTargetIndex(me);
        if type(pi) ~= 'number' or pi == 0 then return nil; end
        return pi, mm:GetEntity():GetServerId(pi);
    end);
    if ok and type(idx) == 'number' and type(sid) == 'number' and sid > 0 then return idx, sid; end
    return nil;
end

function state.petActionEnd(reason)
    if not state.petAction then return; end
    state.log(('PET %s %s'):format(reason, tostring(state.petAction.name)));
    state.petAction, state.lastDefault = nil, nil;
end

ashita.events.register('packet_in', 'gearmaster_pet_in', function(e)
    if e.id ~= 0x28 or not state.autoEquip then return; end
    local data = e.data_modified or e.data;
    if type(data) ~= 'string' or #data < 12 then return; end
    local _, petId = state.petInfo();
    if not petId or le_u32(data, 0x05) ~= petId then return; end
    local category = action_category(data);
    if category == 4 or category == 11 or category == 13 then return state.petActionEnd('DONE'); end
    if (category == 8 or category == 12) and state.bitsLE(data, 86, 16) == 28787 then
        return state.petActionEnd('INTERRUPTED');
    end
    if category ~= 7 and category ~= 8 then return; end
    if #data < 32 then return; end
    local actionId = state.bitsLE(data, 213, 17);
    if not actionId or actionId == 0 then return; end
    local now = os.clock();
    local name, deadline;
    if category == 7 then
        local message = state.bitsLE(data, 230, 10);
        pcall(function()
            if message == 43 then
                name = resources:GetString('monsters.abilities', actionId - 256);
            else
                local res = resources:GetAbilityById(actionId + 512);
                name = res and res.Name and (res.Name[1] or res.Name[0]);
            end
        end);
        deadline = now + (state.petSkillDelay or 4.0);
    else
        local castTime;
        pcall(function()
            local res = resources:GetSpellById(actionId);
            name = res and res.Name and (res.Name[1] or res.Name[0]);
            castTime = res and tonumber(res.CastTime);
        end);
        deadline = now + (castTime or 0) / 4 + 1.0;
    end
    if type(name) ~= 'string' or name == '' then name = 'Pet move #' .. actionId; end
    name = name:gsub('%z.*$', '');
    state.petAction = { name = name, kind = category == 8 and 'Spell' or 'Ability', deadline = deadline };
    state.lastPetActionName = name;
    state.lastDefault = nil;
    state.log(('PET START %s (%s)'):format(name, state.petAction.kind));
end);

-- Outgoing action packet 0x1A: category at 0x0A, action parameter at 0x0C.
-- Outgoing item use 0x37. Precision mode first, then the classic 1.5.1 logic.
ashita.events.register('packet_out', 'gearmaster_item_out', function(e)
    if e.id ~= 0x37 or e.blocked or e.injected or not state.autoEquip then return; end
    if not state.actionsReady() then return; end
    local data = e.data_modified or e.data;
    if type(data) ~= 'string' or #data < 0x12 then return; end
    local _, name, castTime = state.itemFromPacket(data);
    if not name then return; end
    local busy = state.busyCasting();
    if busy then state.log('BUSY  Item ' .. name .. ' - ' .. busy .. ', gear unchanged'); return; end
    state.itemCastTime = castTime;
    state.log('OUT   Item ' .. name);
    if state.precisionOut(e, 'Item', name, nil) then return; end
    if state.precision then return; end
    -- Classic: equip right away, the item packet is not held back.
    if state.forceUntil and os.clock() < state.forceUntil then return; end
    state.setActionContext('Item', nil, data, 0x37);
    local rule = find_action_rule('Item', name, nil, nil);
    state.clearActionContext();
    if rule and equip_named_set(rule.set) then
        state.pendingAction = { kind = 'Item', name = name, job = current_job(),
            deadline = os.clock() + math.min(30, math.max(4, (tonumber(castTime) or 0) / 4 + 3)) };
    end
end);

ashita.events.register('packet_out', 'gearmaster_action_out', function(e)
    if e.id ~= 0x1A or e.blocked or e.injected or not state.autoEquip then return; end
    if not state.actionsReady() then return; end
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
    elseif category == 16 then
        kind = 'Ranged'; name = 'Ranged';
    end
    local busy = kind and state.busyCasting();
    if busy then
        state.log(('BUSY  %s %s - %s, gear unchanged'):format(kind, tostring(name), busy));
        return;
    end
    local old = state.pendingAction;
    if kind and state.precision and not (old and old.hold) then
        if old and old.prepared then state.pendingAction = nil; end
        state.log(('OUT   %s %s'):format(kind, tostring(name)));
        if state.precisionOut(e, kind, name, actionId) then return; end
        return;
    end
    if old and old.released and old.phase == 'Precast' and old.deadline > os.clock()
        and old.released == data:sub(5,14) then e.blocked = true; return; end
    if old and old.hold then
        if category == 3 and actionId == old.hold.id and data:sub(5,10) == old.hold.data:sub(5,10) then
            e.blocked = true; return;
        end
        state.cancelHold('another action');
    end
    if not kind then return; end
    local before, priorReport = state.pendingAction, state.gearReport;
    state.log(('OUT   %s %s'):format(kind, tostring(name)));
    if kind == 'Ranged' then
        if state.forceUntil and os.clock() < state.forceUntil then return; end
        state.setActionContext('Ranged', nil, data, 0x1A);
        local pre = find_action_rule('Ranged', 'Ranged', 'Precast', nil);
        local mid = find_action_rule('Ranged', 'Ranged', 'Midcast', nil);
        state.clearActionContext();
        if pre and not equip_named_set(pre.set, 'Preshot') then pre = nil; end
        if pre or mid then
            state.pendingAction = { kind = 'Ranged', name = 'Ranged', job = current_job(), phase = 'Precast',
                deadline = os.clock() + state.timeouts.precastStart, midcastSet = mid and mid.set or nil };
        end
        return;
    end
    state.setActionContext(kind, actionId, data, 0x1A);
    match_action(kind, name, kind == 'Spell' and actionId or nil);
    state.clearActionContext();
    local p, r = state.pendingAction, state.gearReport;
    if kind ~= 'Spell' or not name or not p or p == before or not r or not p.precast
        or r.source ~= 'Precast' or not state.isFastCast(p.precast.set)
        or p.precast.set ~= r.name then return; end
    local total, combat = #r.targets, combat_state();
    if total == 0 or (combat ~= 'Engaged' and combat ~= 'Idle') then return; end
    local now = os.clock();
    -- A newly equipped set has already been checked in this callback.
    if p.preparedGear or r == priorReport then
        r.nextCheck = 0;
        state.checkGear(now, true);
    end
    if r ~= state.gearReport then e.blocked = true; return state.cancelHold('profile changed'); end
    -- v1.7.0: decide BEFORE blocking. 1.5.1 blocked first and then tried to
    -- un-block when the FastCast set was already complete; that spell was lost.
    if r.confirmed == total then
        state.returnStatus = ('%s ready at %d/%d'):format(name,total,total);
        return;
    end
    -- Stop the original before any fallible validation of a pending change.
    e.blocked = true;
    data = state.actionBytes(e, data);
    if not data then return state.cancelHold('invalid action size'); end
    local actor = player_server_id();
    if not actor then return state.cancelHold('player unavailable'); end
    local target = state.castTarget(data,actor,name);
    if not target then return state.cancelHold('target unavailable'); end
    if r.unresolved > 0 then return state.cancelHold('unresolved equipment'); end
    p.hold = { data=data, actor=actor, report=r, id=actionId, start=now, total=total,
        combat=combat, actions=state.actions, target=target };
    p.deadline = now + 1.20;
    state.returnStatus = ('Waiting for %s: FastCast %d/%d'):format(name,r.confirmed,total);
end);

-- Zone and inventory bookkeeping (0x0A zone in, 0x0B zone out, 0x1D-0x20 inventory).
ashita.events.register('packet_in', 'gearmaster_state_in', function(e)
    local id = e.id;
    if id == 0x0B then
        state.zoneEvent(true);
    elseif id == 0x0A then
        state.zoneEvent(false);
        -- Diagnostic only (needs /gm log on): raw bytes around the area where the
        -- zone packet may carry the weather, to find out the correct offset.
        if state.logEnabled and type(e.data) == 'string' then
            local d, parts = e.data, {};
            for pos = 0x60, 0x71 do parts[#parts + 1] = ('%02X'):format(d:byte(pos + 1) or 0); end
            state.log('ZONEPACKET size=' .. #d .. ' bytes[60..71]=' .. table.concat(parts, ' '));
        end
        -- The zone packet carries the current weather as a 16-bit value at 0x68
        -- (seen in logs: 1 = Sunshine, 14 = Thunder). Later changes arrive as 0x57.
        if type(e.data) == 'string' and #e.data >= 0x6A then
            local w = e.data:byte(0x69) + e.data:byte(0x6A) * 256;
            if w <= 19 then
                state.weather, state.weatherCache = w, nil;
                state.log('WEATHER ' .. tostring(w) .. ' = ' .. state.weatherText() .. '  (zone packet)');
            end
        end
    elseif id == 0x57 then
        local data = e.data;
        if type(data) == 'string' and #data >= 10 then
            local w = data:byte(9) + data:byte(10) * 256;
            if w <= 19 then
                state.weather, state.weatherCache = w, nil;
                state.log('WEATHER ' .. tostring(w) .. ' = ' .. state.weatherText() .. '  (packet 0x57)');
            end
        end
    elseif id == 0x1D or id == 0x1E or id == 0x1F or id == 0x20 then
        state.invDirty();
    elseif id == 0x1B and type(e.data) == 'string' and #e.data >= 0x62 then
        -- v1.7.0: encumbrance flags, one bit per equipment slot at 0x60 (as in LuAshitacast).
        local lo, hi = e.data:byte(0x60 + 1), e.data:byte(0x61 + 1);
        local enc, list = {}, {};
        for slot = 0, 15 do
            local byte = slot < 8 and lo or hi;
            if math.floor(byte / 2 ^ (slot % 8)) % 2 == 1 then
                enc[slot] = true;
                list[#list + 1] = equipped_slot_map[slot];
            end
        end
        local text = table.concat(list, ', ');
        if text ~= (state.encumberedText or '') then
            state.encumbered, state.encumberedText, state.lastDefault = enc, text, nil;
            state.gearReport = nil; -- re-send the current set for slots that were just released
            state.log('ENCUMBRANCE ' .. (text ~= '' and text or 'none'));
            if text ~= '' then state.status = 'Sealed by the game (skipped): ' .. text; end
        end
    end
end);

-- Only finish on an incoming action event from our own character.
-- tick_defaults recovers if the completion event never arrives.
ashita.events.register('packet_in', 'gearmaster_action_in', function(e)
    if e.id ~= 0x28 or not state.autoEquip or not state.pendingAction or state.pendingAction.prepared then return; end
    local data = e.data_modified or e.data;
    if type(data) ~= 'string' or #data < 12 then return; end
    local me = player_server_id();
    if not me or le_u32(data, 0x05) ~= me then return; end
    local category = action_category(data);
    if state.pendingAction.hold then
        if category == 8 or category == 4 then state.cancelHold('other spell event'); end
        return;
    end
    local kind = state.pendingAction.kind;
    -- v2.0.4: the game names the spell in its own events (checked with a live log: start and
    -- interrupt carry it at bit 213, completion at bit 86). An event for ANOTHER spell is ignored.
    local want = kind == 'Spell' and tonumber(state.pendingAction.spellId) or nil;
    if want and want > 0 and (category == 8 or category == 4) then
        local got = category == 4 and state.bitsLE(data, 86, 16) or state.bitsLE(data, 213, 17);
        if type(got) == 'number' and got > 0 and got ~= 24931 and got ~= 28787 and got ~= want then
            state.log(('OTHER SPELL EVENT ignored (cat %d, id %d, waiting for %d)'):format(category, got, want));
            return;
        end
    end
    -- Own spell (8) or ranged attack (12) interrupted: param 28787. Without this the
    -- precast/midcast set would stay on until the timeout.
    if ((kind == 'Spell' and category == 8) or (kind == 'Ranged' and category == 12))
        and state.bitsLE(data, 86, 16) == 28787 then
        local name = state.pendingAction.name;
        state.log(('INTERRUPTED %s  [packet id %s]'):format(tostring(name), tostring(state.bitsLE(data, 213, 17))));
        state.pendingAction, state.lastDefault = nil, nil;
        state.timeoutNote = tostring(name) .. ' interrupted. Default rules resumed.';
        state.returnStatus = state.timeoutNote;
        apply_default(true);
        return;
    end
    if kind == 'Spell' then
        state.spellDebug = ('Own spell action packet category: %s'):format(tostring(category));
    end
    -- FFXI action category 8 denotes the spell's casting-start animation.
    -- Switch to Midcast only for our own pending spell, never on another player's cast.
    if ((kind == 'Spell' and category == 8) or (kind == 'Ranged' and category == 12))
        and state.pendingAction.phase == 'Precast' then
        local pending = state.pendingAction;
        if os.clock() >= pending.deadline or pending.job ~= current_job() then
            state.log('LATE START ignored for ' .. tostring(pending.name));
            state.pendingAction, state.lastDefault = nil, nil;
            state.timeoutNote = pending.job ~= current_job() and 'Action cleared on job change.'
                or ('Timed out: ' .. tostring(pending.name) .. '. Default rules resumed.');
            return;
        end
        if not pending.midSent then state.recordPhase(kind == 'Ranged' and 'Preshot' or 'Precast'); end
        pending.phase = 'Midcast';
        pending.deadline = os.clock() + (kind == 'Ranged' and 8 or state.castWindow(pending));
        state.log((kind == 'Ranged' and 'SHOT START ' or 'CAST START ') .. tostring(pending.name)
            .. ('  [id %s, packet id %s]'):format(tostring(pending.spellId), tostring(state.bitsLE(data, 213, 17))));
        pending.castStartAt = os.clock();
        if pending.midcastSet and not pending.midSent and kind == 'Ranged' then
            if equip_named_set(pending.midcastSet, 'Midshot') then state.returnStatus = 'Ranged midshot'; end
        elseif kind == 'Spell' and pending.late then
            -- v1.8.0: classic mode puts the interim set on now; both modes plan the late swap.
            if not pending.precision and type(pending.interim) == 'string' and state.sets[pending.interim] then
                equip_named_set(pending.interim, 'Interim');
            end
            state.planMidcast(pending, pending.castStartAt);
        elseif pending.midcastSet and not pending.midSent then
            if equip_named_set(pending.midcastSet, 'Midcast') then
                state.returnStatus = 'Spell midcast: ' .. pending.name;
            end
        end
        return;
    end
    local complete = (kind == 'Weaponskill' and category == 3)
        or (kind == 'Spell' and category == 4)
        or (kind == 'Ranged' and category == 2)
        or (kind == 'Item' and category == 5)
        or ((kind == 'Job Ability' or kind == 'Pet Ability')
            and (category == 6 or category == 14 or category == 15));
    if complete then
        state.log('COMPLETE ' .. tostring(kind) .. ' ' .. tostring(state.pendingAction.name)
            .. ('  [packet id %s, param %s]'):format(tostring(state.bitsLE(data, 213, 17)), tostring(state.bitsLE(data, 86, 16))));
        if kind == 'Spell' then
            state.recordPhase('Midcast');
            local p = state.pendingAction;
            if p.castStartAt then
                local took = os.clock() - p.castStartAt;
                state.rememberCastTime(p.spellId, took);
                if p.late then state.log(('CAST TIME %s %.2f s (midcast %s)'):format(p.name, took, p.midDone and 'on' or 'NOT on yet')); end
            end
        end
        if kind == 'Ranged' then state.recordPhase('Midshot'); end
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
    for _, mode in ipairs({ 'Idle', 'Engaged', 'Resting' }) do
        local selected = cfg[mode] or '(none)';
        local label = mode == 'Engaged' and 'TP / Engaged' or (mode == 'Resting' and 'Resting (/heal)' or 'Idle');
        if imgui.BeginCombo(label .. '##default_' .. mode, selected) then
            if imgui.Selectable('(none)', selected == '(none)') then
                local was = cfg[mode];
                cfg[mode] = nil;
                if not state.saveOrRevert() then cfg[mode] = was; end
                state.lastDefault = nil;
            end
            for name, set in pairs(state.sets) do
                if (set._job or 'Any') == job or (set._job or 'Any') == 'Any' then
                    if imgui.Selectable(name, name == selected) then
                        local was = cfg[mode];
                        cfg[mode] = name;
                        if not state.saveOrRevert() then cfg[mode] = was; end
                        state.lastDefault = nil;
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
    local beforeList, beforeEngaged;
    for i, name in ipairs(options) do
        imgui.Text((cfg.Engaged == name and '[ACTIVE] ' or '') .. name);
        imgui.SameLine();
        if imgui.Button('Use##tpuse_' .. i) then select_tp(name); end
        imgui.SameLine();
        if imgui.Button('Remove##tpremove_' .. i) then
            beforeList, beforeEngaged = {}, cfg.Engaged;
            for k, v in ipairs(cfg.TPVariants) do beforeList[k] = v; end
            for k = #cfg.TPVariants, 1, -1 do
                if cfg.TPVariants[k] == name then table.remove(cfg.TPVariants, k); end
            end
            if cfg.Engaged == name then cfg.Engaged = cfg.TPVariants[1]; end
            if not state.saveOrRevert() then cfg.TPVariants, cfg.Engaged = beforeList, beforeEngaged; end
            state.lastDefault = nil;
        end
    end
    if imgui.BeginCombo('Add TP variant', state.tpCandidate ~= '' and state.tpCandidate or '(select set)') then
        for name, set in pairs(state.sets) do
            if set._job == job or set._job == 'Any' or set._job == nil then
                if imgui.Selectable(name, name == state.tpCandidate) then state.tpCandidate, state.tpCandidateJob = name, job; end
            end
        end
        imgui.EndCombo();
    end
    if state.tpCandidate ~= '' and state.tpCandidateJob and state.tpCandidateJob ~= job then state.tpCandidate = ''; end
    if imgui.Button('Register TP variant') and state.tpCandidate ~= '' then
      local usable, why = state.setUsable(state.tpCandidate, job);
      if not usable then
        state.status = ('Not registered: %s.'):format(tostring(why));
        state.tpCandidate = '';
      else
        -- v2.0.4: compare with the registered list itself, not with the shown options
        -- (the active Engaged set is shown even when it is not registered yet).
        local before = {};
        for i, n in ipairs(cfg.TPVariants) do before[i] = n; end
        local oldEngaged = cfg.Engaged;
        if cfg.Engaged and cfg.Engaged ~= state.tpCandidate then
            local has = false;
            for _, n in ipairs(cfg.TPVariants) do if n == cfg.Engaged then has = true; end end
            if not has then cfg.TPVariants[#cfg.TPVariants + 1] = cfg.Engaged; end
        end
        local found = false;
        for _, n in ipairs(cfg.TPVariants) do if n == state.tpCandidate then found = true; end end
        if not found then cfg.TPVariants[#cfg.TPVariants + 1] = state.tpCandidate; end
        if not cfg.Engaged then cfg.Engaged = state.tpCandidate; end
        if state.saveOrRevert() then state.tpCandidate = ''; else cfg.TPVariants, cfg.Engaged = before, oldEngaged; end
      end
    end
    if imgui.CollapsingHeader('ADVANCED  /  Commands & aftercast##gm_default_advanced') then
        imgui.TextWrapped('Commands: /gm help | /gm auto on|off | /gm set <set> [seconds] | /gm set off | /gm equip <slot> <item> | /gm mode <name> [value] | /gm tp next|list|<set> | /gm lock <slot> | /gm unlock <slot|all> | /gm naked | /gm lockstyle <set>|off | /gm precision on|off | /gm check | /gm cast <spell> <t> | /gm status | /gm env | /gm overlay | /gm batch on|off|all | /gm log on|off|clear');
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
    if clicked then
        if gm_action_page ~= id then state.editOrigin, state.buffEditOrigin = nil, nil; end
        gm_action_page = id; gm_action_return_to_rules = false;
    end
end

-- v2.0.0: side navigation for the Action Manager -------------------------------
state.actionNav = {
    { 'EVERY DAY' },
    { 'overview', 'Overview' }, { 'defaults', 'Idle & TP' }, { 'weaponskills', 'Weaponskills' },
    { 'spells', 'Spells & Abilities' }, { 'pets', 'Pet Actions' }, { 'ranged', 'Ranged & Items' },
    { 'SPECIAL CASES' },
    { 'buffs', 'Buff Sets' }, { 'situations', 'Situations' }, { 'modes', 'Modes' }, { 'layers', 'Layers & Locks' },
    { 'TOOLS' },
    { 'rules', 'All my rules' }, { 'advanced', 'Advanced' },
};

function state.drawActionNav()
    for _, item in ipairs(state.actionNav) do
        if not item[2] then
            imgui.Spacing();
            imgui.TextColored({ 0.55, 0.62, 0.72, 1.0 }, ' ' .. item[1]);
        else
            local active = gm_action_page == item[1];
            imgui.PushStyleColor(0, active and { 0.97, 0.84, 0.61, 1.0 } or { 0.87, 0.91, 0.95, 1.0 });
            imgui.PushStyleColor(24, { 0.17, 0.13, 0.06, 1.0 }); -- Header (selected)
            if imgui.Selectable((active and '> ' or '   ') .. item[2] .. '##gm_nav_' .. item[1], active) then
                if gm_action_page ~= item[1] then state.editOrigin, state.buffEditOrigin = nil, nil; end
                gm_action_page = item[1];
                gm_action_return_to_rules = false;
            end
            imgui.PopStyleColor(2);
        end
    end
end

function state.drawActionManagerFrame(body)
    imgui.BeginChild('gm_act_nav', { 215, 0 }, ImGuiChildFlags_Borders);
    state.drawActionNav();
    imgui.EndChild();
    imgui.SameLine();
    imgui.BeginChild('gm_act_main', { 0, 0 }, ImGuiChildFlags_None);
    body();
    imgui.EndChild();
end

-- Overview: what happens right now, a summary per area, and problems to fix.
function state.drawActionsOverview()
    local gold, dim, good, warn, bad, white = { 0.96, 0.79, 0.49, 1.0 }, { 0.66, 0.72, 0.80, 1.0 }, { 0.44, 0.82, 0.48, 1.0 },
        { 0.90, 0.72, 0.36, 1.0 }, { 0.91, 0.47, 0.44, 1.0 }, { 1, 1, 1, 1 };
    local job = state.activeJob or current_job();
    local combat = combat_state() or 'Unknown';
    local function toggle(label, on, id)
        imgui.PushStyleColor(21, on and { 0.12, 0.29, 0.16, 1.0 } or { 0.20, 0.10, 0.10, 1.0 });
        local c = imgui.Button(label .. (on and ': ON' or ': OFF') .. '##' .. id);
        imgui.PopStyleColor(1);
        return c;
    end
    if toggle('AUTO EQUIP', state.autoEquip, 'gm_ov_auto') then
        state.autoEquip = not state.autoEquip;
        state.timeoutNote, state.pendingAction, state.lastDefault = nil, nil, nil;
    end
    imgui.SameLine();
    if toggle('PRECISION', state.precision, 'gm_ov_prec') then
        state.precision = not state.precision;
        if state.pendingAction and state.pendingAction.hold then state.cancelHold('timing mode changed'); end
        save_overlay_settings();
    end
    imgui.SameLine();
    imgui.TextColored(dim, '   Job ' .. tostring(job));
    imgui.Spacing();

    -- RIGHT NOW
    imgui.BeginChild('gm_ov_now', { 0, 96 }, ImGuiChildFlags_Borders);
    imgui.TextColored(gold, 'RIGHT NOW');
    local wearing, because = '-', '-';
    if job ~= 'Unknown' and combat ~= 'Unknown' then
        local ok, name, buffRule, sit = pcall(state.pickDefault, job, combat);
        if ok and name then
            wearing = name;
            because = sit and (sit.petAction and ('Pet move ' .. tostring(sit.name)) or sit.petOut and ('Pet out (' .. tostring(sit.name) .. ')')
                or ('Situation ' .. tostring(sit.trigger or combat))) or buffRule and ('Buff ' .. tostring(buffRule.buffId)) or ('Normal ' .. combat .. ' set');
        elseif ok then
            because = 'no set chosen for ' .. combat;
        end
    end
    if state.forceUntil and os.clock() < state.forceUntil and state.forceSet then
        wearing, because = state.forceSet, ('Set hold (/gm set), %.0f s left'):format(state.forceUntil - os.clock());
    elseif not state.autoEquip then
        because = 'Auto Equip is OFF (' .. because .. ')';
    end
    local r = state.gearReport;
    local gearText, gearColor = 'no check yet', dim;
    if r then
        local missing = #r.targets - r.confirmed;
        gearText = missing <= 0 and ('all ' .. #r.targets .. ' slots OK') or (missing .. ' of ' .. #r.targets .. ' slots not confirmed');
        gearColor = missing <= 0 and good or warn;
    end
    imgui.TextColored(dim, 'State'); imgui.SameLine(); imgui.Text(combat);
    imgui.SameLine(0, 30); imgui.TextColored(dim, 'Wearing'); imgui.SameLine(); imgui.TextColored(gold, wearing);
    imgui.SameLine(0, 30); imgui.TextColored(dim, 'Because'); imgui.SameLine(); imgui.Text(because);
    imgui.SameLine(0, 30); imgui.TextColored(dim, 'Gear'); imgui.SameLine(); imgui.TextColored(gearColor, gearText);
    imgui.TextColored(dim, 'Last action: ' .. tostring(state.lastAction or '-') .. (state.returnStatus and ('   |   ' .. state.returnStatus) or ''));
    imgui.EndChild();
    imgui.Spacing();

    -- Summary cards
    local cfg = type(state.defaults[job]) == 'table' and state.defaults[job] or {};
    local function count(pred)
        local n, names = 0, {};
        for _, rr in ipairs(state.actions) do
            if ((rr.job or 'Any') == 'Any' or rr.job == job) and pred(rr) then
                n = n + 1;
                if #names < 3 and type(rr.name) == 'string' then names[#names + 1] = rr.name == '*' and 'all' or rr.name; end
            end
        end
        return n, table.concat(names, ', ');
    end
    local wsN, wsNames = count(function(rr) return rr.actionType == 'Weaponskill'; end);
    local spN, spNames = count(function(rr) return rr.actionType == 'Spell' or rr.actionType == 'Job Ability' or rr.actionType == 'Ability' or rr.actionType == 'Pet Ability'; end);
    local petN = #state.petPageRules(job) + ((cfg.PetIdle or cfg.PetEngaged) and 1 or 0);
    local buffN = 0;
    for _, b in ipairs(state.buffRules or {}) do if (b.job or 'Any') == 'Any' or b.job == job then buffN = buffN + 1; end end
    local sits = type(cfg.Situations) == 'table' and cfg.Situations or {};
    local actSit = job ~= 'Unknown' and state.situationForState(job, combat_state() or 'Idle') or nil;
    local setCount = (cfg.Idle and 1 or 0) + (cfg.Engaged and 1 or 0) + (cfg.Resting and 1 or 0);
    local cards = {
        { 'defaults', 'IDLE & TP', ('Idle: %s  TP: %s  Rest: %s'):format(cfg.Idle or '-', cfg.Engaged or '-', cfg.Resting or '-'), setCount .. ' of 3 set' },
        { 'weaponskills', 'WEAPONSKILLS', wsN > 0 and wsNames or 'nothing yet', wsN .. ' rules' },
        { 'spells', 'SPELLS & ABILITIES', spN > 0 and spNames or 'nothing yet', spN .. ' rules' },
        { 'pets', 'PET ACTIONS', petN > 0 and (petN .. ' rules') or 'nothing yet', state.petAction and 'active now' or (state.petName() and 'pet is out' or 'no pet out') },
        { 'buffs', 'BUFF SETS', buffN > 0 and (buffN .. ' buffs with own sets') or 'nothing yet', buffN .. ' rules' },
        { 'situations', 'SITUATIONS', #sits > 0 and (#sits .. ' situations') or 'nothing yet', actSit and ('active: ' .. tostring(actSit.set)) or 'none active' },
    };
    local avail = imgui.GetContentRegionAvail();
    local aw = tonumber(type(avail) == 'table' and (avail.x or avail[1]) or avail) or 900;
    local cw = math.max(180, math.floor((aw - 24) / 3));
    for i, c in ipairs(cards) do
        if (i - 1) % 3 ~= 0 then imgui.SameLine(); end
        imgui.PushStyleColor(21, { 0.04, 0.09, 0.16, 1.0 });
        imgui.PushStyleColor(5, { 0.54, 0.42, 0.21, 1.0 });
        local short = c[3];
        local maxChars = math.max(16, math.floor(cw / 7.5) - 2);
        if #short > maxChars then short = short:sub(1, maxChars - 3) .. '...'; end
        if imgui.Button(('%s\n%s\n%s##gm_ov_card_%s'):format(c[2], short, c[4], c[1]), { cw, 72 }) then
            gm_action_page = c[1];
        end
        imgui.PopStyleColor(2);
    end
    imgui.Spacing();

    -- Needs attention
    local problems = {};
    for _, pr in ipairs(state.checkSets()) do
        problems[#problems + 1] = { color = bad, text = ('Set "%s": %s is saved under %s (belongs to %s)'):format(pr.set, pr.item, pr.slot, pr.belongs), set = pr.set };
    end
    if r and type(r.issues) == 'table' then
        for _, line in ipairs(r.issues) do problems[#problems + 1] = { color = warn, text = tostring(line) }; end
    end
    if not state.autoEquip then problems[#problems + 1] = { color = warn, text = 'Auto equip is OFF: no automatic swaps.' }; end
    imgui.BeginChild('gm_ov_attention', { 0, math.min(220, 40 + 24 * math.max(1, #problems)) }, ImGuiChildFlags_Borders);
    imgui.TextColored(gold, 'NEEDS ATTENTION');
    if #problems == 0 then imgui.TextColored(good, 'Nothing - everything looks fine.'); end
    for i, pr in ipairs(problems) do
        if i > 8 then imgui.TextColored(dim, ('... and %d more'):format(#problems - 8)); break; end
        imgui.TextColored(pr.color, 'o');
        imgui.SameLine();
        imgui.Text(pr.text);
        if pr.set and state.sets[pr.set] then
            imgui.SameLine();
            if imgui.SmallButton('Open set##gm_ov_fix_' .. i) then
                state.activePage = 'Saved Sets';
                state.selectedSet = pr.set;
            end
        end
    end
    imgui.EndChild();
end

local function gm_action_page_header(title, description)
    if gm_action_return_to_rules and (gm_action_page == 'spells' or gm_action_page == 'weaponskills' or gm_action_page == 'buffs') then
        if imgui.Button('< BACK TO ALL MY RULES##gm_action_back_rules') then
            gm_action_page = 'rules';
            gm_action_return_to_rules = false;
            state.editOrigin, state.buffEditOrigin = nil, nil; -- v2.0.4: the edit was abandoned
        end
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
        state.drawActionsOverview();
        if true then return; end
        local cfg = state.defaults[state.activeJob] or {};
        local ruleCount = 0;
        for _, r in ipairs(state.actions) do if (r.job or 'Any') == state.activeJob then ruleCount = ruleCount + 1; end end
        for _, r in ipairs(state.buffRules) do if (r.job or 'Any') == state.activeJob then ruleCount = ruleCount + 1; end end
        imgui.TextColored({ 0.96, 0.79, 0.48, 1.0 }, 'ROYAL ACTION CENTER');
        imgui.TextColored({ 0.66, 0.77, 0.87, 1.0 }, 'Manage automatic equipment rules for your current job.');
        state.gearDetails();
        imgui.Spacing();
        gm_action_caption('JOB  /', state.activeJob);
        imgui.SameLine();
        imgui.TextColored({ 0.66, 0.77, 0.87, 1.0 }, '  COMBAT  /  ' .. (combat_state() or 'Unknown'));
        imgui.SameLine();
        imgui.PushStyleColor(21, state.autoEquip and { 0.26, 0.33, 0.16, 1.0 } or { 0.15, 0.20, 0.30, 1.0 });
        if imgui.Button(state.autoEquip and 'AUTO EQUIP: ON##gm_action_auto' or 'AUTO EQUIP: OFF##gm_action_auto') then
            state.autoEquip = not state.autoEquip;
            state.timeoutNote = nil;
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
        gm_action_tile('layers', 'LAYERS & LOCKS', 'Overlay sets and slot locks', tileWidth);
        imgui.SameLine();
        gm_action_tile('situations', 'SITUATIONS', 'Weather, day, HP/MP/TP, modes ...', tileWidth);
        gm_action_tile('ranged', 'RANGED & ITEMS', 'Preshot, midshot and item use', tileWidth);
        imgui.SameLine();
        gm_action_tile('modes', 'MODES', 'Your own switches for macros', tileWidth);
        gm_action_tile('pets', 'PET ACTIONS', 'Gear while your pet uses a move', tileWidth);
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
    if gm_action_page == 'situations' then
        gm_action_page_header('SITUATIONS', 'Equipment that depends on weather, day, HP/MP/TP, subjob, zone or target.');
        state.drawSituations();
        return;
    end
    if gm_action_page == 'layers' then
        gm_action_page_header('LAYERS & LOCKS', 'Build small overlay sets on top of a base set, and lock slots.');
        state.drawLayers();
        return;
    end
    if gm_action_page == 'ranged' then
        gm_action_page_header('RANGED & ITEMS', 'Equipment for ranged attacks and for using items.');
        state.drawRangedItems();
        return;
    end
    if gm_action_page == 'pets' then
        gm_action_page_header('PET ACTIONS', 'Blood Pacts, Ready moves, automaton and luopan actions.');
        state.drawPetActions();
        return;
    end
    if gm_action_page == 'modes' then
        gm_action_page_header('MODES', 'Create your own switches and change them with a macro.');
        state.drawModes();
        return;
    end
    if gm_action_page == 'advanced' then
        gm_action_page_header('ADVANCED', 'Timing, TP variants, aftercast and diagnostic information.');
        imgui.TextColored({ 0.96, 0.79, 0.49, 1.0 }, 'TIMING');
        local prec = { state.precision ~= false };
        if imgui.Checkbox('Precision mode (recommended)##gm_precision', prec) then
            state.precision = prec[1];
            if state.pendingAction and state.pendingAction.hold then state.cancelHold('timing mode changed'); end
            save_overlay_settings();
        end
        imgui.TextWrapped(state.precision
            and 'ON: every action waits a moment, the gear is sent first, then the action, then the Midcast/Midshot set - in this order, like LuAshitacast. Weaponskill and ability sets are guaranteed to be on before the server uses them.'
            or 'OFF: classic 1.5.1 timing. Weaponskill and ability gear is sent right after the action; Midcast follows when the server reports the cast start.');
        local lead = { state.midLead or 0.8 };
        imgui.PushItemWidth(220);
        if imgui.SliderFloat('Late midcast: seconds before the end##gm_midlead', lead, 0.3, 2.5, '%.1f s') then
            state.midLead = math.floor(lead[1] * 10 + 0.5) / 10;
            save_overlay_settings();
        end
        imgui.PopItemWidth();
        imgui.TextWrapped('Only for spells with "Swap Midcast just before the spell finishes". Higher = safer with lag. 0.8 s works for most connections.');
        local ao = { state.autoOrder ~= false };
        if imgui.Checkbox('HP/MP-safe swap order (recommended)##gm_autoorder', ao) then
            state.autoOrder = ao[1];
            save_overlay_settings();
        end
        imgui.TextWrapped('Weapons first, then gear that adds HP/MP before gear that removes it, so your current HP/MP is not cut off while swapping. Per slot you can force "Early" or "Late" in Saved Sets > Edit set.');
        local batchLabels = { [true] = 'Precast + changes of 9+ slots (default)', [false] = 'Off (one packet per slot)', all = 'All changes of 2+ slots (experiment)' };
        if imgui.BeginCombo('Set packet (0x51)##gm_batch', batchLabels[state.equipBatch] or batchLabels[true]) then
            for _, v in ipairs({ true, false, 'all' }) do
                if imgui.Selectable(batchLabels[v], state.equipBatch == v) then state.equipBatch = v; save_overlay_settings(); end
            end
            imgui.EndCombo();
        end
        imgui.Spacing();
        imgui.TextColored({ 0.96, 0.79, 0.49, 1.0 }, 'SET CHECK');
        local problems = state.checkSets();
        if #problems == 0 then
            imgui.TextColored({ 0.55, 0.88, 0.55, 1.0 }, 'All items are saved in slots where they can be worn.');
        else
            imgui.TextColored({ 0.90, 0.50, 0.45, 1.0 }, ('%d item(s) cannot be worn where they are saved - fix them in Saved Sets > EDIT SET:'):format(#problems));
            for _, pr in ipairs(problems) do
                imgui.Text(('  %s  /  %s:  %s   (belongs to %s)'):format(pr.set, pr.slot, pr.item, pr.belongs));
            end
        end
        imgui.Spacing();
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
        -- v2.0.4: a pending "CONFIRM DELETE" belongs to this job and these rule lists.
        -- Any change (job, restore, other edits) asks again instead of deleting another rule.
        local sig = table.concat({ tostring(job), tostring(state.actions), #state.actions,
            tostring(state.buffRules), #state.buffRules, tostring(state.setsRev or 0) }, '|');
        if state.librarySig ~= sig then
            state.librarySig = sig;
            gm_library_confirm, gm_library_selected = '', '';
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
                local midRule;
                for _, item in ipairs(group.entries) do
                    if item.rule.phase == 'Precast' then pre = item.rule.set;
                    elseif item.rule.phase == 'Midcast' then mid = item.rule.set; midRule = item.rule;
                    else regular = item.rule.set; end
                end
                local subtitle = group.kind == 'Spell'
                    and ('Precast: ' .. (pre or '-') .. '  |  Midcast: ' .. (mid or '-') .. ((midRule and midRule.late) and ' (late)' or ''))
                    or group.kind == 'Ranged' and ('Preshot: ' .. (pre or '-') .. '  |  Midshot: ' .. (mid or '-'))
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
                        state.editOrigin = { kind = group.kind, name = group.name, job = rule.job or 'Any', scope = group.scope };
                        if group.kind == 'Pet Action' or rule.scope == 'abilityType' then
                            gm_action_page = 'pets';
                            if group.kind == 'Pet Action' then
                                state.petEdit = rule;
                                state.petForm = { name = { rule.name == '*' and '' or rule.name }, set = rule.set or '',
                                    job = rule.job or 'Any', all = rule.name == '*' };
                            end
                        elseif group.kind == 'Ranged' or group.kind == 'Item' then
                            -- v2.0.4: fill the ranged/item form from this rule (job, name, set).
                            local cj = current_job();
                            local rf = state.riForm or { pre = '', mid = '', job = cj, item = { '' }, itemSet = '', itemJob = cj, search = { '' } };
                            state.riForm = rf;
                            if group.kind == 'Ranged' then
                                rf.job, rf.loadedFor = rule.job or 'Any', nil;
                            else
                                rf.item[1] = (group.name == '*' or rule.scope == 'all') and '' or group.name;
                                rf.itemSet, rf.itemJob = rule.set or '', rule.job or 'Any';
                                rf.itemAll = rf.item[1] == '';
                            end
                            gm_action_page = 'ranged';
                        elseif group.kind == 'Spell' then
                            state.spellRuleScope = group.scope == 'group' and 'Spell group' or 'Specific spell';
                            if group.scope == 'group' then state.spellRuleGroup = group.name; end
                            state.spellPrecastSet = pre or '';
                            state.spellMidLate = { midRule ~= nil and midRule.late == true };
                            state.spellInterim = midRule and midRule.interim or '';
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
                    local key = (shared and 's' or 'j') .. 'buff' .. tostring(rule.buffId) .. '_' .. tostring(rule.job or 'Any');
                    imgui.PushStyleColor(21, { 0.075, 0.14, 0.23, 1.0 });
                    if imgui.Button(buffName .. '  /  Buff\nEquipment: ' .. tostring(rule.set) .. '##' .. key, { 450, 62 }) then
                        gm_library_selected = gm_library_selected == key and '' or key;
                        gm_library_confirm = '';
                    end
                    imgui.PopStyleColor();
                    if gm_library_selected == key then
                        if imgui.Button('EDIT BUFF##' .. key) then
                            gm_action_return_to_rules = true;
                            state.buffEditOrigin = { id = tonumber(rule.buffId), job = rule.job or 'Any' };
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
                                if not state.saveOrRevert() then table.insert(state.buffRules, i, removed); end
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
        local o = state.buffEditOrigin;
        local clash = false;
        if id and o and (o.id ~= id or o.job ~= state.buffRuleJob) then
            for _, r in ipairs(state.buffRules) do
                if tonumber(r.buffId) == id and (r.job or 'Any') == state.buffRuleJob then clash = true; end
            end
        end
        if clash then
            state.status = ('Buff #%d already has its own rule for %s. Edit that one, or delete it first. Nothing saved.'):format(id, state.buffRuleJob);
        elseif id and id > 0 and id < 65535 and id == math.floor(id) and state.sets[state.buffRuleSet] then
            local oldBuffRules = {};
            for i, rule in ipairs(state.buffRules) do oldBuffRules[i] = rule; end
            for i = #state.buffRules, 1, -1 do
                local rule = state.buffRules[i];
                if tonumber(rule.buffId) == id and (rule.job or 'Any') == state.buffRuleJob then
                    table.remove(state.buffRules, i);
                end
            end
            if o and (o.id ~= id or o.job ~= state.buffRuleJob) then
                -- renamed: the edited rule moves to the new buff / job
                for i = #state.buffRules, 1, -1 do
                    local r = state.buffRules[i];
                    if tonumber(r.buffId) == o.id and (r.job or 'Any') == o.job then table.remove(state.buffRules, i); end
                end
            end
            state.buffRules[#state.buffRules + 1] = { buffId = id, set = state.buffRuleSet, job = state.buffRuleJob, priority = 0, enabled = true };
            if state.saveOrRevert() then state.buffEditOrigin = nil; else state.buffRules = oldBuffRules; end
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
        state.spellMidLate = state.spellMidLate or { false };
        state.spellInterim = state.spellInterim or '';
        if state.spellMidcastSet ~= '' then
            imgui.Checkbox('Swap Midcast just before the spell finishes##gm_mid_late', state.spellMidLate);
            if imgui.IsItemHovered() then
                imgui.SetTooltip('GearMaster measures the real cast time of this spell and puts the Midcast set on shortly before the end (Advanced > lead time). The first cast after loading uses the normal timing while it measures.');
            end
            if state.spellMidLate[1] then
                spell_set_combo('Interim set (worn during the cast)', 'spellInterim');
                imgui.TextColored({ 0.62, 0.72, 0.84, 1.0 }, 'Optional, e.g. a damage-taken or spell-interruption set. None = the Precast set stays on.');
            end
        end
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
        if imgui.Button('SAVE RULE##gm_add_action_rule') then
            add_action_rule();
            if gm_action_return_to_rules and state.status and state.status:match('^Action ') and state.status:find(' is linked to set ', 1, true) then
                gm_action_page = 'rules';
                gm_action_return_to_rules = false;
            end
        end
    end

end

local function assign_selected()
    if state.selectedItem == nil then
        state.status = 'Select an item first.';
        return;
    end
    local slotNo = slot_index[state.selectedSlot];
    if slotNo and not state.itemFits(state.selectedItem.id, slotNo) then
        state.status = ('%s cannot be worn in %s (it belongs to %s).'):format(tostring(state.selectedItem.name),
            state.selectedSlot, state.fitSlotsText(state.selectedItem.id));
        return;
    end
    local set = state.sets[state.selectedSet];
    if not set then state.status = 'Create or load a set first.'; return; end
    local old = set[state.selectedSlot];
    set[state.selectedSlot] = {
        id = state.selectedItem.id,
        name = state.selectedItem.name,
        container = state.selectedItem.container,
        index = state.selectedItem.index,
        containerId = state.selectedItem.containerId,
        extraHex = state.selectedItem.extraHex,
    };
    -- v2.0.4: Set Maker saves every change at once (no half-saved set in memory).
    if state.saveOrRevert() then
        state.status = state.selectedItem.name .. ' assigned to ' .. state.selectedSlot .. ' (saved).';
    else
        set[state.selectedSlot] = old;
    end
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
            for _, key in ipairs({ 'id', 'name', 'container', 'containerId', 'index', 'empty', 'priority' }) do
                if a[key] ~= b[key] then return true; end
            end
            local ha = type(a.extraHex) == 'string' and a.extraHex:gsub('%s+', ''):upper() or '';
            local hb = type(b.extraHex) == 'string' and b.extraHex:gsub('%s+', ''):upper() or '';
            if ha ~= hb then return true; end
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
    for slot = 0, 15 do
        local key = state.slotNameList[slot];
        local entry = state.libraryDraft[key];
        if type(entry) == 'table' and not entry.empty and type(entry.id) == 'number' and not state.itemFits(entry.id, slot) then
            state.status = ('Not saved: %s cannot be worn in %s (it belongs to %s). Change or clear that slot first.'):format(
                tostring(entry.name or entry.id), key, state.fitSlotsText(entry.id));
            return false;
        end
    end
    local old = state.sets[name];
    state.sets[name] = state.libraryDraft;
    if not save_sets() then
        state.sets[name] = old;
        state.status = 'Could not save changes; still editing. Reason: ' .. tostring(state.status);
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
                -- v2.0.4: with a new set name typed in, this choice is for the NEW set only.
                local typed = (state.newSetName[1] or ''):match('^%s*(.-)%s*$') ~= '';
                local set = state.sets[state.selectedSet];
                if set and not typed and set._category ~= category then
                    local old = set._category;
                    set._category = category;
                    if not state.saveOrRevert() then set._category = old; end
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
                local oldPick = state.selectedJob;
                state.selectedJob = job;
                local typed = (state.newSetName[1] or ''):match('^%s*(.-)%s*$') ~= '';
                local set = state.sets[state.selectedSet];
                if set and not typed and set._job ~= job then
                    local old = set._job;
                    set._job = job;
                    if not state.saveOrRevert() then set._job = old; state.selectedJob = oldPick; end
                end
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
    if imgui.Button(gm_catalog_open and '[-]  Hide equipment catalog##gm_catalog_toggle' or '[+]  Show equipment catalog##gm_catalog_toggle') then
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
    imgui.BeginChild('gm_setmaker_left', { gm_left_width, gm_panel_height }, ImGuiChildFlags_Borders,
        (gm_vault_height + gm_inspector_height + 24 > gm_panel_height) and 0 or gm_fixed_panel_flags);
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
                local mn, mx = x1, x2;
                x1, y1 = mn.x or mn[1], mn.y or mn[2];
                if type(mx) == 'table' then x2, y2 = mx.x or mx[1], mx.y or mx[2]; end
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
        if set then
            local old = set[state.selectedSlot];
            set[state.selectedSlot] = nil;
            if state.saveOrRevert() then state.status = state.selectedSlot .. ' cleared (saved).'; else set[state.selectedSlot] = old; end
        end
    end
    imgui.SameLine();
    if imgui.Button('Take off##setmaker_empty') then
        if set then
            local old = set[state.selectedSlot];
            set[state.selectedSlot] = { id = 65535, empty = true, name = '(take off)' };
            if state.saveOrRevert() then
                state.status = state.selectedSlot .. ' will be emptied when this set is worn (saved).';
            else
                set[state.selectedSlot] = old;
            end
        end
    end
    if imgui.IsItemHovered() then imgui.SetTooltip('Empty this slot when the set is worn (e.g. Sub for two-handed weapons).'); end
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

-- v1.6.0 MACRO COMMANDS -------------------------------------------------------
function state.say(text) print('[GearMaster] ' .. text); end

-- v1.9.0 SMART CAST ---------------------------------------------------------------
-- /gm cast Cure IV <t>  ->  casts the highest tier from the one you name downwards
-- that you know, that is ready (no recast) and that your MP can pay for.
-- The finished /ma command goes through GearMaster's normal precast/midcast rules.
state.romanTiers = { 'I', 'II', 'III', 'IV', 'V', 'VI' };
state.castTargets = { t = true, me = true, st = true, stpc = true, stnpc = true, stal = true, stpt = true,
    bt = true, lastst = true, ht = true, ft = true, scan = true,
    p0 = true, p1 = true, p2 = true, p3 = true, p4 = true, p5 = true,
    a10 = true, a11 = true, a12 = true, a13 = true, a14 = true, a15 = true,
    a20 = true, a21 = true, a22 = true, a23 = true, a24 = true, a25 = true };

-- Returns nil if the current main or sub job level can cast the spell, else a short reason.
-- Unknown data never blocks.
function state.spellLevelNeed(res)
    local req = res and res.LevelRequired;
    if req == nil then return nil; end
    local function at(job)
        local v;
        pcall(function()
            -- Ashita lists are 1-based (index = job id + 1); a plain 0-based table is accepted too.
            local zero;
            pcall(function() zero = req[0]; end);
            if zero ~= nil then v = req[job]; else v = req[job + 1]; end
        end);
        v = tonumber(v);
        if not v or v <= 0 then return nil; end
        return math.min(v, 99); -- job point spells: only at 99
    end
    local mainJob, subJob, mainLv, subLv;
    pcall(function()
        local pl = AshitaCore:GetMemoryManager():GetPlayer();
        mainJob, subJob, mainLv, subLv = pl:GetMainJob(), pl:GetSubJob(), pl:GetMainJobLevel(), pl:GetSubJobLevel();
    end);
    if not mainJob or not mainLv then return nil; end
    local needMain, needSub = at(mainJob), subJob and at(subJob) or nil;
    if not needMain and not needSub then
        -- No level for either job: only say so if the data is clearly readable.
        local readable = false;
        pcall(function() readable = req[1] ~= nil or req[0] ~= nil; end);
        return readable and 'not for this job' or nil;
    end
    if needMain and mainLv >= needMain then return nil; end
    if needSub and (subLv or 0) >= needSub then return nil; end
    return ('needs level %d (you are %d)'):format(needMain or needSub, mainLv);
end

function state.spellCheck(name, mp, freeMp)
    local res;
    pcall(function() res = resources:GetSpellByName(name, 0); end);
    if not res or not res.Index and not res.Id then return nil, 'unknown'; end
    local id = tonumber(res.Index or res.Id);
    local real = res.Name and (res.Name[1] or res.Name[0]) or name;
    if type(real) ~= 'string' or real == '' or #real > 40 or real:find("[^%w%s%-':%.]") then return nil, 'unknown'; end
    local known = true;
    pcall(function() known = AshitaCore:GetMemoryManager():GetPlayer():HasSpell(id) ~= false; end);
    if not known then return nil, 'not learned', real; end
    -- v1.9.1: level needed for main or sub job, at the CURRENT level (Level Sync, level caps).
    local need = state.spellLevelNeed(res);
    if need then return nil, need, real; end
    local timer = 0;
    pcall(function() timer = tonumber(AshitaCore:GetMemoryManager():GetRecast():GetSpellTimer(id)) or 0; end);
    if timer > 0 then return nil, ('recast %.1f s'):format(timer / 60), real; end
    local cost = tonumber(res.ManaCost or res.MPCost or res.MpCost) or 0;
    if not freeMp and mp and cost > mp then return nil, ('needs %d MP'):format(cost), real; end
    return real, nil, real;
end

function state.smartCast(text)
    text = tostring(text or ''):gsub('[%c]', ' ');
    local target = '<t>';
    local tag = text:match('(<[%w]+>)%s*$');
    if tag then
        if not state.castTargets[tag:sub(2, -2):lower()] then
            state.say('Unknown target ' .. tag .. '. Use e.g. <t>, <me>, <st>, <stpc>, <bt>, <p1>.');
            return;
        end
        target = tag:lower();
        text = text:gsub('%s*<[%w]+>%s*$', '');
    end
    local name = text:gsub('"', ''):match('^%s*(.-)%s*$');
    if name == '' then
        state.say('Usage: /gm cast Cure IV <t>   (steps down to Cure III, II, I if MP or recast does not allow it)');
        return;
    end
    local base, roman = name:match('^(.-)%s+([IiVvXx]+)$');
    local top = 1;
    if base then
        top = nil;
        for i, r in ipairs(state.romanTiers) do if r == roman:upper() then top = i; end end
        if not top then
            -- v2.0.4: never cast a different spell for a tier we do not understand.
            state.say(('Unknown tier "%s" - use I to VI, e.g. /gm cast Cure IV <t>.'):format(roman));
            return;
        end
    else
        base = name;
    end
    local mp, freeMp;
    pcall(function() mp = AshitaCore:GetMemoryManager():GetParty():GetMemberMP(0); end);
    local buffs = live_buffs();
    if buffs and (buffs[47] or buffs[229]) then freeMp = true; end -- Manafont, Manawell
    local skipped = {};
    for tier = top, 1, -1 do
        local try = tier == 1 and base or (base .. ' ' .. state.romanTiers[tier]);
        local ok, why, real = state.spellCheck(try, mp, freeMp);
        if not ok and why == 'unknown' and tier == 1 then
            ok, why, real = state.spellCheck(base .. ' I', mp, freeMp);
        end
        if ok then
            if #skipped > 0 then state.say(('%s instead (%s).'):format(ok, table.concat(skipped, ', ')));
            elseif tier < top then state.say(('%s instead (higher tiers not found).'):format(ok)); end
            state.log(('SMART CAST %s -> %s %s'):format(name, ok, target));
            local sent, err = pcall(function() AshitaCore:GetChatManager():QueueCommand(1, ('/ma "%s" %s'):format(ok, target)); end);
            if not sent then state.say('Could not send ' .. ok .. ': ' .. tostring(err)); end
            return;
        end
        if why ~= 'unknown' then skipped[#skipped + 1] = (real or try) .. ': ' .. why; end
    end
    if #skipped == 0 then
        state.say('Unknown spell: ' .. name);
    else
        state.say('Nothing to cast - ' .. table.concat(skipped, ', ') .. '.');
    end
end

function state.findSet(name)
    if type(name) ~= 'string' or name == '' then return nil; end
    if state.sets[name] then return name; end
    local lname = name:lower();
    for key in pairs(state.sets) do if key:lower() == lname then return key; end end
    return nil;
end

function state.findItemByName(itemName)
    local want = tostring(itemName or ''):lower():match('^%s*(.-)%s*$');
    if want == '' then return nil; end
    for _, container in ipairs(containers) do
        local found;
        pcall(function()
            local maximum = inventory:GetContainerCountMax(container.id) or 80;
            for pos = 1, maximum do
                local item = inventory:GetContainerItem(container.id, pos);
                if item and (item.Count or 0) > 0 and (item.Id or 0) > 0 and item.Id < 65535 then
                    local res = resources:GetItemById(item.Id);
                    local n = res and res.Name and (res.Name[1] or res.Name[0]);
                    if type(n) == 'string' and n:lower() == want then found = { bag = container.id, idx = pos, id = tonumber(item.Id), name = n }; return; end
                end
            end
        end);
        if found then return found; end
    end
    return nil;
end

function state.printHelp()
    local lines = {
        '/gm                      open or close the menu',
        '/gm auto on|off          Auto Equip on / off (no argument = toggle)',
        '/gm set <set> [seconds]  wear a set now; with seconds: hold it (rules paused)',
        '/gm set off              end a set hold',
        '/gm equip <slot> <item>  wear one item now (item "remove" empties the slot)',
        '/gm mode                 list modes; /gm mode <name> = next value; /gm mode <name> <value>',
        '/gm tp next|list|<set>   switch TP variants',
        '/gm lock|unlock <slot|ears|rings|weapons|armor|all>   /gm locks',
        '/gm naked                take everything off (Auto Equip turns off)',
        '/gm lockstyle <set>|off  lockstyle from a saved set (Main..Feet)',
        '/gm precision on|off     LuAshitacast packet order (recommended: on)',
        '/gm check                find items saved in a slot where they cannot be worn',
        '/gm cast Cure IV <t>     cast the highest tier your MP and recast allow (IV, III, II, I)',
        '/gm status  /gm env  /gm overlay  /gm log on|off|clear  /gm batch on|off|all',
    };
    for _, l in ipairs(lines) do state.say(l); end
end

function state.printStatus()
    local job = current_job();
    state.say(('v%s | Auto Equip %s | Precision %s | Job %s | %s'):format(addon.version, state.autoEquip and 'ON' or 'OFF',
        state.precision and 'ON' or 'OFF (classic)', job, state.gearLabel()));
    local modes = state.modesText(job);
    if modes ~= '' then state.say('Modes: ' .. modes); end
    local locks = state.lockList();
    if locks ~= '' then state.say('Locked: ' .. locks); end
    if (state.encumberedText or '') ~= '' then state.say('Sealed by the game: ' .. state.encumberedText); end
    if state.forceUntil and os.clock() < state.forceUntil then
        state.say(('Holding set %s for %.0f more seconds.'):format(tostring(state.forceSet), state.forceUntil - os.clock()));
    end
end

function state.lockstyle(setName)
    local flat = state.resolveSet(setName);
    local packet = {};
    for i = 1, 136 do packet[i] = 0; end
    packet[0x05 + 1], packet[0x06 + 1] = 3, 1;
    local count, claimed, scan = 0, {}, {};
    for slot = 0, 8 do
        local entry = flat[equipped_slot_map[slot]];
        if type(entry) == 'table' and type(entry.id) == 'number' and not entry.empty then
            local bag, idx = gm_find_saved_item(entry, claimed, scan);
            if bag and idx then
                claimed[bag * 256 + idx] = true;
                local offset = 8 + count * 8 + 1;
                packet[offset], packet[offset + 1], packet[offset + 2] = idx, slot, bag;
                packet[offset + 4], packet[offset + 5] = entry.id % 256, math.floor(entry.id / 256);
                count = count + 1;
            end
        end
    end
    if count == 0 then return 0; end
    packet[0x04 + 1] = count;
    local ok, sent = pcall(function() return AshitaCore:GetPacketManager():AddOutgoingPacket(0x53, packet) ~= false; end);
    if not (ok and sent) then return 0, 'the game refused the request'; end
    return count;
end

-- Returns true when the sub command was handled.
function state.command(sub, args)
    local rest = table.concat(args, ' ', 3);
    if sub == 'help' or sub == '?' then state.printHelp(); return true; end
    if sub == 'status' then state.printStatus(); return true; end
    if sub == 'check' then state.reportSetCheck(true); return true; end
    if sub == 'cast' then state.smartCast(rest); return true; end
    if sub == 'auto' then
        local mode = (args[3] or ''):lower();
        local before = state.autoEquip;
        if mode ~= '' and mode ~= 'on' and mode ~= 'off' then
            state.say('Usage: /gm auto on | off   (without a word it switches). Nothing changed.');
            return true;
        end
        if mode == 'on' then state.autoEquip = true; elseif mode == 'off' then state.autoEquip = false;
        else state.autoEquip = not state.autoEquip; end
        -- v2.0.4: repeating "on" (or "off") changes nothing; a held spell keeps waiting.
        if state.autoEquip ~= before then
            if state.pendingAction and state.pendingAction.hold then state.cancelHold('Auto Equip changed'); end
            state.timeoutNote, state.pendingAction, state.lastDefault = nil, nil, nil;
        elseif not state.pendingAction then
            state.lastDefault = nil; -- "on" again re-applies the current set, nothing in flight is touched
        end
        state.say('Auto Equip ' .. (state.autoEquip and 'ON' or 'OFF'));
        return true;
    end
    if sub == 'precision' then
        local mode = (args[3] or ''):lower();
        local before = state.precision;
        if mode == 'on' then state.precision = true; elseif mode == 'off' then state.precision = false; end
        if (mode == 'on' or mode == 'off') and state.precision ~= before then
            if state.pendingAction and state.pendingAction.hold then state.cancelHold('timing mode changed'); end
            save_overlay_settings();
        end
        state.say('Precision mode: ' .. (state.precision and 'ON (gear -> action -> midcast, like LuAshitacast)' or 'OFF (classic 1.5.1 timing)'));
        return true;
    end
    if sub == 'mode' or sub == 'modes' then
        local job = current_job();
        if not args[3] then
            local text = state.modesText(job);
            state.say(text ~= '' and ('Modes (' .. job .. '): ' .. text) or ('No modes for ' .. job .. '. Create them in Action Manager > MODES.'));
            return true;
        end
        local value = table.concat(args, ' ', 4);
        local name, new = state.modeSet(job, args[3], value ~= '' and value or nil);
        if name then
            state.say(name .. ' -> ' .. new);
            state.status = 'Mode ' .. name .. ': ' .. new;
        else
            state.say('Unknown mode or value: ' .. rest);
        end
        return true;
    end
    if sub == 'set' then
        if (args[3] or ''):lower() == 'off' and not args[4] then
            state.forceUntil, state.forceSet, state.lastDefault = nil, nil, nil;
            state.say('Set hold ended.');
            return true;
        end
        local seconds;
        -- v2.0.4: a set whose full name ends in a number ("Alpha 2") wins over "Alpha" + 2 seconds.
        local key = state.findSet(rest);
        if not key and #args >= 4 and tonumber(args[#args]) then
            seconds = tonumber(args[#args]);
            if seconds and seconds == seconds then seconds = math.floor(math.min(seconds, 3600)); else seconds = nil; end
            key = state.findSet(table.concat(args, ' ', 3, #args - 1));
        end
        if not key then state.say('Set not found: ' .. tostring(rest)); return true; end
        local oldUntil, oldSet = state.forceUntil, state.forceSet;
        local holding = oldUntil and os.clock() < oldUntil;
        if seconds and seconds > 0 then
            state.forceUntil, state.forceSet = os.clock() + math.min(seconds, 3600), key;
        elseif holding then
            state.forceSet = key; -- replaces the held set for the rest of the hold time
        end
        -- v2.0.4: a manual hold decides a waiting action now (its gear would otherwise replace the hold)
        if seconds and seconds > 0 and state.pendingAction then
            if state.pendingAction.hold then state.cancelHold('a set hold was started');
            else state.pendingAction, state.lastDefault = nil, nil; end
        end
        local ok = equip_named_set(key, 'Command');
        local r = state.gearReport;
        if ok and r and r.name == key and #r.targets == 0 then
            ok = false;
            state.status = 'the set has no items for the free (unlocked, unsealed) slots';
        elseif ok and r and r.name == key and #r.targets > 0 and (r.unresolved or 0) >= #r.targets then
            ok = false;
            state.status = ('none of its %d item(s) is in your Inventory or Wardrobes'):format(#r.targets);
        end
        if ok then
            if seconds and seconds > 0 then state.say(('Wearing %s, held for %d seconds.'):format(key, seconds));
            elseif holding then state.say(('Wearing %s (hold continues for %.0f s).'):format(key, state.forceUntil - os.clock()));
            else state.say('Wearing ' .. key .. '.'); end
            if r and (r.unresolved or 0) > 0 then state.say(('%d item(s) of %s are missing.'):format(r.unresolved, key)); end
        else
            state.forceUntil, state.forceSet = oldUntil, oldSet;
            state.say('Could not equip ' .. key .. ': ' .. tostring(state.status));
        end
        return true;
    end
    if sub == 'equip' then
        local list = args[3] and state.slotNames(args[3]) or nil;
        local itemName = table.concat(args, ' ', 4);
        if not list or #list ~= 1 or itemName == '' then
            state.say('Usage: /gm equip <slot> <item name>   e.g. /gm equip ring1 Warp Ring   (item "remove" empties the slot)');
            return true;
        end
        local slot = slot_index[list[1]];
        if state.locks[list[1]] then state.say(list[1] .. ' is locked. /gm unlock ' .. list[1] .. ' first.'); return true; end
        local worn = 0;
        pcall(function() local eq = inventory:GetEquippedItem(slot); worn = eq and tonumber(eq.Index) or 0; end);
        if itemName:lower() == 'remove' or itemName:lower() == 'empty' then
            if state.isEncumbered(slot) then state.say(list[1] .. ' is sealed by the game right now.'); return true; end
            if worn == 0 then state.say(list[1] .. ' is already empty.'); return true; end
            if state.requestUnequip(slot, math.floor(worn / 256) % 256) then
                state.slotIntent = state.slotIntent or {};
                state.slotIntent[slot] = { index = 0, sent = os.clock() };
                state.say(list[1] .. ' emptied.');
            else
                state.say('Could not empty ' .. list[1] .. ' (request refused).');
            end
            return true;
        end
        local item = state.findItemByName(itemName);
        if not item then state.say('Item not found in Inventory or Wardrobes: ' .. itemName); return true; end
        -- v2.0.4: check everything BEFORE anything is taken off.
        if state.isEncumbered(slot) then state.say(list[1] .. ' is sealed by the game right now.'); return true; end
        if not state.itemFits(item.id, slot) then
            state.say(('%s cannot be worn in %s (it belongs to %s).'):format(item.name, list[1], state.fitSlotsText(item.id)));
            return true;
        end
        local source;
        for other = 0, 15 do
            if other ~= slot then
                local idx = 0;
                pcall(function() local eq = inventory:GetEquippedItem(other); idx = eq and tonumber(eq.Index) or 0; end);
                if idx == item.bag * 256 + item.idx then source = other; end
            end
        end
        if source and (state.locks[equipped_slot_map[source]] or state.isEncumbered(source)) then
            state.say(('%s is worn in %s, which is locked or sealed. /gm unlock %s first.'):format(item.name,
                equipped_slot_map[source], equipped_slot_map[source]));
            return true;
        end
        if source then
            if not state.requestUnequip(source, item.bag) then state.say('Could not equip ' .. item.name .. '.'); return true; end
            state.slotIntent = state.slotIntent or {};
            state.slotIntent[source] = { index = 0, sent = os.clock() };
        end
        if state.requestSlot({ slot = slot, bag = item.bag, idx = item.idx, id = item.id }, os.clock()) then
            state.say(('Equipping %s -> %s'):format(item.name, list[1]));
        else
            state.say('Could not equip ' .. item.name .. '.');
        end
        return true;
    end
    if sub == 'naked' then
        state.autoEquip, state.pendingAction, state.lastDefault = false, nil, nil;
        local n = 0;
        for slot = 0, 15 do
            if not state.locks[equipped_slot_map[slot]] and not state.isEncumbered(slot) then
                local idx = 0;
                pcall(function() local eq = inventory:GetEquippedItem(slot); idx = eq and tonumber(eq.Index) or 0; end);
                if idx > 0 and state.requestUnequip(slot, math.floor(idx / 256) % 256) then
                    n = n + 1;
                    state.slotIntent = state.slotIntent or {};
                    state.slotIntent[slot] = { index = 0, sent = os.clock() };
                end
            end
        end
        state.say(('Removed %d item(s). Auto Equip is OFF.'):format(n));
        return true;
    end
    if sub == 'lockstyle' then
        local key = state.findSet(rest);
        if not key and rest:lower() == 'off' then
            pcall(function() AshitaCore:GetChatManager():QueueCommand(1, '/lockstyle off'); end);
            return true;
        end
        if not key then state.say('Usage: /gm lockstyle <set name> | off'); return true; end
        local n, why = state.lockstyle(key);
        state.say(n > 0 and ('Lockstyle set from %s (%d slots).'):format(key, n)
            or (why and ('Lockstyle for ' .. key .. ' not sent: ' .. why .. '.') or ('No items of ' .. key .. ' found for lockstyle.')));
        return true;
    end
    return false;
end

ashita.events.register('command', 'gearmaster_command', function(e)
    local args = e.command:args();
    if (#args == 0 or args[1]:lower() ~= '/gm') then return; end
    e.blocked = true;
    local sub = args[2] and args[2]:lower() or '';
    if sub == 'fastcast' then
        local mode = (args[3] or ''):lower();
        if mode=='rules' or mode=='all' then
            state.fastCastRulesOnly = mode=='rules';
            if state.pendingAction and state.pendingAction.hold and state.pendingAction.precast.automatic
                and state.fastCastRulesOnly then state.cancelHold('default disabled'); end
        end
        print('[GearMaster] FastCast: ' .. (state.fastCastRulesOnly and 'rules only' or 'all spells with compatible set'));
        return;
    end
    if sub == 'cancel' then
        if state.pendingAction and state.pendingAction.hold then state.cancelHold('manual'); end
        return;
    end
    if state.command(sub, args) then return; end
    if sub == 'prepare' then
        state.prepareCast(table.concat(args, ' ', 3)); return;
    end
    if sub == 'log' then
        local mode = (args[3] or ''):lower();
        if mode == 'on' then state.logEnabled = true;
        elseif mode == 'off' then state.logEnabled = false;
        elseif mode == 'clear' then
            pcall(function()
                local dir = gm_profile_dir();
                if dir then local f = io.open(dir .. 'debug.log', 'w'); if f then f:close(); end end
            end);
        end
        print('[GearMaster] Debug log: ' .. (state.logEnabled and 'ON (data\\<char>\\debug.log)' or 'OFF'));
        return;
    end
    if sub == 'lock' or sub == 'unlock' then
        if not args[3] then
            print('[GearMaster] Usage: /gm lock <slot|ears|rings|weapons|armor|ranged|all>   and   /gm unlock <...>');
            return;
        end
        if state.setLock(args[3], sub == 'lock') then
            local list = state.lockList();
            print('[GearMaster] Locked slots: ' .. (list ~= '' and list or 'none'));
        else
            print('[GearMaster] Unknown slot: ' .. tostring(args[3]));
        end
        return;
    end
    if sub == 'batch' then
        local mode = (args[3] or ''):lower();
        if mode == 'on' then state.equipBatch = true; elseif mode == 'off' then state.equipBatch = false;
        elseif mode == 'all' then state.equipBatch = 'all'; end
        if mode == 'on' or mode == 'off' or mode == 'all' then save_overlay_settings(); end
        print('[GearMaster] Set packet (0x51): ' .. (state.equipBatch == 'all' and 'ALL changes of 2+ slots (experiment)'
            or (state.equipBatch and 'ON for Precast and changes of 9+ slots (default)' or 'OFF (single slot packets only)')));
        return;
    end
    if sub == 'env' then
        print('[GearMaster] ' .. state.envText(state.liveValues(true)):gsub('\n', '  //  '));
        return;
    end
    if sub == 'locks' then
        local list = state.lockList();
        print('[GearMaster] Locked slots: ' .. (list ~= '' and list or 'none'));
        return;
    end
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
            state.status = 'TP variants (' .. job .. '): ' .. (#options > 0 and table.concat(options, ', ') or 'none');
            state.say(state.status);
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
    if sub ~= '' and sub ~= 'show' and sub ~= 'menu' then
        print('[GearMaster] Unknown command "' .. sub .. '". Type /gm help for the list.');
        return;
    end
    if state.visible and not gm_request_editor_exit('hide') then return; end
    state.visible = not state.visible;
    if not state.visible then state.overlayEdit = false; end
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
        -- While a zone change is in progress (packet 0x0B seen, 0x0A not yet
        -- followed by the resume time) the character is legitimately absent
        -- for many seconds. That is not a logout: keep profile and Auto Equip.
        local zoneGrace = state.zoning and (state.zoneResume or 0) > os.clock();
        if gm_missing_character_frames < 120 or zoneGrace then detected = gm_character; end
    else
        gm_missing_character_frames = 0;
    end
    -- v2.0.4: same name but a different character ID (another server) is a character change too.
    if detected and detected == gm_character then
        local sid = player_server_id();
        if sid and state.charServerId and sid ~= state.charServerId then
            -- only a confirmed, lasting change counts (about one second)
            state.sidMismatch = (state.sidMismatch or 0) + 1;
            if state.sidMismatch >= 60 and gm_has_live_character() then gm_character = nil; end
        else
            state.sidMismatch = 0;
            if sid and gm_has_live_character() then state.charServerId = sid; end
        end
    end
    -- v2.0.4: a real job change resets modes and drops job-bound editor state
    -- (independent of Auto Equip and holds).
    do
        local jobNow = current_job();
        if jobNow ~= 'Unknown' then
            if state.lastRealJob and state.lastRealJob ~= jobNow then
                state.modeValues = {};
                state.editOrigin, state.buffEditOrigin, state.petEdit, state.petForm = nil, nil, nil, nil;
                state.tpCandidate = '';
            end
            state.lastRealJob = jobNow;
        end
    end
    if detected ~= gm_character then
        state.charServerId, state.sidMismatch = player_server_id(), 0;
        -- Stop automatic actions before switching profile; never save old state
        -- into a new character's files. Re-enable Auto Equip manually.
        state.log(('PROFILE CHANGE %s -> %s: Auto Equip switched OFF'):format(tostring(gm_character), tostring(detected)));
        state.autoEquip = false;
        state.gearReport, state.timeoutNote, state.slotIntent, state.castSummary = nil, nil, nil, nil;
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
        state.invCache, state.invDirtyAt, state.zoning, state.zoneResume = nil, 0, false, nil;
        state.locks, state.layerSet, state.defaultNameCache = {}, nil, nil;
        state.sitForm, state.weather, state.liveCache, state.weatherCache = nil, nil, nil, nil;
        state.legacyImportDone = false;
        state.modeValues, state.modeForm, state.modeConfirm, state.riForm = {}, nil, nil, nil;
        state.forceUntil, state.forceSet, state.lastActionPacket, state.usableCache = nil, nil, nil, nil;
        state.buffNameCache, state.curElement, state.precision, state.equipBatch = nil, nil, true, true;
        state.autoOrder, state.encumbered, state.encumberedText, state.hpmpCache = true, nil, nil, nil;
        state.curTargetIndex, state.curMpCost = nil, nil;
        state.petAction, state.petForm, state.lastPetActionName, state.fitCache = nil, nil, nil, nil;
        state.petEdit = nil;
        state.setCheckDone, state.castLearn, state.midLead = false, {}, 0.8;
        state.spellMidLate, state.spellInterim = { false }, '';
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
    -- v2.0.4: a catalog that came back empty right after login is filled in later by itself.
    if state.visible and state.dataLoaded and not state.inventoryRescanPending and #(state.items or {}) == 0
        and os.clock() - (state.lastEmptyScan or 0) > 10 then
        state.lastEmptyScan = os.clock();
        local keep = state.status;
        pcall(scan_inventory);
        if #(state.items or {}) == 0 then state.status = keep; end
    end
    if state.dataLoaded and detected and gm_missing_character_frames == 0 then
        if not state.setCheckDone and not state.inventoryRescanPending then
            state.setCheckDone = true;
            pcall(state.reportSetCheck, false);
        end
        tick_defaults();
    end
    update_menu_cursor(state.visible);
    if state.overlayVisible then
        local job = current_job();
        local combat = combat_state() or 'Unknown';
        local shown = gm_missing_character_frames == 0 and state.gearLabel() or 'waiting for player';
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
            local modes = state.modesText(job);
            if modes ~= '' then imgui.Text(modes); end
            if state.forceUntil and os.clock() < state.forceUntil then
                imgui.Text(('Holding %s  (%.0fs)'):format(tostring(state.forceSet), state.forceUntil - os.clock()));
            end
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
            state.drawActionManagerFrame(draw_action_manager);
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
                imgui.TextWrapped('Slot symbols are drawn beside each item name.');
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
                local legacy, decoded = state.peekProfile(addon.path .. 'data\\sets.json');
                if decoded and not state.peekProfile(data_path()) then
                    imgui.TextWrapped('Legacy test sets found. Import ONLY on the first character. Original file stays untouched.');
                    if imgui.Button('Import legacy sets into THIS character') then
                        local oldSets, oldActions, oldDefaults, oldBuffs = state.sets, state.actions, state.defaults, state.buffRules;
                        state.applyProfile(decoded);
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
                        state.royalJobOpen[jobName] = (jobName == current_job());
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
                                    local users = state.setUsers(name);
                                    if state.libraryDraftName == name and gm_draft_dirty() then
                                        state.status = 'Unsaved edits: save or cancel editing before deleting this set.';
                                        state.pendingDelete = nil;
                                    elseif #users > 0 then
                                        -- v2.0.4: never leave rules or layers pointing at a deleted set.
                                        state.status = ('Set "%s" is still used by: %s. Change those first.'):format(name,
                                            table.concat(users, ', ', 1, math.min(#users, 6)) .. (#users > 6 and (' and ' .. (#users - 6) .. ' more') or ''));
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
                        -- v1.8.0: an item saved in a slot where it cannot be worn gets a red frame.
                        local misfit = type(entry) == 'table' and not entry.empty and type(entry.id) == 'number'
                            and slot_index[slot] ~= nil and not state.itemFits(entry.id, slot_index[slot]);
                        imgui.PushStyleColor(21, active and { 0.31, 0.23, 0.11, 1.0 } or misfit and { 0.30, 0.08, 0.08, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
                        imgui.PushStyleColor(5, misfit and { 0.95, 0.30, 0.25, 1.0 } or active and { 0.94, 0.72, 0.33, 1.0 } or { 0.51, 0.40, 0.23, 1.0 });
                        if imgui.Button(('     %s\n     %s\n     %s##gm_preview_%s'):format(slot:upper(), itemLine1, itemLine2, slot), { previewWidth, 76 }) then
                            state.libraryEditSlot = slot;
                            state.librarySearch = { '' };
                        end
                        if misfit and imgui.IsItemHovered() then
                            imgui.SetTooltip(('This item cannot be worn in %s - it belongs to %s.\nGearMaster skips it. Click EDIT SET, then this slot, to fix it.'):format(slot, state.fitSlotsText(entry.id)));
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
                for _, row in ipairs(slot_grid) do
                    for _, slot in ipairs(row) do
                        local entry = shown[slot];
                        if type(entry) == 'table' and not entry.empty and type(entry.id) == 'number'
                            and slot_index[slot] ~= nil and not state.itemFits(entry.id, slot_index[slot]) then
                            imgui.TextColored({ 0.95, 0.40, 0.35, 1.0 }, ('WRONG SLOT: %s is saved in %s but belongs to %s.'):format(
                                tostring(entry.name or entry.id), slot, state.fitSlotsText(entry.id)));
                        end
                    end
                end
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
                        if imgui.IsItemHovered() then imgui.SetTooltip('Remove this slot from the set: the slot is not changed when the set is worn.'); end
                        imgui.SameLine();
                        if imgui.Button('TAKE OFF##gm_editor_empty', { 110, 28 }) then
                            state.libraryDraft[slot] = { id = 65535, empty = true, name = '(take off)' };
                            state.status = 'Draft: ' .. slot .. ' will be emptied when this set is worn. Save to persist.';
                        end
                        if imgui.IsItemHovered() then imgui.SetTooltip('The slot is emptied when the set is worn (e.g. Sub for two-handed weapons, Ammo).'); end
                        imgui.SameLine();
                        if imgui.Button('RESCAN##gm_editor_rescan', { 95, 28 }) then scan_inventory(); end
                        local de = state.libraryDraft[slot];
                        if type(de) == 'table' then
                            imgui.Text('Swap order:');
                            local cur = tonumber(de.priority) or 0;
                            for _, o in ipairs({ { 'EARLY', 10 }, { 'NORMAL', 0 }, { 'LATE', -10 } }) do
                                imgui.SameLine();
                                local on = (o[2] > 0 and cur > 0) or (o[2] < 0 and cur < 0) or (o[2] == 0 and cur == 0);
                                imgui.PushStyleColor(21, on and { 0.26, 0.33, 0.16, 1.0 } or { 0.075, 0.14, 0.23, 1.0 });
                                if imgui.Button(o[1] .. '##gm_editor_order_' .. o[1], { 80, 24 }) then
                                    de.priority = o[2] ~= 0 and o[2] or nil;
                                end
                                imgui.PopStyleColor(1);
                            end
                            if imgui.IsItemHovered() then imgui.SetTooltip('Early: put on before the other slots. Late: after them. Normal: automatic (weapons first, then HP/MP-safe).'); end
                        end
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
                                local aug = state.augmentShort(item.extraHex);
                                if imgui.Selectable(('%s  [%s]%s##gm_edit_item_%d'):format(item.name, item.container, aug ~= '' and ('  ' .. aug) or '', i), false) then
                                    state.libraryDraft[slot] = {
                                        id = item.id, name = item.name, container = item.container,
                                        containerId = item.containerId, index = item.index,
                                        extraHex = item.extraHex, -- v2.0.3: right copy of augmented items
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
        if state.backupNotice then imgui.TextWrapped(state.backupNotice); end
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
    -- v2.0.4: the title-bar X behaves like the Close button (unsaved check, cursor).
    if state.open[1] == false then
        state.open[1] = true;
        if gm_request_editor_exit('hide') then state.visible = false; update_menu_cursor(false); end
    end
end);

ashita.events.register('unload', 'gearmaster_unload', function()
    update_menu_cursor(false);
    -- Edits save immediately; do not overwrite user data just because addon unloads.
end);
