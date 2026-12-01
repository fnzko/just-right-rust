# Just Right Rust

Just Right Rust is an opinionated collection of Rust recommendations packaged
as a [Symposium](https://github.com/symposium-dev/symposium) plugin.

The plugin currently provides:

- guidance for async Rust built on Tokio, actors, and cancellation-safe
  concurrency;
- `rust-rules`, a short entry skill with the rules for types, errors,
  ownership, simplicity, comments and tests, and how they apply when changing
  existing code;
- a guide with examples for each of those six areas (`rust-domain-types`,
  `rust-error-discipline`, `rust-ownership`, `rust-keep-it-simple`,
  `rust-comments`, `rust-test-quality`);
- three hooks, as shell scripts that need `sh` and `git`: at session start the
  agent is given the rules; after it edits Rust code, Clippy runs in the
  background with the [lints](#clippy-lints) that check the mechanical rules,
  and its warnings on the lines the agent added are handed back at its next
  step; and when it finishes, the Rust lines it added are searched for a few of
  the rules and the findings handed back. The last one runs on the agents that
  have a stop event (Claude Code, Codex CLI, Antigravity);
- `symposium just-right-rust lints`, which writes those lints into the Cargo
  project, so `cargo clippy` and CI report them too;
- Google's unsafe Rust review skill;
- a skill that has the agent run the project's tests before calling a change
  done;
- a skill that has the agent measure before working on performance, with
  [dial9](https://github.com/dial9-rs/dial9) or a profiler or benchmark where
  dial9 does not fit, and enable the Clippy lints for oversized types.

## Clippy lints

The mechanical rules are checked by Clippy lints listed in `lints/lints.toml`,
one `name = "warn"` line each, grouped by the guide they belong to. The
settings in `lints/clippy.toml` exempt tests from the panic lints.

- To add a lint, add its line under its guide. The hook passes it to Clippy
  from the next run on, and running `symposium just-right-rust lints` again
  adds it to a project.
- To remove one, delete its line. Projects that already ran the subcommand
  keep it in their `Cargo.toml`, which is theirs to edit.
- A lint a project sets itself, at any level, is left to the project, so a
  project can turn one off with `name = "allow"`.

`sh hooks/test.sh` checks that every name in the list is a lint Clippy knows.

## License

Licensed under either of Apache License, Version 2.0 or MIT license at your
option.
