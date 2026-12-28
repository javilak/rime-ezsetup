-- Windows 雾凇全拼。Ctrl+grave 菜单控制搜狗联想。
local json = require("wenyun/json")
local M = {}

local function worker_request(request)
    local pipe = io.open([[\\.\pipe\RimeIceSogou]], "r+b")
    if not pipe then return nil end
    pipe:write(json.encode(request) .. "\n")
    pipe:flush()
    local line = pipe:read("*l")
    pipe:close()
    if not line then return nil end
    local ok, response = pcall(json.decode, line)
    if ok and type(response) == "table" then return response end
    return nil
end

local function init(env)
    local config = env.engine.schema.config
    env.timeout = tonumber(config:get_string("wenyun/timeout")) or 0.18
end

local function eligible(ctx, first)
    local input = ctx.input
    if not ctx:get_option("cloud_prediction") or ctx:get_option("traditionalization") or #input < 4 or #input > 64
        or not input:match("^[a-z]+$") or first.start ~= 0
        or ctx.caret_pos ~= #input or not input:find("[aeiouv]") then
        return false
    end
    return true
end

local function predict(env, ctx, first)
    if not eligible(ctx, first) then return end
    local mode = ctx:get_property("_wenyun_settled") == "1" and "poll" or "start"
    local ok, reply = pcall(worker_request, {provider = "sogou",
        pinyin = ctx.input, timeout = env.timeout, mode = mode})
    if not ok or not reply or type(reply.words) ~= "table" then return end
    if reply.pending and mode == "start" then return nil, nil, true end
    local top
    for _, word in ipairs(reply.words) do
        if type(word) == "table" and type(word.text) == "string" and word.text ~= "" then
            top = top or word.text
            if word.text ~= first.text then
                return top, word.text
            end
        end
    end
    return top
end

local function filter(input, env)
    local first, cloud
    for candidate in input:iter() do
        if not first then
            first = candidate
            local ctx = env.engine.context
            local top, pending
            top, cloud, pending = predict(env, ctx, first)
            if top == first.text and first._end == #ctx.input then
                yield(ShadowCandidate(first, first.type, first.text, (first.comment or "") .. "✓"))
            else
                yield(first)
            end
            if pending then
                -- Zero input span keeps direct selection from committing the segment.
                yield(Candidate("wenyun_pending", 0, 0, "", "☁"))
            elseif cloud then
                yield(Candidate("wenyun", 0, #ctx.input, cloud, "☁"))
            end
        elseif candidate.text ~= first.text and candidate.text ~= cloud then
            yield(candidate)
        end
    end
end

local function process(key, env)
    local ctx = env.engine.context
    if not ctx:has_menu() then return 2 end
    local seg = ctx.composition:back()
    if not seg or seg.selected_index > 1 then return 2 end
    local second = seg:get_candidate_at(1)
    if not second or second.type ~= "wenyun_pending" then return 2 end
    local first = seg:get_candidate_at(0)
    if not first or not eligible(ctx, first) then return 2 end
    local select_pending = key:repr() == "2" or key:repr() == "KP_2" or
        (seg.selected_index == 1 and (key:repr() == "space" or key:repr() == "Return"))
    local final = key:release() and key.keycode == ctx.input:byte(-1)
    if not (key:release() or select_pending) then return 2 end
    local ok, reply = pcall(worker_request, {pinyin = ctx.input, mode = final and "finish" or "poll"})
    if not ok or not reply or not reply.pending then
        ctx:set_property("_wenyun_settled", "1")
        ctx:refresh_non_confirmed_composition()
        -- Force lazy translation while the refresh guard is set.
        if ctx:has_menu() then ctx.composition:back():get_candidate_at(1) end
        ctx:set_property("_wenyun_settled", "")
    end
    if select_pending then return 1 end
    return 2
end

M.processor = {func = process}
M.filter = {init = init, func = filter}
return M
