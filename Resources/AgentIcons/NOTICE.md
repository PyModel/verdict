# Agent icons

The coding agents' own marks, shown in the dashboard's Connect an Agent list. Each name belongs to its owner; these files only identify the agent.

| Files | Source | License | Changes |
|---|---|---|---|
| every `.svg` here | `<name>.svg` or `<name>-color.svg` from [lobe-icons](https://github.com/lobehub/lobe-icons), npm `@lobehub/icons-static-svg` 1.102.0: `claudecode-color`, `claude-color`, `codex-color`, `opencode`, `pi`, `cursor`, `geminicli-color`, `windsurf`, `cline`, `kiro-color`, `githubcopilot`, `goose`, `amp-color`, `qwen-color`, `roocode`, `kilocode`, `trae-color`, `junie-color`, `antigravity-color`, `devin-color`, `kimi-color`, `grok`, `codebuddy-color`, `zencoder-color`, `openai` | MIT, © LobeHub | Renamed to the agent (`claude-code`, `gemini`, `copilot`, `roo-code`, `kilo-code`); `width`/`height` set to 24 in place of `1em`; inline style removed; `currentColor` set to black, and to white in `-dark` |

The `-dark` files are drawn in Dark Mode; the others suit both. `CodingAgent` in `VerdictDomain` lists which file each agent uses.
