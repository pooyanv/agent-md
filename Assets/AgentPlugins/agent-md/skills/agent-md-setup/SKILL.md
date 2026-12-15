---
name: agent-md-setup
description: Help the user connect or check an Agent MD vault through MCP in a local Codex or Claude Code session. Use for Agent MD setup, access checks, or missing connections.
---

# Connect Agent MD

1. If Agent MD MCP tools are available, use the named connection. If more than one matches, ask which vault to check. Run `list_documents` with a limit of five. Report whether it worked and whether `propose_edit`, `create_document` and `replace_text` are available. An empty vault can pass. Do not write a test file.
2. If the user pasted a setup message from Agent MD, use its exact server entry or command only after the user asks you to configure it. Check that the executable is AgentMDMCP in the installed app and the target is the chosen local vault. Preserve all other entries. If the host will not allow the change, show the instruction from Agent MD and tell the user what remains.
3. If there is no connection or setup message, direct the user to Agent MD > MCP Setup > Connect a Vault. Ask them to choose their client, vault, and access level there. After a configuration change, start a new local session and run step 1 again. Do not claim a live connection until the listing succeeds.
