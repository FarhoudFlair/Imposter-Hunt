# AGENTS.md

Short entry point for work on the Find The Imposter (Imposter Hunt) SwiftUI iOS game.

## Start here
1. Run `git status --short --branch` and preserve unrelated work.
2. Read the relevant sections of `CLAUDE.md`.
3. For game logic, state, persistence, or animations, also consult `../../memory-bank/find-the-imposter/technical-patterns.md`.
4. Make the smallest focused change. Verify with Xcode build + relevant tests.

## Key references
- `CLAUDE.md` — architecture, reactivity pattern, services, game flow, models, components.
- `README.md` — build commands.
- `~/.omp/agent/config.yml` — centralized Grok-first model routing and explicit GPT escalation roles.

## Model & Tool Delegation
Oh My Pi model routing is centralized in `~/.omp/agent/config.yml`. New sessions and bundled agents use Grok by default; GPT-5.6 roles require explicit selection. Use a GPT escalation only when shared game state, persistence, release behavior, or a difficult integration warrants ChatGPT usage. Record the selected model and run the owning build or test commands.

## Non-negotiable rules
- Preserve the existing SwiftUI + MVVM + in-memory + UserDefaults reactivity pattern.
- Do not break game flow (Home → Player Setup → Settings → Role Reveal → Play → End Game).
- Touching `GameViewModel`, `GameSettings`, hint modes, or persistence has higher consequence.
- Use only the documented build and audio conversion commands.

## Minimum verification
- Xcode build for the scheme.
- Run unit tests where the change affects `GameViewModel`, services, or models.
- For UI/behavior changes, at minimum build + manual flow check in simulator.

See global `~/.codex/AGENTS.md` for Codex internals. Oh My Pi routing is owned by `~/.omp/agent/config.yml`.
