---
name: agent-md-handoff
description: Resume a task, save a handoff, or record a review in an Agent MD Agent Vault. Use when the user gives a shared vault task ID or asks another agent to continue work.
---

# Share work through Agent Vault

Select the requested vault connection. If several match, ask which one to use. Read `Start Here.md`, the task in `Tasks/`, its latest handoff, and linked work. Follow the vault templates and keep credentials and private reasoning out of records.

- **Resume.** Read the acceptance criteria and reported checks. If taking ownership, claim a ready task with a revision-checked edit before doing the work. If another agent owns it, report the status and wait for an explicit reassignment. For a read-only review, leave ownership intact.
- **Save a handoff.** Create a uniquely named file under `Handoffs/` using the handoff template. Record the task ID, changed files, checks and results, blockers, and the next concrete action. Preserve older handoffs. Reread the task and, if you own it, use its current revision to link the new handoff and release the assignment.
- **Review.** Compare the work against the original requirements and verify the checks you can run. When asked to save findings, link the review to the task. Record findings, evidence, and checks left open.

Report the task ID and vault-relative paths. Switching clients requires a local session with access to the same vault.
