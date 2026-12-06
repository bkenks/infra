#!/usr/bin/python
"""Mint a Pangolin machine client through the Integration API, or re-key the one that exists."""

from __future__ import annotations

import json
import secrets
import string
from urllib.error import HTTPError
from urllib.parse import urlencode

from ansible.module_utils.basic import AnsibleModule
from ansible.module_utils.urls import open_url

DOCUMENTATION = r"""
module: pangolin_client
short_description: Mint or re-key a Pangolin machine client
description:
  - Creates a machine client with the given name and secret.
  - If a client with that name already exists its secret is replaced instead, which keeps its access grants.
  - Always changes something, so only call it for a host that has no client credentials.
options:
  api_url:
    description: Integration API base URL, including the version.
    type: str
    required: true
  api_key:
    description: Integration API key.
    type: str
    required: true
  org_id:
    description: Organization the client belongs to.
    type: str
    required: true
  name:
    description: Client name.
    type: str
    required: true
  secret:
    description: Secret the client will authenticate with.
    type: str
    required: true
"""

RETURN = r"""
client_id:
  description: The id the client authenticates with (its olm id). Empty in check mode when the client would be created.
  type: str
  returned: always
rekeyed:
  description: Whether an existing client was re-keyed instead of a new one created.
  type: bool
  returned: always
"""


def main() -> None:
    module = AnsibleModule(
        argument_spec={
            "api_url": {"type": "str", "required": True},
            "api_key": {"type": "str", "required": True, "no_log": True},
            "org_id": {"type": "str", "required": True},
            "name": {"type": "str", "required": True},
            "secret": {"type": "str", "required": True, "no_log": True},
        },
        supports_check_mode=True,
    )
    args = module.params
    base = args["api_url"].rstrip("/")
    headers = {"Authorization": "Bearer " + args["api_key"], "Content-Type": "application/json"}

    def call(method: str, path: str, body: dict | None = None) -> dict:
        try:
            response = open_url(
                base + path,
                method=method,
                headers=headers,
                data=json.dumps(body) if body is not None else None,
                timeout=30,
            )
            return json.loads(response.read())["data"]
        except HTTPError as err:
            detail = err.read().decode(errors="replace")
            module.fail_json(msg=f"{method} {path} returned {err.code}: {detail}")
        except Exception as err:  # noqa: BLE001 - any transport failure is reported the same way
            module.fail_json(msg=f"{method} {path} failed: {err}")
        return {}

    org = "/org/" + args["org_id"]
    # The query is a substring match, so narrow it to the exact name.
    found = call("GET", org + "/clients?" + urlencode({"query": args["name"], "pageSize": 1000}))
    existing = [c for c in found["clients"] if c["name"] == args["name"]]

    if existing:
        if module.check_mode:
            module.exit_json(changed=True, client_id="", rekeyed=True)
        rekey = call(
            "POST",
            f"/re-key/{existing[0]['clientId']}/regenerate-client-secret",
            {"secret": args["secret"], "disconnect": True},
        )
        module.exit_json(changed=True, client_id=rekey["olmId"], rekeyed=True)

    if module.check_mode:
        module.exit_json(changed=True, client_id="", rekeyed=False)

    # pick-client-defaults only previews the next free subnet, it doesn't reserve it, so
    # callers must run this module one host at a time (throttle: 1).
    subnet = call("GET", org + "/pick-client-defaults")["subnet"]
    client_id = "".join(secrets.choice(string.ascii_lowercase + string.digits) for _ in range(15))
    call(
        "PUT",
        org + "/client",
        {"name": args["name"], "type": "olm", "olmId": client_id, "secret": args["secret"], "subnet": subnet},
    )
    module.exit_json(changed=True, client_id=client_id, rekeyed=False)


if __name__ == "__main__":
    main()
