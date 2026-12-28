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

local function predict(env, ctx, first)
    local input = ctx.input
    if not ctx:get_option("cloud_prediction") or ctx:get_option("traditionalization") or #input < 4 or #input > 64
        or not input:match("^[a-z]+$") or first.start ~= 0
        or ctx.caret_pos ~= #input or not input:find("[aeiouv]") then
        return
    end
    local ok, reply = pcall(worker_request, {provider = "sogou",
        pinyin = input, timeout = env.timeout})
    if not ok or not reply or type(reply.words) ~= "table" then return end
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
            local top
            top, cloud = predict(env, ctx, first)
            if top == first.text and first._end == #ctx.input then
                yield(ShadowCandidate(first, first.type, first.text, (first.comment or "") .. "✓"))
            else
                yield(first)
            end
            if cloud then
                yield(Candidate("wenyun", 0, #ctx.input, cloud, "☁"))
            end
        elseif candidate.text ~= first.text and candidate.text ~= cloud then
            yield(candidate)
        end
    end
end

M.filter = {init = init, func = filter}
return M
