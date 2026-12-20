local addonName, ns = ...

local P = ns.Platform
local ARATHI_RATES = { [0] = 0, 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 }
local SIDE = { "联盟", "部落" }

local function FormatTime(seconds)
  seconds = math.max(0, math.ceil(seconds))
  return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function TimeToWin(score, maximum, rate)
  if score >= maximum then return 0 end
  return rate and rate > 0 and (maximum - score) / rate or math.huge
end

function ns.BGStrategy_Create()
  local tracks, rates = {}, { {}, {} }
  local function Observe(side, score, bases, now, key)
    local track = tracks[side]
    if not track or track.bases ~= bases or score < track.score or now - track.at > 30 then
      track = { bases = bases, score = score, at = now, samples = {} }
      tracks[side] = track
    elseif score > track.score then
      local elapsed, gained = now - track.at, score - track.score
      if elapsed >= 1 and elapsed <= 30 then
        local samples = track.samples
        samples[#samples + 1] = gained / elapsed
        if #samples > 7 then table.remove(samples, 1) end
        if #samples >= 3 then
          local sorted = {}
          for i, sample in ipairs(samples) do sorted[i] = sample end
          table.sort(sorted)
          rates[side][bases] = sorted[math.ceil(#sorted / 2)]
        end
      end
      track.score, track.at = score, now
    end
    if bases == 0 then return 0 end
    return rates[side][bases] or (key == "arathi" and ARATHI_RATES[bases]) or nil
  end

  return function(battleground, objectives, now)
    local result = {}
    local function Add(text, message) result[#result + 1] = { text = text, message = message } end
    local count, contested, neutral = { 0, 0 }, { {}, {} }, {}
    local total, known = 0, true
    for _, entry in pairs(objectives) do
      total = total + 1
      if entry.attacker then
        table.insert(contested[entry.attacker], entry.name)
      elseif entry.owner == 0 then
        neutral[#neutral + 1] = entry.name
      elseif entry.owner == 1 or entry.owner == 2 then
        count[entry.owner] = count[entry.owner] + 1
      else
        known = false
      end
    end
    local expected = battleground.key == "arathi" and 5 or 4
    known = known and total == expected
    local a, h, maximum = P.ReadResourceScores(battleground)
    local scores = { a, h }
    if a and known then
      local summary = string.format("资源 %d:%d / %d · 占点 %d:%d", a, h, maximum, count[1], count[2])
      Add(summary, "联盟/部落 " .. summary)
      local ar, hr = Observe(1, a, count[1], now, battleground.key), Observe(2, h, count[2], now, battleground.key)
      if ar and hr then
        local at, ht = TimeToWin(a, maximum, ar), TimeToWin(h, maximum, hr)
        local duration = math.min(at, ht)
        if duration < math.huge then
          local winner = math.abs(at - ht) < 1 and "接近平局" or SIDE[at < ht and 1 or 2] .. "预计胜"
          local text = string.format("%s · %d:%d · 约 %s", winner,
            math.min(maximum, math.floor(a + ar * duration + 0.5)),
            math.min(maximum, math.floor(h + hr * duration + 0.5)), FormatTime(duration))
          Add(text, "维持当前占点：" .. text)
        else
          Add("暂无资源增长，等待占点")
        end
      else
        Add("预测 · 正在采样资源收入")
      end
      local side = P.ResourcePlayerSide()
      if side then
        local enemy = 3 - side
        local needed
        for bases = 1, expected do
          local ours = battleground.key == "arathi" and ARATHI_RATES[bases] or rates[side][bases]
          local theirs = battleground.key == "arathi" and ARATHI_RATES[expected - bases] or rates[enemy][expected - bases]
          if expected == bases then theirs = 0 end
          if ours and theirs and TimeToWin(scores[side], maximum, ours) < TimeToWin(scores[enemy], maximum, theirs) then
            needed = bases
            break
          end
        end
        if needed then
          local text = string.format("胜局目标 · 至少 %d/%d 点", needed, expected)
          Add(text, "按当前比分，若立即占领并保持，至少需 " .. needed .. " 个点")
        end
      end
    else
      tracks = {}
      Add("资源预测 · 等待完整地图和积分")
    end
    local side = P.ResourcePlayerSide()
    if side and known then
      local enemy = 3 - side
      table.sort(contested[enemy]); table.sort(contested[side]); table.sort(neutral)
      local text
      if #contested[enemy] > 0 then
        text = "敌方争夺 " .. table.concat(contested[enemy], "、") .. "，优先打断"
      elseif #contested[side] > 0 then
        text = "我方争夺 " .. table.concat(contested[side], "、") .. "，注意保护"
      elseif #neutral > 0 then
        text = "争取中立点 " .. table.concat(neutral, "、")
      elseif count[side] > count[enemy] then
        text = "保持现有占点，注意回防"
      else
        text = "争取更多资源点，集中支援"
      end
      Add(text, text)
    end
    return result
  end
end
