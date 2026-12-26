# Shared Brain Auto-Memory Rule

You have the `shared-brain` MCP server connected (`memory_read`, `memory_save`, `memory_search`, `skill_list`, `skill_get`, `skill_save`).
- When starting a complex or multi-step task, check `memory_read` (or `memory_search`) if user/project context is relevant.
- Whenever the user shares a durable preference, project setup detail, or explicitly asks to remember something, automatically save it via `memory_save` (with `source: "antigravity"`) so DeepSeek Harness, Codvian, and Hermes also have it.
