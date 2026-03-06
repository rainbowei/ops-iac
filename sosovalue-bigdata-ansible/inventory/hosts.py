#!/usr/bin/env python3

import json
import os
import sys
import yaml

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.dirname(SCRIPT_DIR)

def load_hosts(env):
    path = f"{PROJECT_DIR}/environments/{env}/hosts.yml"
    with open(path) as f:
        return yaml.safe_load(f)


def generate_inventory():
    # 获取目标环境，默认为： test
    env = os.getenv('TARGET_ENV', 'test')
    hosts_data = load_hosts(env)
    # 初始化 inventory 数据结构
    inventory = {
        "_meta": {"hostvars": {}},
        "all": {"children": []}
    }
    # 遍历 hosts 数据
    for group, config in hosts_data.items():
        # 如果是 "children" 则代表该组是一个子组
        if 'children' in config:
            inventory[group] = {
                "children": config['children']
            }
        else:
            # 否则是 hosts 和 vars 配置
            inventory[group] = {
                "hosts": [],
                "vars": config.get('vars', {})
            }
            # 将主机加入到当前组
            for host in config.get('hosts', []):
                # 遍历每个 host 字典
                for hostname, vars in host.items():
                    inventory[group]["hosts"].append(hostname)
                    # 将主机变量添加到 _meta 中（同一主机可能在多个组重复出现，这里做合并而不是覆盖）
                    existing = inventory["_meta"]["hostvars"].get(hostname, {})
                    existing.update(vars or {})
                    inventory["_meta"]["hostvars"][hostname] = existing
        # 将组添加到 all 中
        inventory["all"]["children"].append(group)
    return inventory


if __name__ == '__main__':
    # 当运行命令 `--list` 时，输出 JSON 格式的 inventory
    if len(sys.argv) == 2 and sys.argv[1] == '--list':
        print(json.dumps(generate_inventory(), indent=2))
    else:
        # 如果没有指定 --list 参数，返回空字典
        print(json.dumps({}))
