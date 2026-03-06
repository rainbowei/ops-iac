#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
从 AWS 自动获取“8台主机（Hadoop5 + StarRocks3）”的私网 IP，并把现有 hosts.yml 里的 ansible_host 自动替换。

为什么要做这个：
- 你这份 inventory 里有很多“逻辑主机名”（zookeeper/collector/kafka/dolphin/hbase 等）复用同一台物理机 IP；
- 在 AWS 里我们只创建 8 台物理机（aws-bd-hadoop-node-1..5 + aws-bd-starrocks-node-1..3），IP 每次重建都会变化；
- 本脚本按主机名/序号做映射，把 hosts.yml 中所有出现的 ansible_host 更新成 AWS 当前值。

依赖：
- python3（标准库）
- aws cli（并且当前机器能拿到 AWS 凭证：~/.aws 或 EC2 Instance Role）

默认映射规则（按你贴的 UCLOUD hosts.yml 约定）：
- uc/any *-hadoop-node-N            -> aws-bd-hadoop-node-N
- uc/any *-zookeeper-node-N (N<=3)  -> aws-bd-hadoop-node-N
- uc/any *-collector-node-N (N<=3)  -> aws-bd-hadoop-node-N
- uc/any *-dolphin-node-N  (N<=3)   -> aws-bd-hadoop-node-N
- uc/any *-kafka-node-N    (N<=3)   -> aws-bd-hadoop-node-N
- uc/any *-hbase-node-N    (N<=2)   -> aws-bd-hadoop-node-N
- uc-bd-streampark                 -> aws-bd-hadoop-node-4
- uc-bd-kafka-map                  -> aws-bd-hadoop-node-1
- uc/any *-starrocks-node-N         -> aws-bd-starrocks-node-N

用法示例：
  python3 tools/update_hosts_yml_ip_from_aws.py --env test --region ap-northeast-1
  python3 tools/update_hosts_yml_ip_from_aws.py --in environments/test/hosts.yml --write
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path


AWS_HADOOP_NAMES = [f"aws-bd-hadoop-node-{i}" for i in range(1, 6)]
AWS_STARROCKS_NAMES = [f"aws-bd-starrocks-node-{i}" for i in range(1, 4)]


def sh_json(args: list[str]) -> object:
    p = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if p.returncode != 0:
        raise SystemExit(
            "ERROR: AWS CLI command failed.\n"
            f"  cmd: {' '.join(args)}\n"
            f"  exit_code: {p.returncode}\n"
            f"  stderr: {p.stderr.strip() or '<empty>'}\n"
            f"  stdout: {p.stdout.strip() or '<empty>'}\n"
        )
    try:
        return json.loads(p.stdout)
    except Exception as e:
        raise SystemExit(f"ERROR: failed to parse json output: {e}\nRAW:\n{p.stdout[:2000]}")


def aws_name_to_private_ip(region: str) -> dict[str, str]:
    # Query by tag:Name values (supports wildcard via multiple values like aws-bd-hadoop-node-*)
    filters = [
        "Name=instance-state-name,Values=running",
        "Name=tag:Name,Values=aws-bd-hadoop-node-*,aws-bd-starrocks-node-*",
    ]
    cmd = ["aws", "ec2", "describe-instances", "--region", region, "--output", "json"]
    for f in filters:
        cmd += ["--filters", f]
    obj = sh_json(cmd)
    out: dict[str, str] = {}
    for r in obj.get("Reservations", []):
        for inst in r.get("Instances", []):
            ip = (inst.get("PrivateIpAddress") or "").strip()
            tags = {t.get("Key"): t.get("Value") for t in (inst.get("Tags") or []) if t.get("Key")}
            name = (tags.get("Name") or "").strip()
            if name and ip:
                out[name] = ip
    return out


_re_node = re.compile(r".*-node-(\d+)$")
_re_starrocks = re.compile(r".*starrocks.*-node-(\d+)$")
_re_hadoop = re.compile(r".*hadoop.*-node-(\d+)$")
_re_zk = re.compile(r".*zookeeper.*-node-(\d+)$")
_re_collector = re.compile(r".*collector.*-node-(\d+)$")
_re_dolphin = re.compile(r".*dolphin.*-node-(\d+)$")
_re_kafka = re.compile(r".*kafka.*-node-(\d+)$")
_re_hbase = re.compile(r".*hbase.*-node-(\d+)$")


def map_inventory_host_to_aws_name(hostname: str) -> str | None:
    h = (hostname or "").strip()
    if not h:
        return None

    # explicit special cases from your UCLOUD inventory
    if h == "uc-bd-streampark":
        return "aws-bd-hadoop-node-4"
    if h == "uc-bd-kafka-map":
        return "aws-bd-hadoop-node-1"

    # starrocks physical nodes
    m = _re_starrocks.match(h)
    if m:
        n = int(m.group(1))
        if 1 <= n <= 3:
            return f"aws-bd-starrocks-node-{n}"

    # hadoop physical nodes
    m = _re_hadoop.match(h)
    if m:
        n = int(m.group(1))
        if 1 <= n <= 5:
            return f"aws-bd-hadoop-node-{n}"

    # logical roles colocated on hadoop nodes 1..3 (or 1..2 for hbase)
    for rx, max_n in (
        (_re_zk, 3),
        (_re_collector, 3),
        (_re_dolphin, 3),
        (_re_kafka, 3),
    ):
        m = rx.match(h)
        if m:
            n = int(m.group(1))
            if 1 <= n <= max_n:
                return f"aws-bd-hadoop-node-{n}"

    m = _re_hbase.match(h)
    if m:
        n = int(m.group(1))
        if 1 <= n <= 2:
            return f"aws-bd-hadoop-node-{n}"

    # if the inventory already uses aws-* hostnames, keep them
    if h.startswith("aws-bd-hadoop-node-") or h.startswith("aws-bd-starrocks-node-"):
        return h

    # fallback: try to map any *-node-N to hadoop node N if within 1..5
    m = _re_node.match(h)
    if m:
        n = int(m.group(1))
        if 1 <= n <= 5:
            return f"aws-bd-hadoop-node-{n}"

    return None


def update_hosts_file_text(text: str, aws_ips: dict[str, str], set_user: str | None) -> tuple[str, int]:
    """
    Line-based update to preserve comments/formatting.
    Finds blocks like:
      - hostname:
          ansible_host: x.x.x.x
    and replaces ansible_host based on hostname mapping.
    """
    lines = text.splitlines(True)  # keep newlines
    out: list[str] = []

    current_host: str | None = None
    current_host_indent: str | None = None
    desired_ip: str | None = None
    saw_ansible_user_in_block = False

    def _reset_block():
        nonlocal current_host, current_host_indent, desired_ip, saw_ansible_user_in_block
        current_host = None
        current_host_indent = None
        desired_ip = None
        saw_ansible_user_in_block = False

    updated = 0

    host_line_re = re.compile(r"^(\s*)-\s*([A-Za-z0-9_.-]+)\s*:\s*$")
    ansible_host_re = re.compile(r"^(\s*)ansible_host\s*:\s*([0-9.]+)\s*$")
    ansible_user_re = re.compile(r"^\s*ansible_user\s*:\s*.+\s*$")

    for line in lines:
        mhost = host_line_re.match(line.rstrip("\n"))
        if mhost:
            # entering new host block
            current_host_indent = mhost.group(1)
            current_host = mhost.group(2)
            saw_ansible_user_in_block = False

            aws_name = map_inventory_host_to_aws_name(current_host)
            desired_ip = aws_ips.get(aws_name or "", None) if aws_name else None
            out.append(line)
            continue

        if current_host is not None:
            if ansible_user_re.match(line):
                saw_ansible_user_in_block = True

            m_ip = ansible_host_re.match(line.rstrip("\n"))
            if m_ip and desired_ip:
                indent = m_ip.group(1)
                old_ip = m_ip.group(2)
                if old_ip != desired_ip:
                    out.append(f"{indent}ansible_host: {desired_ip}\n")
                    updated += 1
                else:
                    out.append(line)

                # optionally add ansible_user right after ansible_host (if not already present in block)
                if set_user and not saw_ansible_user_in_block:
                    out.append(f"{indent}ansible_user: {set_user}\n")
                    saw_ansible_user_in_block = True
                continue

        out.append(line)

    return "".join(out), updated


def main() -> int:
    ap = argparse.ArgumentParser(description="Update environments/<env>/hosts.yml ansible_host from AWS EC2 private IPs")
    ap.add_argument("--region", default=os.environ.get("AWS_REGION", "ap-northeast-1"))
    ap.add_argument("--env", default="", help="environments 下的环境名（例如 test/prod-soso）。与 --in 二选一")
    ap.add_argument("--in", dest="in_file", default="", help="输入 hosts.yml 路径（优先级高于 --env）")
    ap.add_argument("--out", dest="out_file", default="", help="输出路径（不填则覆盖输入文件，需配合 --write）")
    ap.add_argument("--write", action="store_true", help="真正写文件（不传则只 dry-run 输出统计）")
    ap.add_argument("--set-user", default="ansible", help="补充/写入 ansible_user（默认 ansible；设为空表示不写）")
    args = ap.parse_args()

    repo_root = Path(__file__).resolve().parents[1]  # sosovalue-bigdata-ansible/
    if args.in_file:
        in_path = Path(args.in_file)
        if not in_path.is_absolute():
            in_path = repo_root / in_path
    else:
        if not args.env:
            raise SystemExit("ERROR: need --env or --in")
        in_path = repo_root / "environments" / args.env / "hosts.yml"

    if not in_path.exists():
        raise SystemExit(f"ERROR: hosts.yml not found: {in_path}")

    out_path = None
    if args.out_file:
        out_path = Path(args.out_file)
        if not out_path.is_absolute():
            out_path = repo_root / out_path
    else:
        out_path = in_path

    set_user = (args.set_user or "").strip() or None

    aws_ips = aws_name_to_private_ip(args.region)
    missing = [n for n in AWS_HADOOP_NAMES + AWS_STARROCKS_NAMES if n not in aws_ips]
    if missing:
        print(f"[WARN] some expected EC2 names not found in AWS (tag:Name): {missing}", file=sys.stderr)
        print("[WARN] will update only hosts that can be mapped + found.", file=sys.stderr)

    original = in_path.read_text(encoding="utf-8")
    updated_text, changed = update_hosts_file_text(original, aws_ips, set_user=set_user)
    print(f"[INFO] input={in_path}")
    print(f"[INFO] region={args.region} aws_found={len(aws_ips)} changed_ansible_host={changed} set_user={set_user or '<no>'}")

    if not args.write:
        print("[DRYRUN] not writing file. Use --write to overwrite.")
        return 0

    out_path.write_text(updated_text, encoding="utf-8")
    print(f"[OK] wrote: {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

