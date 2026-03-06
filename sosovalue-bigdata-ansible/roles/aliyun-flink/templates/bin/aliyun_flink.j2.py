# -*- coding: utf-8 -*-
import os
import sys
import time

from typing import List

from alibabacloud_ververica20220718.client import Client as ververica20220718Client
from alibabacloud_credentials.client import Client as CredentialClient
from alibabacloud_tea_openapi import models as open_api_models
from alibabacloud_ververica20220718 import models as ververica_20220718_models
from alibabacloud_tea_util import models as util_models
from alibabacloud_tea_util.client import Client as UtilClient


class AliyunFlink:
    def __init__(self):
        pass

    @staticmethod
    def create_client() -> ververica20220718Client:
        """
        使用凭据初始化账号Client
        @return: Client
        @throws Exception
        """
        credential = CredentialClient()
        config = open_api_models.Config(
            access_key_id = "{{ FLINK_TASK_KEY | b64decode }}",
            access_key_secret = "{{ FLINK_TASK_SECRET | b64decode }}"
        )
        # Endpoint 请参考 https://api.aliyun.com/product/ververica
        config.endpoint = '{{ FLINK_TASK_ENDPOINT }}'
        return ververica20220718Client(config)

    @staticmethod
    def check_job(client, runtime, job_id: str) -> int:
        """循环检测作业状态，返回 exit code"""
        headers = ververica_20220718_models.GetJobHeaders(
            workspace="{{ FLINK_TASK_WORKSPACE }}"
        )
        while True:
            try:
                resp = client.get_job_with_options(
                    "{{ FLINK_TASK_NAMESPACE }}",
                    job_id,
                    headers,
                    runtime
                )

                if not resp.body.success:
                    print(f"Get job failed: {resp.body.error_message}")
                    return -1

                job_status = resp.body.data.status.current_job_status
                print(f"[Job {job_id}] Current status: {job_status}")

                # 作业仍在运行中的状态
                if job_status in ("STARTING", "RUNNING", "CANCELLING"):
                    time.sleep(5)
                    continue

                # 终态：返回类似 flink run 的 exit code
                if job_status == "FINISHED":
                    return 0
                elif job_status == "FAILED":
                    return 1
                elif job_status == "CANCELLED":
                    return 2
                else:
                    print(f"Unknown terminal status: {job_status}")
                    return -1

            except Exception as e:
                print(f"Exception while checking job: {str(e)}")
                return -1

    @staticmethod
    def run_job(deployment_id: str, queue_name: str, job_params: List[str]) -> int:
        """启动作业并等待状态，返回 exit code"""
        client = AliyunFlink.create_client()
        runtime = util_models.RuntimeOptions()

        headers = ververica_20220718_models.StartJobWithParamsHeaders(
            workspace="{{ FLINK_TASK_WORKSPACE }}"
        )
        restore_strategy = ververica_20220718_models.DeploymentRestoreStrategy(
            kind="NONE",
            allow_non_restored_state=False
        )
        params = ververica_20220718_models.JobStartParameters(
            deployment_id=deployment_id,
            resource_queue_name=queue_name,
            restore_strategy=restore_strategy,
            local_variables=[
                ververica_20220718_models.LocalVariable(
                    name="flinkJobParams",
                    value=" ".join(job_params)
                )
            ]
        )
        request = ververica_20220718_models.StartJobWithParamsRequest(
            body=params
        )
        try:
            resp = client.start_job_with_params_with_options(
                "{{ FLINK_TASK_NAMESPACE }}",
                request,
                headers,
                runtime
            )
            if not resp.body.success:
                print(f"Start job failed: {resp.body.error_message}")
                return -1
            job_id = resp.body.data.job_id
            print(f"Job submitted successfully, jobId={job_id}")
            # 模拟 flink run: 阻塞等待最终状态并返回 exit code
            return AliyunFlink.check_job(client, runtime, job_id)
        except Exception as error:
            print(f"Exception while starting job: {str(e)}")
            try:
                print(e.data.get("Recommend"))
            except Exception:
                pass
            UtilClient.assert_as_string(str(e))
            return -1
