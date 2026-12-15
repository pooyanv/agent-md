"""Exercise the packaged MCP process using temporary vaults and standard I/O."""

import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile
import uuid


class Client:
    def __init__(self, server, vault, version="2025-11-25", writable=False, grant=None):
        command = [str(server), "--vault", str(vault)]
        if writable == "suggest":
            command.append("--suggest")
        elif writable:
            command.append("--write")
        if grant:
            command.extend(["--agent-access", grant])
        self.process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        stderr=subprocess.PIPE, text=True, encoding="utf-8")
        self.request_id = 0
        result = self.request("initialize", {"protocolVersion": version,
            "capabilities": {}, "clientInfo": {"name": "Agent MD test", "version": "1"}})["result"]
        assert result["protocolVersion"] == version
        assert result["serverInfo"]["name"] == "agent-md"
        self.send({"method": "notifications/initialized"})

    def send(self, message):
        self.process.stdin.write(json.dumps({"jsonrpc": "2.0", **message}) + "\n")
        self.process.stdin.flush()

    def request(self, method, params=None):
        self.request_id += 1
        self.send({"id": self.request_id, "method": method, "params": params or {}})
        assert select.select([self.process.stdout], [], [], 10)[0], f"Timed out on {method}"
        reply = self.process.stdout.readline()
        assert reply, self.process.stderr.read()
        response = json.loads(reply)
        assert response["id"] == self.request_id, response
        return response

    def tools(self):
        return {tool["name"] for tool in self.request("tools/list")["result"]["tools"]}

    def call(self, name, **arguments):
        return self.request("tools/call", {"name": name, "arguments": arguments})

    def result(self, name, **arguments):
        result = self.call(name, **arguments)["result"]
        assert not result.get("isError"), result
        return result.get("structuredContent") or json.loads(result["content"][0]["text"])

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        self.process.stdin.close()
        try:
            self.process.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()
        self.process.stdout.close()
        self.process.stderr.close()


def main(server):
    with tempfile.TemporaryDirectory(prefix="agent-md-mcp-") as temp:
        temp = Path(temp)
        vault = temp / "Test's Vault"
        vault.mkdir()
        notes = vault / "Notes"
        notes.mkdir()
        original = "# Plan\r\n\r\nسلام 🌿\r\nunique text\r\n"
        plan = notes / "Plan.md"
        plan.write_bytes(original.encode())
        graph = 'flowchart LR\n A[Start] --> B[Done]\n%% agentmd-settings {"orthogonal":true}\n'
        (vault / "Flow.mmd").write_text(graph, encoding="utf-8")
        (vault / "Test.feature").write_text("Feature: Unique test\n", encoding="utf-8")
        (vault / "Guide.markdown").write_text("Guide\n", encoding="utf-8")
        (vault / "private.txt").touch()
        (vault / ".hidden.md").touch()
        os.mkfifo(vault / "pipe.md")
        outside = temp / "Outside.md"
        outside.write_text("Private outside vault", encoding="utf-8")
        (vault / "Escape.md").symlink_to(outside)
        (vault / "EscapeFolder").symlink_to(temp, target_is_directory=True)

        with Client(server, vault) as client:
            assert client.tools() == {"list_documents", "search_documents", "read_document"}
            assert client.request("ping")["result"] == {}
            first = client.result("list_documents", limit=2)
            second = client.result("list_documents", after=first["next_after"])
            assert first["paths"] + second["paths"] == ["Flow.mmd", "Guide.markdown", "Notes/Plan.md", "Test.feature"], (first, second)
            assert second["next_after"] is None
            graph_result = client.result("read_document", path="Flow.mmd")
            assert graph_result["content"] == graph
            pieces = []
            offset = 0
            while offset is not None:
                page = client.result("read_document", path="Notes/Plan.md", byte_offset=offset, max_bytes=5)
                pieces.append(page["content"])
                offset = page["next_byte_offset"]
            assert "".join(pieces) == original
            assert page["revision"] == hashlib.sha256(original.encode()).hexdigest()
            search = client.result("search_documents", query="UNIQUE", limit=1)
            assert search["matches"][0]["line"] == 4
            assert client.result("search_documents", query="unique", after=search["next_after"])["matches"][0]["path"] == "Test.feature"
            for path in ("../Outside.md", "Escape.md", "EscapeFolder/Outside.md", ".hidden.md", "pipe.md", str(plan)):
                assert client.call("read_document", path=path)["result"]["isError"], path
            assert "error" in client.call("create_document", path="No.md", content="Denied")
            assert "error" in client.call("read_document", path="Flow.mmd", max_bytes=True)
            assert "error" in client.call("read_document", path="Flow.mmd", external_path="x")

        with Client(server, vault, version="2024-11-05") as legacy:
            response = legacy.call("read_document", path="Flow.mmd")["result"]
            assert "structuredContent" not in response
            assert json.loads(response["content"][0]["text"])["content"] == graph

        with Client(server, vault, writable=True) as first, Client(server, vault, writable=True) as second:
            assert {"create_document", "replace_text"} <= first.tools()
            first.result("create_document", path="Notes/New.md", content="New file")
            assert first.call("create_document", path="Notes/New.md", content="Overwrite")["result"]["isError"]
            assert (notes / "New.md").read_text() == "New file"
            assert first.call("create_document", path="EscapeFolder/New.md", content="Outside")["result"]["isError"]
            revision = first.result("read_document", path="Notes/Plan.md")["revision"]
            arguments = {"path": "Notes/Plan.md", "revision": revision, "old_text": "unique text", "new_text": "updated text"}
            with Client(server, vault, writable="suggest") as reviewer:
                assert reviewer.tools() == {"list_documents", "search_documents", "read_document", "propose_edit"}
                assert "error" in reviewer.call("replace_text", **arguments)
                assert reviewer.call("propose_edit", **dict(arguments, revision="stale"))["result"]["isError"]
                pending = reviewer.result("propose_edit", reason="Clarify", **arguments)
                assert pending["status"] == "pending" and plan.read_bytes() == original.encode()
                entry = vault / ".agentmd-proposals" / (pending["id"] + ".json")
                assert json.loads(entry.read_text())["new"] == "updated text"
            with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
                calls = [pool.submit(client.call, "replace_text", **arguments) for client in (first, second)]
                results = [call.result()["result"] for call in calls]
            success = [result["structuredContent"] for result in results if not result.get("isError")]
            assert len(success) == 1, results
            assert plan.read_bytes() == original.replace("unique text", "updated text").encode()
            assert (vault / success[0]["recovery_path"]).read_bytes() == original.encode()
            assert first.call("replace_text", **arguments)["result"]["isError"]
            duplicate = first.result("create_document", path="Repeat.md", content="aaa")
            assert first.call("replace_text", path="Repeat.md", revision=duplicate["revision"],
                              old_text="aa", new_text="b")["result"]["isError"]
            assert (vault / "Repeat.md").read_text() == "aaa"
            assert not (temp / "New.md").exists()
            assert outside.read_text() == "Private outside vault"
            assert all(not item.startswith(".") for item in first.result("list_documents")["paths"])
        print("PASS: MCP discovery, Unicode paging, search, path boundaries, read-only mode, and recovery-safe writes")

    with tempfile.TemporaryDirectory(prefix="agent-md-access-") as temp:
        vault = Path(temp).resolve()
        (vault / ".agentmd-agent-vault").write_text("1\n")
        grants = vault / ".agentmd-agent-access"
        grants.mkdir()
        first_token, second_token = (str(uuid.uuid4()).upper() for _ in range(2))
        first, second = f"0-{first_token}", f"1-{second_token}"
        (grants / "0").write_text(first_token)
        (grants / "1").write_text(second_token)

        def denied_at_start(grant=None):
            command = [str(server), "--vault", str(vault), "--write"]
            if grant:
                command.extend(["--agent-access", grant])
            result = subprocess.run(command, input="", capture_output=True, text=True, timeout=5)
            assert result.returncode != 0 and "no access" in result.stderr, result

        denied_at_start()
        denied_at_start(f"0-{second_token}")
        with Client(server, vault, writable=True, grant=first) as codex, \
                Client(server, vault, writable=True, grant=second) as claude:
            codex.result("create_document", path="Task.md", content="# Shared task")
            assert claude.result("read_document", path="Task.md")["content"] == "# Shared task"
            (grants / "0").unlink()
            assert codex.call("list_documents")["result"]["isError"]
            assert codex.call("read_document", path="Task.md")["result"]["isError"]
            assert codex.call("create_document", path="Denied.md", content="Denied")["result"]["isError"]
            assert claude.result("read_document", path="Task.md")["content"] == "# Shared task"
            claude.result("create_document", path="Handoff.md", content="Continue here")
            denied_at_start(first)
            new_token = str(uuid.uuid4()).upper()
            (grants / "0").write_text(new_token)
            denied_at_start(first)
            with Client(server, vault, grant=f"0-{new_token}") as reconnected:
                assert reconnected.result("read_document", path="Handoff.md")["content"] == "Continue here"
        print("PASS: Agent Vault grants are independent, revocable in live sessions, and renewed with fresh tokens")


    with tempfile.TemporaryDirectory() as temp:
        vault = Path(temp)
        with Client(server, vault, writable=True) as client:
            assert "save_prompt_version" in client.tools()
            project = "Support Assistant.md"
            body = "# Support Assistant\n\nGuide new users."
            client.result("create_document", path=project, content=body)
            first = client.result("save_prompt_version", project_path=project, prompt="Ask one question.\n")
            assert first == {"project_path": project, "path": "Support Assistant.subpages/v001.md",
                             "version": "v001", "created": True}
            same = client.result("save_prompt_version", project_path=project, prompt="Ask one question.\n")
            assert same["path"] == first["path"] and not same["created"]
            with Client(server, vault, writable=True) as second:
                updated = second.result("save_prompt_version", project_path=project, prompt="Wait for the reply.\n")
                assert updated["version"] == "v002" and updated["created"]
            assert (vault / first["path"]).read_text() == "# v001\n\nAsk one question.\n"
            assert (vault / project).read_text() == body
            assert client.call("save_prompt_version", project_path=project, prompt="  ")["result"]["isError"]
            assert client.call("save_prompt_version", project_path="../Outside.md", prompt="Test")["result"]["isError"]
            client.result("create_document", path="Unsafe.md", content="# Test")
            (vault / "Unsafe.subpages").symlink_to(vault)
            assert client.call("save_prompt_version", project_path="Unsafe.md", prompt="Test")["result"]["isError"]
            client.result("create_document", path="Existing.md", content="# Project\n[A](Old%20name.subpages/A.md)")
            result = client.result("save_prompt_version", project_path="Existing.md", prompt="Test")
            assert result["path"] == "Old name.subpages/v001.md"
        print("PASS: prompt versions are numbered project subpages with exact text, safe retries, and vault boundaries")


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve())
