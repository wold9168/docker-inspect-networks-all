#!/bin/bash

# 临时文件存储所有 host ports
tmp_ports=$(mktemp)

# 遍历每个网络
while read -r net_id; do
  net_name=$(docker network inspect -f '{{.Name}}' "$net_id")

  containers_info=""
  while read -r name ip; do
    if [ -n "$name" ] && [ -n "$ip" ]; then
      # 获取端口映射并提取 host:container
      port_pairs=$(docker inspect "$name" --format='{{json .NetworkSettings.Ports}}' | \
        jq -r '
          to_entries |
          map(select(.value != null)) |
          map(
            .key as $k |
            .value[] |
            select(.HostIp == "0.0.0.0" or .HostIp == "") |
            "\(.HostPort):\($k | split("/")[0])"
          ) |
          join(" ")
        ' 2>/dev/null)

      # 收集 HostPort 到临时文件（用于 summary）
      if [ -n "$port_pairs" ]; then
        echo "$port_pairs" | tr ' ' '\n' | cut -d: -f1 >> "$tmp_ports"
        containers_info+="$name ($ip $port_pairs); "
      else
        containers_info+="$name ($ip); "
      fi
    fi
  done < <(docker network inspect -f '{{range .Containers}}{{.Name}} {{.IPv4Address}}{{"\n"}}{{end}}' "$net_id")

  containers_info=$(echo "$containers_info" | sed 's/; $//')
  echo "$net_name: $containers_info"
done < <(docker network ls -q)

# 输出空行
echo

# 生成 Summary：去重、排序、转为逗号分隔
if [ -s "$tmp_ports" ]; then
  used_ports=$(sort -n -u "$tmp_ports" | tr '\n' ',' | sed 's/,$//')
  echo "Summary: Used host ports: $used_ports"
else
  echo "Summary: Used host ports: (none)"
fi

# 清理临时文件
rm -f "$tmp_ports"
