本目录用于 **prod-soso（AWS）** 新环境的 hosts 清单。

## 为什么需要它？

`sosovalue-bigdata-ansible` 的动态 inventory 默认读取：

- `environments/<TARGET_ENV>/hosts.yml`

Terraform 并不会自动把 EC2 的 Private IP “注入”到 Ansible，因此我们用脚本从 AWS API（按 tags）生成该文件。

## 生成 hosts.yml（推荐）

在可以使用 AWS CLI 的机器上执行（例如 bigdata 的 ansible 控制机）：

```bash
cd /opt/tools/sosovalue-bigdata-ansible
python3 tools/gen_hosts_prod_soso_from_aws.py --region ap-northeast-1
```

## 生成 hosts.yml（从“现成模板”替换 IP：迁移 UCLOUD inventory 用）

如果你手里已经有一份完整分组的模板 hosts（例如 `environments/test/hosts.yml`，包含 zookeeper/hadoop/hbase/kafka/dolphin/collector...），
你只想把其中的 `ansible_host: <IP>` 自动替换成 AWS 新建的 8 台主机 IP，可以用：

```bash
cd /opt/tools/sosovalue-bigdata-ansible

# dry-run（不写文件，只打印统计）
python3 tools/update_hosts_yml_ip_from_aws.py --env test --region ap-northeast-1

# 覆盖写回（会改 environments/test/hosts.yml）
python3 tools/update_hosts_yml_ip_from_aws.py --env test --region ap-northeast-1 --write
```

说明：

- 脚本会从 AWS 查询 `tag:Name=aws-bd-hadoop-node-*` 与 `aws-bd-starrocks-node-*` 的私网 IP
- 然后按“node 序号映射规则”替换模板中所有主机条目的 `ansible_host`
- 默认会补一行 `ansible_user: ansible`（可用 `--set-user ''` 关闭）

## 初始化目标主机的 ansible 用户（首次必做）

如果目标主机还没有 `ansible` 用户（你现在就是这种情况），用“初始登录用户”（Ubuntu 通常是 `ubuntu`）先把 `ansible` 用户创建好并分发公钥：

```bash
cd /opt/tools/sosovalue-bigdata-ansible
chmod +x tools/bootstrap_ansible_user_from_hosts.sh
./tools/bootstrap_ansible_user_from_hosts.sh --ssh-user ubuntu --ssh-key /path/to/your.pem
```

生成后，用：

```bash
./ansible.sh install --env prod-soso zookeeper
./ansible.sh install --env prod-soso hadoop-1
./ansible.sh install --env prod-soso hadoop-2
```

