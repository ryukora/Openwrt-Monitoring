-- /tmp/wan_monitor.log is written by internet-outage.sh, one event per line:
--   2026-12-31-10:00:00 down
--   2026-12-31-10:02:00 up 120
-- A "down" line and the next "up" line are one outage (value = seconds).

local function scrape()
  local file = io.open("/tmp/wan_monitor.log", "r")
  if not file then return end

  local wanoutage_metric = metric("wanoutage_stats", "counter")
  local downdate

  for line in file:lines() do
    local date, msg, seconds = string.match(line, "^(%d+%-%d+%-%d+%-%d+:%d+:%d+)%s+(%a+)%s*(%d*)")
    if msg == "down" then
      downdate = date
    elseif msg == "up" and downdate and seconds ~= "" then
      wanoutage_metric({
        downdate = downdate,
        downmsg = "down",
        update = date,
        upmsg = "up",
        value = seconds
      }, seconds)
      downdate = nil
    end
  end

  file:close()
end

return { scrape = scrape }
