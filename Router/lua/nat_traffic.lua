local function scrape()
  -- documentation about nf_conntrack:
  -- https://www.frozentux.net/iptables-tutorial/chunkyhtml/x1309.html

  -- sum of bytes per src / dest / dport
  local nat = {}

  for e in io.lines("/proc/net/nf_conntrack") do
    local src, dest, dport
    local bytes = 0

    for _, field in ipairs(space_split(e)) do
      -- only the first src/dst/dport: that is the original direction,
      -- the second one belongs to the reply
      if src == nil and string.match(field, "^src=") then
        src = string.match(field, "src=([^ ]+)")
      elseif dest == nil and string.match(field, "^dst=") then
        dest = string.match(field, "dst=([^ ]+)")
      elseif dport == nil and string.match(field, "^dport=") then
        dport = string.match(field, "dport=([^ ]+)")
      elseif string.match(field, "^bytes=") then
        bytes = bytes + (tonumber(string.match(field, "bytes=([^ ]+)")) or 0)
      end
    end

    if src and dest then
      -- protocols without ports (ICMP, ...) get an empty dport
      dport = dport or ""
      local key = src .. "|" .. dest .. "|" .. dport
      local entry = nat[key]
      if entry then
        entry.bytes = entry.bytes + bytes
      else
        nat[key] = { src = src, dest = dest, dport = dport, bytes = bytes }
      end
    end
  end

  local nat_metric = metric("node_nat_traffic", "gauge")
  for _, entry in pairs(nat) do
    nat_metric({ src = entry.src, dest = entry.dest, dport = entry.dport }, entry.bytes)
  end
end

return { scrape = scrape }
