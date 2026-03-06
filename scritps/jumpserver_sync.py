#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Jumpserver 资产自动纳管（集中式脚本）

运行位置建议：Terraform Server / Jenkins 主机（一台管理机即可）

依赖：
- python3（仅标准库）
- aws cli（用于拉取 EC2/Subnet 信息）

环境变量：
- JUMPSERVER_URL: Jumpserver Base URL，例如 http://jumpserver.ops.internal （你们当前走 80）
- JUMPSERVER_TOKEN: Jumpserver API Token（建议使用专用 API 用户生成）
- JUMPSERVER_ORG_ID: 可选，组织 ID（UUID）。不填则不加 X-JMS-ORG header
- JUMPSERVER_SSH_USERNAME: 可选，绑定到资产的 SSH 用户名（默认 ubuntu）
- JUMPSERVER_SSH_PRIVATE_KEY: 可选，绑定到资产的 SSH 私钥内容（与 EC2 KeyPair 匹配）
- JUMPSERVER_SSH_PRIVATE_KEY_FILE: 可选，从文件读取 SSH 私钥（优先级高于 JUMPSERVER_SSH_PRIVATE_KEY）
- AWS_REGIONS: 逗号分隔区域列表，例如 ap-northeast-1

可选过滤：
- TAG_ENV: 仅同步 Tag 环境（例如 prod），脚本会按 tag:environment=TAG_ENV 过滤
- ONLY_RUNNING: 默认 true；设置为 false 将包含非 running

可选调试：
- --probe-nodes-api: 探测当前 JumpServer v4 的 nodes API 行为（强烈建议保留，用于排障）

目录规则（可按需改成从文件加载）：
- Subnet tag:Name -> Jumpserver 目录：
  private-devops01 -> ops/ops-01
  private-devops02 -> ops/ops-02
  private-backend  -> soso/backend
  private-bigdata  -> soso/bigdata
  private-shared   -> soso/shared

更细分类：
- soso：使用实例 tag:Service 作为第三层目录（例如 crawler）
- 对 crawler 额外加 tag:Role 作为第四层（例如 master/worker）
- ops：默认不按 Service 分层（与生产目录一致）；安全类主机可落到 ops/ops-01/security
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
import base64
import hashlib
import hmac
import email.utils
import urllib.error
import urllib.parse
import urllib.request


SUBNET_NAME_TO_PATH = {
    "private-devops01": "ops/ops-01",
    "private-devops02": "ops/ops-02",
    "private-backend": "soso/backend",
    "private-bigdata": "soso/bigdata",
    "private-shared": "soso/shared",
}

OPS_SECURITY_SERVICES = {
    # prod-ops/devops-01 里常见的安全类主机（按你提供的生产目录：ops/ops-01/security）
    "cloudwalker-edr",
    "cloudwalker-hids",
    "edr",
    "hids",
    "security",
}


def _looks_like_ops_security(tags: dict) -> bool:
    svc = (tags.get("Service") or "").strip().lower()
    name = (tags.get("Name") or "").strip().lower()
    if svc in OPS_SECURITY_SERVICES:
        return True
    return any(s in name for s in OPS_SECURITY_SERVICES)


def subnet_name_to_base_path(subnet_name: str) -> str | None:
    """
    Match AWS Subnet tag:Name to base path.

    In this repo, subnet tag:Name often looks like:
      - prod-ops-private-devops01-1a
      - prod-ops-private-devops02-1c
      - prod-soso-private-backend-1a
    while our original mapping keys are logical names (private-devops01, ...).
    So we support:
    - exact match
    - substring match for the known logical keys
    """
    subnet_name = (subnet_name or "").strip()
    if not subnet_name:
        return None
    if subnet_name in SUBNET_NAME_TO_PATH:
        return SUBNET_NAME_TO_PATH[subnet_name]
    for key, path in SUBNET_NAME_TO_PATH.items():
        if key in subnet_name:
            return path
    return None


def env(name: str, default: str | None = None) -> str:
    v = os.environ.get(name, default)
    if v is None or v == "":
        raise SystemExit(f"缺少环境变量: {name}")
    return v


def env_opt(name: str, default: str = "") -> str:
    return os.environ.get(name, default) or default


def sh_json(args: list[str]) -> object:
    p = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if p.returncode != 0:
        raise RuntimeError(f"命令失败: {' '.join(args)}\n{p.stderr}")
    return json.loads(p.stdout)


def http_json(method: str, url: str, headers: dict, payload: dict | None = None, timeout: int = 15):
    data = None
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers = {**headers, "Content-Type": "application/json"}
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read()
            if not raw:
                return resp.status, None
            return resp.status, json.loads(raw.decode("utf-8"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        try:
            return e.code, json.loads(body)
        except Exception:
            return e.code, {"error": body}


def _unwrap_results(data):
    """
    JumpServer APIs may return:
    - list
    - paginated dict: {"count":..., "results":[...]}
    """
    if isinstance(data, list):
        return data
    if isinstance(data, dict) and isinstance(data.get("results"), list):
        return data["results"]
    return []


class JumpserverClient:
    def __init__(self, base_url: str, token: str, org_id: str = ""):
        self.base_url = base_url.rstrip("/")
        self.org_id = org_id or ""
        self._org_root_node_id: str | None = None
        self._nodes_by_full_value: dict[str, dict] | None = None
        self._cached_system_user_id: str | None = None
        self._cached_account_template_id: str | None = None

        # Auth modes:
        # 1) Token/Bearer token
        # 2) Signature (AccessKey/SecretKey) - JumpServer may respond with:
        #    WWW-Authenticate: Signature realm="api",headers="(request-target) date"
        self.access_key = env_opt("JUMPSERVER_ACCESS_KEY", "").strip()
        self.secret_key = env_opt("JUMPSERVER_SECRET_KEY", "").strip()
        self.use_signature = bool(self.access_key and self.secret_key)

        self.headers = {}
        if self.org_id:
            self.headers["X-JMS-ORG"] = self.org_id

        if not self.use_signature:
            # Token/JWT behavior:
            # - If token already includes scheme (contains a space), use as-is.
            # - Else if env JUMPSERVER_AUTH_SCHEME is set, use that scheme.
            # - Else (default) try Token first; if 401, retry with Bearer.
            token = (token or "").strip()
            scheme_env = os.environ.get("JUMPSERVER_AUTH_SCHEME")
            if " " in token:
                self._auth_candidates = [token]
            elif scheme_env and scheme_env.strip():
                self._auth_candidates = [f"{scheme_env.strip()} {token}"]
            else:
                self._auth_candidates = [f"Token {token}", f"Bearer {token}"]
        else:
            self._auth_candidates = []

    def _url(self, path: str) -> str:
        return f"{self.base_url}{path}"

    def _signature_headers(self, method: str, url: str) -> dict:
        """
        HTTP Signature auth:
        String-To-Sign:
          (request-target): <method> <path>?<query>
          date: <rfc1123 date>
        Authorization:
          Signature keyId="<access_key>",algorithm="hmac-sha256",headers="(request-target) date",signature="<base64(hmac)>"
        """
        parts = urllib.parse.urlsplit(url)
        path = parts.path or "/"
        if parts.query:
            path = f"{path}?{parts.query}"
        date = email.utils.formatdate(usegmt=True)
        signing_string = f"(request-target): {method.lower()} {path}\n" f"date: {date}"
        digest = hmac.new(self.secret_key.encode("utf-8"), signing_string.encode("utf-8"), hashlib.sha256).digest()
        signature = base64.b64encode(digest).decode("utf-8")
        authorization = (
            f'Signature keyId="{self.access_key}",algorithm="hmac-sha256",'
            f'headers="(request-target) date",signature="{signature}"'
        )
        return {"Date": date, "Authorization": authorization}

    def _request(self, method: str, url: str, payload: dict | None = None):
        last = None
        if self.use_signature:
            headers = dict(self.headers)
            headers.update(self._signature_headers(method, url))
            return http_json(method, url, headers, payload)

        for auth in self._auth_candidates:
            headers = dict(self.headers)
            headers["Authorization"] = auth
            code, data = http_json(method, url, headers, payload)
            if code != 401:
                return code, data
            last = (code, data)
        return last if last is not None else (401, {"detail": "authentication_failed"})

    def list_platforms(self, search: str | None = None):
        url = self._url("/api/v1/assets/platforms/")
        if search:
            url += "?" + urllib.parse.urlencode({"search": search})
        code, data = self._request("GET", url, payload=None)
        if code >= 300:
            raise RuntimeError(f"list_platforms failed: {code} {data}")
        return _unwrap_results(data)

    def resolve_platform_id(self, platform_name: str) -> str | None:
        platform_name = (platform_name or "").strip()
        if not platform_name:
            return None
        items = self.list_platforms(search=platform_name)
        for p in items:
            if (p.get("name") or "").strip().lower() == platform_name.lower():
                return p.get("id")
        # fallback: any partial match
        for p in items:
            if platform_name.lower() in ((p.get("name") or "").strip().lower()):
                return p.get("id")
        return None

    def list_nodes(self, search: str | None = None):
        url = self._url("/api/v1/assets/nodes/")
        if search:
            url += "?" + urllib.parse.urlencode({"search": search})
        code, data = self._request("GET", url, payload=None)
        if code >= 300:
            raise RuntimeError(f"list_nodes failed: {code} {data}")
        return _unwrap_results(data)

    def request_path(self, method: str, path: str, payload: dict | None = None):
        """
        Debug helper: send an authenticated request to a relative API path.
        """
        if not path.startswith("/"):
            path = "/" + path
        return self._request(method.upper(), self._url(path), payload=payload)

    def options_path(self, path: str):
        """
        Some JumpServer endpoints expose field/schema hints via OPTIONS.
        """
        return self.request_path("OPTIONS", path, payload=None)

    @staticmethod
    def _opt_post_fields(options_data: dict | None) -> dict:
        """
        Extract DRF OPTIONS actions.POST fields map if present.
        """
        if not isinstance(options_data, dict):
            return {}
        actions = options_data.get("actions")
        if not isinstance(actions, dict):
            return {}
        post = actions.get("POST")
        if not isinstance(post, dict):
            return {}
        return post

    @staticmethod
    def _opt_field_choices(field_spec: dict | None) -> list:
        if not isinstance(field_spec, dict):
            return []
        ch = field_spec.get("choices")
        return ch if isinstance(ch, list) else []

    @staticmethod
    def _pick_choice(choices: list, preferred: tuple[str, ...]) -> str | None:
        """
        DRF choices might be like: [["ssh_key","SSH key"], ...] or [{"value":"ssh_key","display_name":"SSH key"}]
        """
        normalized: list[str] = []
        for c in choices:
            if isinstance(c, (list, tuple)) and c:
                normalized.append(str(c[0]))
            elif isinstance(c, dict) and c.get("value") is not None:
                normalized.append(str(c["value"]))
        for p in preferred:
            if p in normalized:
                return p
        return normalized[0] if normalized else None

    @staticmethod
    def _as_text(v) -> str:
        """
        Convert API field values into text safely.
        Some JumpServer list endpoints may return nested objects instead of plain strings.
        """
        if v is None:
            return ""
        if isinstance(v, str):
            return v
        if isinstance(v, (int, float, bool)):
            return str(v)
        if isinstance(v, dict):
            for k in ("value", "name", "label", "username", "id"):
                if k in v and v[k] is not None:
                    return str(v[k])
            try:
                return json.dumps(v, ensure_ascii=False)
            except Exception:
                return str(v)
        return str(v)

    def list_nodes_all(self, limit: int = 200):
        """
        Fetch all nodes via limit/offset pagination (JumpServer v4 supports this on most list endpoints).
        """
        out = []
        offset = 0
        while True:
            params = {"limit": limit, "offset": offset}
            url = self._url("/api/v1/assets/nodes/") + "?" + urllib.parse.urlencode(params)
            code, data = self._request("GET", url, payload=None)
            if code >= 300:
                raise RuntimeError(f"list_nodes_all failed: {code} {data}")
            batch = _unwrap_results(data)
            out.extend(batch)
            if not batch or len(batch) < limit:
                break
            offset += limit
        return out

    def list_assets_all(self, limit: int = 200) -> tuple[str, list[dict]]:
        """
        List all host assets across pages.
        Returns (base_endpoint_used, assets_list).

        JumpServer deployments differ:
        - Some use /api/v1/assets/hosts/
        - Some use /api/v1/assets/assets/
        """
        bases = ("/api/v1/assets/hosts/", "/api/v1/assets/assets/")
        # Find the first endpoint that works
        ok_base = None
        for base in bases:
            url0 = self._url(base) + "?" + urllib.parse.urlencode({"limit": 1, "offset": 0})
            code0, _ = self._request("GET", url0, payload=None)
            if code0 == 404:
                continue
            if code0 >= 300:
                raise RuntimeError(f"list assets endpoint check failed: {base} {code0}")
            ok_base = base
            break
        if not ok_base:
            raise RuntimeError("list_assets_all failed: no supported assets endpoint found (hosts/assets)")

        out: list[dict] = []
        offset = 0
        while True:
            params = {"limit": limit, "offset": offset}
            url = self._url(ok_base) + "?" + urllib.parse.urlencode(params)
            code, data = self._request("GET", url, payload=None)
            if code >= 300:
                raise RuntimeError(f"list_assets_all failed: {ok_base} {code} {data}")
            batch = _unwrap_results(data)
            out.extend(batch)
            if not batch or len(batch) < limit:
                break
            offset += limit
        return ok_base, out

    def delete_asset(self, asset_id: str) -> bool:
        """
        Delete an asset by id. Try hosts endpoint first, then assets endpoint.
        """
        asset_id = str(asset_id)
        last_err = None
        for base in ("/api/v1/assets/hosts/", "/api/v1/assets/assets/"):
            code, data = self._request("DELETE", self._url(f"{base}{asset_id}/"), payload=None)
            if code in (200, 202, 204):
                return True
            if code == 404:
                last_err = (base, code, data)
                continue
            last_err = (base, code, data)
        raise RuntimeError(f"delete_asset failed; last={last_err}")

    def _load_nodes_index(self) -> dict[str, dict]:
        if self._nodes_by_full_value is None:
            idx: dict[str, dict] = {}
            for n in self.list_nodes_all():
                fv = (n.get("full_value") or "").strip()
                if fv:
                    idx[fv] = n
            self._nodes_by_full_value = idx
        return self._nodes_by_full_value

    def _put_node_index(self, node: dict):
        fv = (node.get("full_value") or "").strip()
        if not fv:
            return
        idx = self._load_nodes_index()
        idx[fv] = node

    def get_org_root_node_id(self) -> str:
        """
        Resolve the org root node id (usually value/name 'DEFAULT' and full_value '/DEFAULT').
        In this JumpServer v4 deployment, children like 'ops'/'soso' live under this node,
        i.e. their parent is DEFAULT (not null).
        """
        if self._org_root_node_id:
            return self._org_root_node_id
        nodes = self._load_nodes_index()
        n = nodes.get("/DEFAULT")
        if n and n.get("id"):
            self._org_root_node_id = n["id"]
            return n["id"]
        raise RuntimeError("cannot resolve org root node id (DEFAULT)")

    def _find_node_by_full_value(self, full_value: str) -> dict | None:
        full_value = (full_value or "").strip()
        if not full_value:
            return None
        return self._load_nodes_index().get(full_value)

    def update_node(self, node_id: str, payload: dict):
        code, data = self._request("PATCH", self._url(f"/api/v1/assets/nodes/{node_id}/"), payload=payload)
        if code in (200, 201):
            return data
        raise RuntimeError(f"update_node failed: {code} {data}")

    def delete_node(self, node_id: str):
        code, data = self._request("DELETE", self._url(f"/api/v1/assets/nodes/{node_id}/"), payload=None)
        if code in (200, 202, 204):
            return True
        # return server message for debug
        raise RuntimeError(f"delete_node failed: {code} {data}")

    def create_node(self, value: str, full_value: str) -> dict:
        """
        Create node by full_value (reliable in this deployment).
        """
        payload = {"value": value, "full_value": full_value}
        code, data = self._request("POST", self._url("/api/v1/assets/nodes/"), payload=payload)
        if code in (200, 201) and isinstance(data, dict):
            self._put_node_index(data)
            return data
        if code == 400:
            # duplicate: reuse existing by full_value
            existing = self._find_node_by_full_value(full_value)
            if existing:
                return existing
        raise RuntimeError(f"create_node failed: {(code, data)}")

    def ensure_node_path(self, parts: list[str]) -> str:
        """
        Ensure nodes exist by walking full_value path.

        IMPORTANT (based on probe output):
        - list nodes responses include full_value but may NOT include parent/parent_id fields
        - top-level nodes are under org root '/DEFAULT' (not parent=null)
        So the most reliable way is matching by full_value:
          /DEFAULT/ops
          /DEFAULT/ops/ops-01
        """
        self.get_org_root_node_id()  # also warms node index
        current_id = self._find_node_by_full_value("/DEFAULT")["id"]
        current_full = "/DEFAULT"

        for part in parts:
            part = part.strip("/")
            if not part:
                continue
            expected_full = f"{current_full}/{part}"
            existing = self._find_node_by_full_value(expected_full)
            if existing and existing.get("id"):
                current_id = existing["id"]
                current_full = expected_full
                continue

            # Not found -> create under current_id
            created = self.create_node(part, expected_full)
            current_id = created["id"]
            current_full = expected_full

        return current_id

    def upsert_host(
        self,
        name: str,
        address: str,
        node_ids: list[str],
        platform: str = "Linux",
    ):
        protocols = [{"name": "ssh", "port": 22}]
        payload = {
            "name": name,
            "address": address,
            "platform": platform,
            "nodes": node_ids,
            "protocols": protocols,
        }

        for base in ("/api/v1/assets/hosts/", "/api/v1/assets/assets/"):
            # search by address
            url = self._url(base) + "?" + urllib.parse.urlencode({"search": address})
            code, data = self._request("GET", url, payload=None)
            if code == 404:
                continue
            if code >= 300:
                raise RuntimeError(f"list assets failed: {code} {data}")
            existing = None
            for item in _unwrap_results(data):
                if (item.get("address") or item.get("ip") or "") == address:
                    existing = item
                    break
            if existing and existing.get("id"):
                asset_id = existing["id"]
                code2, data2 = self._request("PATCH", self._url(f"{base}{asset_id}/"), payload=payload)
                if code2 in (200, 201):
                    return data2
                # Common case: asset name must be unique; if conflict, retry without changing name
                if code2 == 400 and isinstance(data2, dict) and "name" in data2:
                    p2 = dict(payload)
                    p2.pop("name", None)
                    code3, data3 = self._request("PATCH", self._url(f"{base}{asset_id}/"), payload=p2)
                    if code3 in (200, 201):
                        return data3
                raise RuntimeError(f"update asset failed: {code2} {data2}")
            code2, data2 = self._request("POST", self._url(base), payload=payload)
            if code2 in (200, 201):
                return data2
            # keep last failure for debug
            last_err = (base, code2, data2)

        raise RuntimeError(f"upsert_host failed for all endpoints; last={last_err}")

    def _list_first_ok(self, bases: tuple[str, ...], search: str | None = None) -> list[dict]:
        last_err = None
        seen: list[tuple[str, int, object]] = []
        for base in bases:
            url = self._url(base)
            if search:
                url += "?" + urllib.parse.urlencode({"search": search})
            code, data = self._request("GET", url, payload=None)
            seen.append((base, code, data))
            if code == 404:
                continue
            if code >= 300:
                last_err = (base, code, data)
                continue
            return list(_unwrap_results(data))
        # If all are 404, last_err will be None; include seen for debugging.
        raise RuntimeError(f"list endpoint failed for all candidates; last={last_err}; seen={[(b,c) for (b,c,_) in seen]}")

    def ensure_ssh_system_user(self, username: str, private_key: str) -> str:
        """
        Ensure a JumpServer System User exists for SSH key auth (e.g. ubuntu + private key).
        Returns system user id.

        NOTE: JumpServer v4 API fields may differ between deployments; this function tries
        multiple endpoints and payload shapes.
        """
        if self._cached_system_user_id:
            return self._cached_system_user_id

        username = (username or "").strip()
        if not username:
            raise ValueError("empty ssh username")
        if not (private_key or "").strip():
            raise ValueError("empty ssh private key")

        # JumpServer deployments may differ. Try common variants.
        bases = (
            "/api/v1/assets/system-users/",
            "/api/v1/assets/system_users/",
            "/api/v1/assets/systemusers/",
            "/api/v1/assets/system-user/",
            "/api/v1/assets/system_user/",
        )
        items = self._list_first_ok(bases, search=username)
        for it in items:
            u = (it.get("username") or it.get("name") or "").strip()
            if u.lower() == username.lower() and it.get("id"):
                self._cached_system_user_id = str(it["id"])
                return self._cached_system_user_id

        # Not found -> try create
        payload_candidates = [
            # Most common schema
            {
                "name": username,
                "username": username,
                "protocol": "ssh",
                "login_mode": "ssh_key",
                "private_key": private_key,
            },
            # Alternative fields
            {
                "name": username,
                "username": username,
                "protocol": "ssh",
                "auth_method": "ssh_key",
                "private_key": private_key,
            },
            # Minimal (some deployments infer auth by presence of private_key)
            {"name": username, "username": username, "protocol": "ssh", "private_key": private_key},
        ]

        last_err = None
        for base in bases:
            for payload in payload_candidates:
                code, data = self._request("POST", self._url(base), payload=payload)
                if code in (200, 201) and isinstance(data, dict) and data.get("id"):
                    self._cached_system_user_id = str(data["id"])
                    return self._cached_system_user_id
                last_err = (base, code, data)

        # If create failed, refresh list and try find again (handles "duplicate" race)
        try:
            items = self._list_first_ok(bases, search=username)
            for it in items:
                u = (it.get("username") or it.get("name") or "").strip()
                if u.lower() == username.lower() and it.get("id"):
                    self._cached_system_user_id = str(it["id"])
                    return self._cached_system_user_id
        except Exception:
            pass

        raise RuntimeError(f"ensure_ssh_system_user failed; last={last_err}")

    def ensure_account_template(self, username: str, private_key: str) -> str:
        """
        JumpServer v4 (some deployments): use accounts/account-templates to store SSH username + key.
        Returns account template id.
        """
        if self._cached_account_template_id:
            return self._cached_account_template_id

        username = (username or "").strip()
        if not username:
            raise ValueError("empty ssh username")
        if not (private_key or "").strip():
            raise ValueError("empty ssh private key")

        # Your deployment (probe): only /api/v1/accounts/account-templates/ exists.
        bases = ("/api/v1/accounts/account-templates/",)
        # Use OPTIONS to infer field names / choice values
        opt_post = {}
        try:
            code_o, data_o = self.options_path(bases[0])
            if code_o < 400:
                opt_post = self._opt_post_fields(data_o)
        except Exception:
            opt_post = {}
        items = self._list_first_ok(bases, search=username)
        matches: list[dict] = []
        for it in items:
            u = self._as_text(it.get("username")).strip()
            n = self._as_text(it.get("name")).strip()
            if (u and u.lower() == username.lower()) or (n and n.lower() == username.lower()):
                if it.get("id"):
                    matches.append(it)
        # Prefer ssh_key template if exists
        def _st(it: dict) -> str:
            return self._as_text(it.get("secret_type") or it.get("secretType")).strip()

        preferred = None
        for it in matches:
            if _st(it) == "ssh_key":
                preferred = it
                break
        chosen = preferred or (matches[0] if matches else None)
        if chosen:
            tid = str(chosen["id"])
            st = _st(chosen)
            # If existing template is not ssh_key, try to patch it into ssh_key type.
            if st != "ssh_key":
                st_field = "secret_type" if "secret_type" in opt_post else ("secretType" if "secretType" in opt_post else "secret_type")
                # For your deployment, schema probe shows `secret` and `secret_type` are present.
                key_field = "secret" if ("secret" in opt_post) else ("private_key" if "private_key" in opt_post else ("ssh_key" if "ssh_key" in opt_post else "secret"))
                choices = self._opt_field_choices(opt_post.get(st_field))
                picked = self._pick_choice(choices, ("ssh_key",))
                patch_payload = {st_field: picked or "ssh_key", key_field: private_key}
                try:
                    code_p, data_p = self._request("PATCH", self._url(f"{bases[0]}{tid}/"), payload=patch_payload)
                    if code_p in (200, 201):
                        self._cached_account_template_id = tid
                        return self._cached_account_template_id
                except Exception:
                    pass
            self._cached_account_template_id = tid
            return self._cached_account_template_id

        # Not found -> try create (field names differ across versions)
        # Build payloads using OPTIONS-inferred fields if possible
        st_field = "secret_type" if ("secret_type" in opt_post) else ("secretType" if "secretType" in opt_post else "secret_type")
        choices = self._opt_field_choices(opt_post.get(st_field))
        picked = self._pick_choice(choices, ("ssh_key",))
        key_fields = []
        for k in ("secret", "private_key", "ssh_key", "key"):
            if not opt_post or k in opt_post:
                key_fields.append(k)
        if not key_fields:
            key_fields = ["secret", "private_key", "ssh_key"]

        payload_candidates: list[dict] = []
        for kf in key_fields:
            payload_candidates.append({"name": username, "username": username, st_field: picked or "ssh_key", kf: private_key})
        # also try without st_field (some deployments infer)
        for kf in key_fields:
            payload_candidates.append({"name": username, "username": username, kf: private_key})

        last_err = None
        for base in bases:
            for payload in payload_candidates:
                code, data = self._request("POST", self._url(base), payload=payload)
                if code in (200, 201) and isinstance(data, dict) and data.get("id"):
                    self._cached_account_template_id = str(data["id"])
                    return self._cached_account_template_id
                last_err = (base, code, data)

        # refresh list and try find again (duplicate race)
        try:
            items = self._list_first_ok(bases, search=username)
            for it in items:
                u = (self._as_text(it.get("username")) or self._as_text(it.get("name"))).strip()
                if u.lower() == username.lower() and it.get("id"):
                    self._cached_account_template_id = str(it["id"])
                    return self._cached_account_template_id
        except Exception:
            pass

        raise RuntimeError(f"ensure_account_template failed; last={last_err}")

    def ensure_account_for_asset(self, asset_id: str, username: str, private_key: str, template_id: str | None) -> bool:
        """
        Ensure an account (credential) exists for the given asset.
        Prefer creating from account template when available, else create with private key directly.
        """
        asset_id = str(asset_id)
        username = (username or "").strip()
        if not asset_id or not username:
            return False

        # Your deployment (probe): only /api/v1/accounts/accounts/ exists.
        bases = ("/api/v1/accounts/accounts/",)
        # Infer fields from OPTIONS (best-effort)
        opt_post = {}
        try:
            code_o, data_o = self.options_path(bases[0])
            if code_o < 400:
                opt_post = self._opt_post_fields(data_o)
        except Exception:
            opt_post = {}

        # First try to find existing account by search
        search_terms = [username]
        for term in search_terms:
            try:
                items = self._list_first_ok(bases, search=term)
                for it in items:
                    # try match by username and asset
                    u = self._as_text(it.get("username")).strip()
                    a = it.get("asset") or it.get("asset_id") or it.get("assetId")
                    aid = None
                    if isinstance(a, dict) and a.get("id"):
                        aid = str(a["id"])
                    elif a:
                        aid = str(a)
                    if u.lower() == username.lower() and aid == asset_id and it.get("id"):
                        # If existing is password-type, patch into ssh_key
                        st = self._as_text(it.get("secret_type") or it.get("secretType")).strip()
                        if st == "ssh_key":
                            return True
                        # patch if possible
                        acc_id = str(it["id"])
                        st_field = "secret_type" if ("secret_type" in opt_post) else ("secretType" if "secretType" in opt_post else "secret_type")
                        choices = self._opt_field_choices(opt_post.get(st_field))
                        picked = self._pick_choice(choices, ("ssh_key",))
                        key_field = "secret" if ("secret" in opt_post) else ("private_key" if "private_key" in opt_post else ("ssh_key" if "ssh_key" in opt_post else "secret"))
                        patch_payload = {st_field: picked or "ssh_key", key_field: private_key}
                        try:
                            code_p, data_p = self._request("PATCH", self._url(f"{bases[0]}{acc_id}/"), payload=patch_payload)
                            if code_p in (200, 201):
                                return True
                        except Exception:
                            pass
                        # fallthrough to create another account if patch failed
            except Exception:
                pass

        # Not found -> try create
        payload_candidates: list[dict] = []
        base_name = f"{username}@{asset_id[:8]}"

        # Create from template (preferred)
        if template_id:
            tpl_fields = []
            for f in ("template", "template_id", "account_template", "account_template_id"):
                if not opt_post or f in opt_post:
                    tpl_fields.append(f)
            if not tpl_fields:
                tpl_fields = ["template", "template_id", "account_template", "account_template_id"]
            asset_fields = []
            for f in ("asset", "asset_id", "assetId"):
                if not opt_post or f in opt_post:
                    asset_fields.append(f)
            if not asset_fields:
                asset_fields = ["asset", "asset_id"]
            payload_candidates.extend(
                [
                    {"name": base_name, "username": username, asset_fields[0]: asset_id, tpl_fields[0]: template_id},
                ]
            )
            # add the rest combinations
            for af in asset_fields:
                for tf in tpl_fields:
                    payload_candidates.append({"name": base_name, "username": username, af: asset_id, tf: template_id})

        # Fallback: create account with key directly
        st_field = "secret_type" if ("secret_type" in opt_post) else ("secretType" if "secretType" in opt_post else "secret_type")
        choices = self._opt_field_choices(opt_post.get(st_field))
        picked = self._pick_choice(choices, ("ssh_key",))
        key_fields = []
        for k in ("secret", "private_key", "ssh_key", "key"):
            if not opt_post or k in opt_post:
                key_fields.append(k)
        if not key_fields:
            key_fields = ["secret", "private_key", "ssh_key"]
        asset_fields = []
        for f in ("asset", "asset_id", "assetId"):
            if not opt_post or f in opt_post:
                asset_fields.append(f)
        if not asset_fields:
            asset_fields = ["asset", "asset_id"]
        payload_candidates.extend(
            [
                {**{"name": base_name, "username": username, asset_fields[0]: asset_id, st_field: picked or "ssh_key", key_fields[0]: private_key}},
            ]
        )
        for af in asset_fields:
            for kf in key_fields:
                payload_candidates.append({"name": base_name, "username": username, af: asset_id, st_field: picked or "ssh_key", kf: private_key})

        last_err = None
        for base in bases:
            for payload in payload_candidates:
                code, data = self._request("POST", self._url(base), payload=payload)
                if code in (200, 201):
                    return True
                if code == 409:
                    return True
                last_err = (base, code, data, payload)
        raise RuntimeError(f"ensure_account_for_asset failed; last={last_err}")

    def bind_system_user_to_asset(self, asset_id: str, system_user_id: str) -> bool:
        """
        Bind system user to a host asset. Try multiple endpoints/field names for v4 compatibility.
        """
        asset_id = str(asset_id)
        system_user_id = str(system_user_id)
        if not asset_id or not system_user_id:
            return False

        bases = ("/api/v1/assets/hosts/", "/api/v1/assets/assets/")
        field_payloads = [
            {"system_users": [system_user_id]},
            {"system_user_ids": [system_user_id]},
            {"system_user_id": system_user_id},
            {"system_user": system_user_id},
        ]

        last_err = None
        for base in bases:
            # best-effort: try to merge existing system_users if server returns them
            merged_payloads = list(field_payloads)
            code_g, data_g = self._request("GET", self._url(f"{base}{asset_id}/"), payload=None)
            if code_g in (200, 201) and isinstance(data_g, dict):
                existing_ids: list[str] = []
                for key in ("system_users", "system_user_ids"):
                    v = data_g.get(key)
                    if isinstance(v, list):
                        for x in v:
                            if isinstance(x, dict) and x.get("id"):
                                existing_ids.append(str(x["id"]))
                            elif x:
                                existing_ids.append(str(x))
                if existing_ids:
                    merged = sorted(set(existing_ids + [system_user_id]))
                    merged_payloads = [{"system_users": merged}, {"system_user_ids": merged}] + merged_payloads

            for payload in merged_payloads:
                code, data = self._request("PATCH", self._url(f"{base}{asset_id}/"), payload=payload)
                if code in (200, 201):
                    return True
                if code == 404:
                    break
                last_err = (base, payload, code, data)

        raise RuntimeError(f"bind_system_user_to_asset failed; last={last_err}")

    def probe_system_user_api(self) -> int:
        """
        Probe common System User endpoints to identify which exists in this deployment.
        """
        candidates = (
            "/api/v1/assets/system-users/",
            "/api/v1/assets/system_users/",
            "/api/v1/assets/systemusers/",
            "/api/v1/assets/system-user/",
            "/api/v1/assets/system_user/",
        )
        print("[PROBE] system user endpoints:")
        ok_any = False
        for p in candidates:
            code, data = self.request_path("GET", p, payload=None)
            short = None
            if isinstance(data, dict):
                short = {k: data.get(k) for k in ("detail", "error", "count") if k in data}
            print(f"[PROBE] GET {p} -> {code} {short if short is not None else type(data).__name__}")
            if code < 400:
                ok_any = True
        return 0 if ok_any else 2

    def probe_accounts_api(self) -> int:
        """
        Probe accounts endpoints related to SSH credentials.
        """
        candidates = (
            "/api/v1/accounts/account-templates/",
            "/api/v1/accounts/account_templates/",
            "/api/v1/accounts/accounts/",
            "/api/v1/accounts/account/",
        )
        print("[PROBE] accounts endpoints:")
        ok_any = False
        for p in candidates:
            code, data = self.request_path("GET", p, payload=None)
            short = None
            if isinstance(data, dict):
                short = {k: data.get(k) for k in ("detail", "error", "count") if k in data}
            print(f"[PROBE] GET {p} -> {code} {short if short is not None else type(data).__name__}")
            if code < 400:
                ok_any = True
        return 0 if ok_any else 2

    def probe_accounts_schema(self) -> int:
        """
        Probe OPTIONS/GET to infer which fields are accepted for account templates/accounts.
        This is used to debug why SSH key is treated as password.
        """
        targets = ("/api/v1/accounts/account-templates/", "/api/v1/accounts/accounts/")
        ok_any = False
        for p in targets:
            code_o, data_o = self.options_path(p)
            post = self._opt_post_fields(data_o if isinstance(data_o, dict) else None)
            post_keys = sorted(list(post.keys()))[:60]
            # also print secret_type choices if present
            st_field = "secret_type" if "secret_type" in post else ("secretType" if "secretType" in post else None)
            choices = self._opt_field_choices(post.get(st_field)) if st_field else []
            normalized = []
            for c in choices:
                if isinstance(c, (list, tuple)) and c:
                    normalized.append(str(c[0]))
                elif isinstance(c, dict) and c.get("value") is not None:
                    normalized.append(str(c["value"]))
            print(f"[PROBE] OPTIONS {p} -> {code_o} post_fields={post_keys}")
            if st_field:
                print(f"[PROBE] OPTIONS {p} -> secret_type_field={st_field} choices={normalized[:30]}")
            code_g, data_g = self.request_path("GET", p, payload=None)
            print(f"[PROBE] GET {p} -> {code_g} {type(data_g).__name__}")
            if code_o < 400 or code_g < 400:
                ok_any = True
        return 0 if ok_any else 2


def _read_private_key_from_env() -> str | None:
    path = (os.environ.get("JUMPSERVER_SSH_PRIVATE_KEY_FILE") or "").strip()
    if path:
        try:
            with open(path, "r", encoding="utf-8") as f:
                return f.read().strip() + "\n"
        except Exception as e:
            raise RuntimeError(f"读取私钥文件失败: {path} ({e})")
    key = (os.environ.get("JUMPSERVER_SSH_PRIVATE_KEY") or "").strip()
    if key:
        return key.strip() + "\n"
    return None


def tags_to_dict(tags) -> dict:
    out = {}
    for t in tags or []:
        k = t.get("Key")
        v = t.get("Value")
        if k:
            out[k] = v
    return out


def get_subnet_name(region: str, subnet_id: str) -> str:
    if not subnet_id:
        return ""
    obj = sh_json(["aws", "ec2", "describe-subnets", "--region", region, "--subnet-ids", subnet_id, "--output", "json"])
    subnets = obj.get("Subnets", [])
    if not subnets:
        return ""
    tags = tags_to_dict(subnets[0].get("Tags", []))
    return tags.get("Name", "")


def compute_path(subnet_name: str, tags: dict) -> list[str]:
    # Preferred: use EC2 tags for directory mapping (more stable than deriving from subnet name).
    # Proposed tag convention:
    # - jp-dir: ops|soso
    # - jp-subdir: ops-01|ops-02|backend|bigdata|shared
    # - Service: used as service folder under soso
    jp_dir = (tags.get("jp-dir") or tags.get("jp_dir") or tags.get("JP_DIR") or "").strip()
    jp_subdir = (
        tags.get("jp-subdir")
        or tags.get("jp_subdir")
        or tags.get("JP_SUBDIR")
        or ""
    ).strip()
    if jp_dir and jp_subdir:
        base = f"{jp_dir}/{jp_subdir}"
    else:
        base = subnet_name_to_base_path(subnet_name)
    if not base:
        layer = (tags.get("Layer") or "").strip()
        if layer in ("backend", "bigdata", "shared"):
            base = f"soso/{layer}"
        else:
            base = "ops/unknown"

    parts = [p for p in base.split("/") if p]

    # 参考你提供的生产目录结构：
    # - ops: 资产直接挂在 ops/ops-01 或 ops/ops-02 下；安全类主机放 ops/ops-01/security
    # - soso: 资产挂在 soso/<layer>/<service> 下
    if parts and parts[0] == "ops":
        if _looks_like_ops_security(tags):
            parts.append("security")
        return parts

    service = (tags.get("Service") or "").strip()
    if service:
        parts.append(service)

    role = (tags.get("Role") or "").strip()
    if service == "crawler" and role:
        parts.append(role)

    return parts


def list_instances(region: str, only_running: bool, tag_env: str | None):
    filters = []
    if only_running:
        filters.append("Name=instance-state-name,Values=running")
    if tag_env:
        # 你仓库的 env.hcl 里 environment=prod，这里匹配 tag:environment
        filters.append(f"Name=tag:environment,Values={tag_env}")

    args = ["aws", "ec2", "describe-instances", "--region", region, "--output", "json"]
    for f in filters:
        args += ["--filters", f]

    obj = sh_json(args)
    instances = []
    for r in obj.get("Reservations", []):
        for i in r.get("Instances", []):
            instances.append(i)
    return instances


def _asset_address(a: dict) -> str:
    return (a.get("address") or a.get("ip") or a.get("hostname") or "").strip()


def _asset_node_ids(a: dict) -> list[str]:
    """
    Extract node ids from asset list response.
    Different deployments may return:
    - nodes: ["uuid", ...]
    - nodes: [{"id": "...", ...}, ...]
    - node: "uuid"
    """
    out: list[str] = []
    n = a.get("nodes")
    if isinstance(n, list):
        for x in n:
            if isinstance(x, dict) and x.get("id"):
                out.append(str(x["id"]))
            elif x:
                out.append(str(x))
    else:
        single = a.get("node") or a.get("node_id") or a.get("nodeId")
        if single:
            out.append(str(single))
    return out


def _is_asset_under_prefixes(asset: dict, node_id_to_full: dict[str, str], full_prefixes: list[str]) -> bool:
    ids = _asset_node_ids(asset)
    for nid in ids:
        fv = (node_id_to_full.get(nid) or "").strip()
        if not fv:
            continue
        for p in full_prefixes:
            if fv == p or fv.startswith(p.rstrip("/") + "/"):
                return True
    return False


def prune_missing_assets(
    js: JumpserverClient,
    aws_addresses: set[str],
    prefixes: list[str],
    apply_delete: bool,
    limit: int,
):
    """
    Remove JumpServer assets that are under managed node prefixes but missing from AWS.
    - prefixes: full_value prefixes, e.g. "/DEFAULT/soso/bigdata"
    - apply_delete: False means dry-run
    """
    # Build node id -> full_value map once (cheap-ish) and reuse
    node_id_to_full: dict[str, str] = {}
    for n in js.list_nodes_all():
        nid = n.get("id")
        fv = (n.get("full_value") or "").strip()
        if nid and fv:
            node_id_to_full[str(nid)] = fv

    base, assets = js.list_assets_all(limit=200)
    print(f"[INFO] prune: assets endpoint={base} total_assets={len(assets)} prefixes={prefixes}")

    candidates: list[dict] = []
    for a in assets:
        addr = _asset_address(a)
        if not addr:
            continue
        if not _is_asset_under_prefixes(a, node_id_to_full, prefixes):
            continue
        if addr in aws_addresses:
            continue
        candidates.append(a)

    if not candidates:
        print("[INFO] prune: no missing assets to delete")
        return 0

    # Limit guardrail
    if limit > 0:
        candidates = candidates[:limit]

    deleted = 0
    for a in candidates:
        aid = a.get("id")
        addr = _asset_address(a)
        name = (a.get("name") or "").strip()
        if not aid:
            continue
        if not apply_delete:
            print(f"[DRYRUN] prune: would delete asset id={aid} address={addr} name={name}")
            deleted += 1
            continue
        try:
            js.delete_asset(str(aid))
            print(f"[OK] prune: deleted asset id={aid} address={addr} name={name}")
            deleted += 1
        except Exception as e:
            print(f"[FAIL] prune: delete failed id={aid} address={addr} name={name}: {e}", file=sys.stderr)
            time.sleep(0.2)

    print(f"[INFO] prune: done deleted={deleted} apply_delete={apply_delete}")
    return 0


def list_instances_single(region: str, instance_id: str | None, private_ip: str | None, name_tag: str | None):
    """
    Return matching instances in a single region.
    Priority:
    - instance-id (exact)
    - private-ip-address (exact)
    - tag:Name (exact)
    """
    args = ["aws", "ec2", "describe-instances", "--region", region, "--output", "json"]
    filters = []
    if instance_id:
        args += ["--instance-ids", instance_id]
    else:
        if private_ip:
            filters.append(f"Name=private-ip-address,Values={private_ip}")
        if name_tag:
            filters.append(f"Name=tag:Name,Values={name_tag}")
        for f in filters:
            args += ["--filters", f]
    obj = sh_json(args)
    instances = []
    for r in obj.get("Reservations", []):
        for i in r.get("Instances", []):
            instances.append(i)
    return instances


def probe_nodes_api(js: JumpserverClient) -> int:
    """
    Probe nodes API behavior under the current JumpServer deployment (v4 variants differ).
    Uses the same auth method as the script (Token/Bearer/Signature).
    """
    print("[PROBE] GET /api/v1/assets/nodes/?limit=1")
    code, data = js.request_path("GET", "/api/v1/assets/nodes/?limit=1", payload=None)
    print(f"[PROBE] status={code}")
    print(json.dumps(data, ensure_ascii=False, indent=2)[:4000])

    # Try create with minimal payload
    suffix = str(int(time.time()))
    candidates = [
        ("value_only", {"value": f"__probe__{suffix}"}),
        ("name_value_key", {"name": f"__probe__{suffix}", "value": f"__probe__{suffix}", "key": f"__probe__{suffix}"}),
        ("full_value_only", {"value": f"__probe__{suffix}", "full_value": f"/DEFAULT/__probe__{suffix}"}),
        ("full_value_nested", {"value": f"__probe_child__{suffix}", "full_value": f"/DEFAULT/__probe_parent__{suffix}/__probe_child__{suffix}"}),
        ("with_parent", {"name": f"__probe_child__{suffix}", "value": f"__probe_child__{suffix}", "key": f"__probe_child__{suffix}", "parent": "00000000-0000-0000-0000-000000000000"}),
        ("with_parent_id", {"name": f"__probe_child__{suffix}", "value": f"__probe_child__{suffix}", "key": f"__probe_child__{suffix}", "parent_id": "00000000-0000-0000-0000-000000000000"}),
        ("with_parent_obj", {"name": f"__probe_child__{suffix}", "value": f"__probe_child__{suffix}", "key": f"__probe_child__{suffix}", "parent": {"id": "00000000-0000-0000-0000-000000000000"}}),
    ]

    for label, payload in candidates:
        print(f"[PROBE] POST /api/v1/assets/nodes/ ({label}) payload={json.dumps(payload, ensure_ascii=False)}")
        code, data = js.request_path("POST", "/api/v1/assets/nodes/", payload=payload)
        print(f"[PROBE] status={code} resp={json.dumps(data, ensure_ascii=False)[:2000]}")
        # If it actually created a node, try delete it (best effort)
        if isinstance(data, dict) and data.get("id"):
            node_id = data["id"]
            try:
                js.delete_node(node_id)
                print(f"[PROBE] cleanup: deleted node id={node_id}")
            except Exception as e:
                print(f"[PROBE] cleanup: delete failed id={node_id} err={e}")

    # Critical probe: verify hierarchy behavior using a real parent node
    print("[PROBE] hierarchy test: create parent then create child with various parent encodings")
    suffix2 = str(int(time.time()))
    parent_name = f"__probe_parent__{suffix2}"
    code_p, data_p = js.request_path("POST", "/api/v1/assets/nodes/", payload={"value": parent_name})
    print(f"[PROBE] create parent status={code_p} resp={json.dumps(data_p, ensure_ascii=False)[:1200]}")
    parent_id = data_p.get("id") if isinstance(data_p, dict) else None
    parent_key = data_p.get("key") if isinstance(data_p, dict) else None
    try:
        # refresh parent to get full_value
        pinfo = None
        for n in js.list_nodes_all():
            if str(n.get("id")) == str(parent_id):
                pinfo = n
                break
        print(f"[PROBE] parent id={parent_id} key={parent_key} full_value={(pinfo or {}).get('full_value')}")

        child_name = f"__probe_child__{suffix2}"
        expected_child_full = f"/DEFAULT/{parent_name}/{child_name}"
        parent_payloads = []
        if parent_id:
            parent_payloads += [
                ("parent_id(uuid)", {"parent_id": parent_id}),
                ("parent(uuid)", {"parent": parent_id}),
                ("parent_obj_id", {"parent": {"id": parent_id}}),
            ]
        if parent_key:
            parent_payloads += [
                ("parent_id(key)", {"parent_id": parent_key}),
                ("parent(key)", {"parent": parent_key}),
                ("parent_obj_key", {"parent": {"key": parent_key}}),
            ]

        for lbl, pf in parent_payloads:
            payload = {"name": child_name, "value": child_name, "key": child_name, **pf}
            code_c, data_c = js.request_path("POST", "/api/v1/assets/nodes/", payload=payload)
            cid = data_c.get("id") if isinstance(data_c, dict) else None
            # refresh child to get full_value
            cinfo = None
            if cid:
                for n in js.list_nodes_all():
                    if str(n.get("id")) == str(cid):
                        cinfo = n
                        break
            got_full = (cinfo or data_c or {}).get("full_value")
            print(f"[PROBE] create child ({lbl}) status={code_c} got_full={got_full} expected={expected_child_full}")
            # cleanup child
            if cid:
                try:
                    js.delete_node(cid)
                except Exception:
                    pass
    finally:
        # cleanup parent
        if parent_id:
            try:
                js.delete_node(parent_id)
            except Exception:
                pass

    return 0


def main():
    ap = argparse.ArgumentParser(description="Jumpserver 资产自动纳管（集中式脚本）")
    ap.add_argument("--probe-nodes-api", action="store_true", help="探测当前 JumpServer 的 nodes API 字段/行为（用于对齐 v4 差异）")
    ap.add_argument("--probe-system-user-api", action="store_true", help="探测当前 JumpServer 的 system user API 端点（用于绑定 SSH 用户）")
    ap.add_argument("--probe-accounts-api", action="store_true", help="探测当前 JumpServer 的 accounts/account-templates/accounts 端点（用于绑定 SSH 用户+密钥）")
    ap.add_argument("--probe-accounts-schema", action="store_true", help="探测 accounts/account-templates/accounts 的 OPTIONS schema（用于确认密钥字段/类型）")
    ap.add_argument("--instance-id", help="只同步指定 InstanceId（会在 AWS_REGIONS 内搜索）")
    ap.add_argument("--private-ip", help="只同步指定私网 IP（会在 AWS_REGIONS 内搜索）")
    ap.add_argument("--name-tag", help="只同步指定 tag:Name（会在 AWS_REGIONS 内搜索）")
    ap.add_argument(
        "--prune-missing",
        action="store_true",
        help="清理 Jumpserver 中“在管理目录下但 AWS 已不存在”的资产（默认 dry-run，不会真的删）",
    )
    ap.add_argument(
        "--prune-apply",
        action="store_true",
        help="配合 --prune-missing 使用：真正执行删除（危险操作，建议先 dry-run）",
    )
    ap.add_argument(
        "--prune-prefix",
        action="append",
        default=[],
        help="限定清理范围：Jumpserver node full_value 前缀（可多次传）。默认会使用本脚本内置的 ops/soso 管理目录前缀。",
    )
    ap.add_argument(
        "--prune-limit",
        type=int,
        default=200,
        help="最多删除多少条（防误删保护，默认 200；设为 0 表示不限制）",
    )
    args = ap.parse_args()

    js_url = env("JUMPSERVER_URL")
    js_token = env("JUMPSERVER_TOKEN")
    js_org = env_opt("JUMPSERVER_ORG_ID", "")

    regions = [r.strip() for r in env("AWS_REGIONS").split(",") if r.strip()]
    tag_env = os.environ.get("TAG_ENV")  # optional
    only_running = os.environ.get("ONLY_RUNNING", "true").lower() != "false"

    js = JumpserverClient(js_url, js_token, js_org)

    if args.probe_nodes_api:
        return probe_nodes_api(js)
    if args.probe_system_user_api:
        return js.probe_system_user_api()
    if args.probe_accounts_api:
        return js.probe_accounts_api()
    if args.probe_accounts_schema:
        return js.probe_accounts_schema()

    platform_name = env_opt("JUMPSERVER_PLATFORM_NAME", "Linux")
    platform_id = None
    try:
        platform_id = js.resolve_platform_id(platform_name)
    except Exception:
        platform_id = None
    platform_value = platform_id or platform_name
    if platform_id:
        print(f"[INFO] Jumpserver platform resolved: {platform_name} -> {platform_id}")
    else:
        print(f"[WARN] Jumpserver platform id not resolved for '{platform_name}', using name as-is")

    total = 0
    ok = 0
    single_mode = bool(args.instance_id or args.private_ip or args.name_tag)

    if args.prune_missing and single_mode:
        raise SystemExit("ERROR: --prune-missing 不允许与 --instance-id/--private-ip/--name-tag 同时使用（避免误删范围不清晰）")

    # Optional: bind SSH system user to assets after upsert
    ssh_username = env_opt("JUMPSERVER_SSH_USERNAME", "ubuntu").strip() or "ubuntu"
    ssh_private_key = _read_private_key_from_env()
    ssh_system_user_id: str | None = None
    account_template_id: str | None = None
    use_accounts = False
    if ssh_private_key:
        # Decide binding backend by probing endpoint existence (your deployment uses accounts/* and lacks assets/system-users/*)
        try:
            code_probe, _ = js.request_path("GET", "/api/v1/accounts/account-templates/", payload=None)
            use_accounts = code_probe != 404
        except Exception:
            use_accounts = False

        if use_accounts:
            try:
                account_template_id = js.ensure_account_template(ssh_username, ssh_private_key)
                print(f"[INFO] SSH 账号模板已就绪: {ssh_username} -> {account_template_id}")
            except Exception as e:
                # Not fatal: we can still create per-asset accounts with ssh_key directly
                account_template_id = None
                print(f"[WARN] SSH 账号模板创建/复用失败，将改为直接为每台资产创建 ssh_key 账号: {e}", file=sys.stderr)
        else:
            try:
                ssh_system_user_id = js.ensure_ssh_system_user(ssh_username, ssh_private_key)
                print(f"[INFO] SSH 系统用户已就绪: {ssh_username} -> {ssh_system_user_id}")
            except Exception as e:
                print(f"[WARN] SSH 系统用户初始化失败，将跳过绑定: {e}", file=sys.stderr)
                ssh_system_user_id = None
                account_template_id = None
    for region in regions:
        if single_mode:
            instances = list_instances_single(region, args.instance_id, args.private_ip, args.name_tag)
        else:
            instances = list_instances(region, only_running=only_running, tag_env=tag_env)
        for inst in instances:
            total += 1
            tags = tags_to_dict(inst.get("Tags", []))
            private_ip = inst.get("PrivateIpAddress") or ""
            subnet_id = inst.get("SubnetId") or ""
            if not private_ip:
                continue
            subnet_name = get_subnet_name(region, subnet_id)
            rel = compute_path(subnet_name, tags)
            node_parts = rel

            name = tags.get("Name") or tags.get("Service") or inst.get("InstanceId")
            try:
                node_id = js.ensure_node_path(node_parts)
                asset = js.upsert_host(name=name, address=private_ip, node_ids=[node_id], platform=platform_value)
                if isinstance(asset, dict) and asset.get("id") and ssh_private_key:
                    aid = asset["id"]
                    # Prefer accounts flow (account template / account)
                    if use_accounts:
                        try:
                            js.ensure_account_for_asset(aid, ssh_username, ssh_private_key, account_template_id)
                        except Exception as e:
                            print(f"[WARN] 创建/关联账号失败 {private_ip} ({name}): {e}", file=sys.stderr)
                    elif ssh_system_user_id:
                        try:
                            js.bind_system_user_to_asset(aid, ssh_system_user_id)
                        except Exception as e:
                            # 不影响主流程：至少资产/目录已同步成功
                            print(f"[WARN] 绑定 SSH 用户失败 {private_ip} ({name}): {e}", file=sys.stderr)
                ok += 1
                print(f"[OK] {region} {private_ip} -> /{'/'.join(node_parts)}/ ({name})")
            except Exception as e:
                print(f"[FAIL] {region} {private_ip} ({name}): {e}", file=sys.stderr)
                # 不中断，方便一次性跑全量
                time.sleep(0.2)
        if single_mode and total > 0:
            # found at least one in this region; stop early
            break

    # Optional: prune assets missing from AWS
    if args.prune_missing:
        # Build AWS address set again with the same filters so prune matches "this run's scope".
        aws_addrs: set[str] = set()
        for region in regions:
            for inst in list_instances(region, only_running=only_running, tag_env=tag_env):
                ip = (inst.get("PrivateIpAddress") or "").strip()
                if ip:
                    aws_addrs.add(ip)

        # Default prefixes: same roots this script manages
        default_prefixes = [
            "/DEFAULT/ops/ops-01",
            "/DEFAULT/ops/ops-02",
            "/DEFAULT/soso/backend",
            "/DEFAULT/soso/bigdata",
            "/DEFAULT/soso/shared",
        ]
        prefixes = [p.strip().rstrip("/") for p in (args.prune_prefix or []) if p.strip()]
        if not prefixes:
            prefixes = default_prefixes
        else:
            # normalize to absolute full_value prefixes
            normalized = []
            for p in prefixes:
                if not p.startswith("/"):
                    # treat as relative under DEFAULT
                    normalized.append("/DEFAULT/" + p.strip("/"))
                else:
                    normalized.append(p)
            prefixes = normalized

        prune_missing_assets(
            js=js,
            aws_addresses=aws_addrs,
            prefixes=prefixes,
            apply_delete=bool(args.prune_apply),
            limit=int(args.prune_limit),
        )

    if single_mode and total == 0:
        print("[FAIL] 未找到匹配的实例（请检查 AWS_REGIONS / instance-id / private-ip / name-tag）", file=sys.stderr)
        return 2

    print(f"done: ok={ok} total={total}")
    return 0 if ok == total else 2


if __name__ == "__main__":
    raise SystemExit(main())

