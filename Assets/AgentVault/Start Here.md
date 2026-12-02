# Agent Vault

This vault keeps task status, knowledge, and results in Markdown. Connect each agent to this same folder with Agent MD. Open Tools > Agentic Vault to install or copy the vault skill.

| Folder | Contents |
| --- | --- |
| Knowledge | Reusable facts, decisions, and sources |
| Tasks | One current record per task |
| Handoffs | Saved progress and next actions |
| Deliverables | Final work and supporting files |

## Share work

Give the first agent a task and ask it to use the Agent Vault skill. Tell the next agent to resume the same task ID. Agents can work on different tasks at the same time. A task has one active owner.

The vault stores saved work. Each session reads the latest files when it resumes. In Agent MD, use File > Reload from Disk if a file is already open and an agent updated it.

## Project Board

Open Tools > Agents Board in Agent MD to see task status and recent reports. Each vault is one project on the board. Give each task a unique ID and keep its `Assignment: Status | Owner` line current. Use `Ready`, `In progress`, `Ready for handoff`, `Blocked`, or `Done`.

Save progress reports as Markdown in `Handoffs/`. Include the task ID in the title, record checks and blockers, and add the next action. The board lists reports with the most recently updated first.

Add custom columns in Agents Board. Their names are saved in `Board Columns.md`. Use those names in task assignments. Store tags in a `Labels: Design, Review` line and task comments as bullets under `## Comments`.
