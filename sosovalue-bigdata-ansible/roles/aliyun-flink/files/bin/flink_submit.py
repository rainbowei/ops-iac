# -*- coding: utf-8 -*-
import sys

from typing import List

from aliyun_flink import AliyunFlink


def parse_flink_args(args: List[str]):
    # 删除第一个命令参数，例如 run 或 run-application
    while args and not args[0].startswith("-") and not args[0].startswith("--"):
        args = args[1:]

    tool_params = {}
    job_params = []

    # 找到 -c 的索引，c 后面 class 和 jar 都算作工具参数，剩下的都是 job 参数
    try:
        c_index = args.index("-c")
        job_params = args[c_index + 3 :]  # class + jar 之后的参数
    except ValueError:
        # 没有 -c，则全部视为工具参数或忽略
        job_params = []

    # 解析 -Dkey=value
    for arg in args:
        if arg.startswith("-D") and "=" in arg[2:]:
            k, v = arg[2:].split("=", 1)
            tool_params[k] = v

    return tool_params, job_params

def main(args: List[str]):
    tool_params, job_params = parse_flink_args(args)

    deployment_id = tool_params.get("flink.deployment.id", "default-deployment")
    queue_name = tool_params.get("yarn.application.queue", "default-queue")

    sys.exit(AliyunFlink.run_job(deployment_id, queue_name, job_params))

if __name__ == "__main__":
    main(sys.argv[1:])
