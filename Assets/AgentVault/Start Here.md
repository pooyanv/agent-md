# Shared project workspace

Codex and Claude Code use this vault to read and update the same project record. You can open every record in Agent MD.

## Start a project

1. Open **Tools > Agentic Vault**. Use **Create & Connect Both** for a new vault or **Connect Both** for this one.
2. Start a new local agent session in the project folder. Use **Copy Start Message** in Agentic Vault and paste it into the session.
3. Give the agent a goal and ask it to build the [Project brief](Knowledge/Project%20Brief.md) from the project it can inspect. Review the brief and give the agent the first task.

The vault and the project folder can have different locations. For software, open the Git checkout in both clients. The vault contains shared records; each local client needs its own access to the project files, tools, and Git remote.

## Find project records

| Record | Use |
| --- | --- |
| [Project brief](Knowledge/Project%20Brief.md) | Product, project paths, access, requirements, build and test commands |
| [Decisions](Knowledge/Decisions.md) | Choices, reasons, sources, and open questions |
| Tasks | One current record per task with its plan, owner, checks, and next action |
| Handoffs | Dated checkpoints and progress that another agent can resume |
| Deliverables | Final work, results, and supporting files |

## Change agents

Give the next agent the task ID. It reads the brief, the task, the last handoff, the decisions, and the linked evidence. It checks where the work lives before it edits. Use one active owner per task. Agents can work on separate tasks at the same time.

Agents share saved records when they read the vault. Ask the current agent to save a checkpoint before you switch. Use File > Reload from Disk if a clean open page needs to show saved changes.

## Track work in Agent MD

Open Tools > Agents Board and select this vault. Use `Assignment: Status | Owner` in each task. Use Ready, In progress, Ready for handoff, Blocked, Done, or a column you add to the board. Save reports in Handoffs. Use `Labels: Design, Review` and a `## Comments` heading to show labels and comments on the board.
