# AGENTS.md — for agents working in this folder

`try-openrattle-v2` is the distilled export of the AoC 2026 day 1 / part 1
experiment — the crate, the pipeline driver, and the documents that explain
them. It is **not** the project repository, and it is not where the language
lives.

The project is [openrattleorg/rattle](https://github.com/openrattleorg/rattle):
a Rust-like language whose contracts and proofs are written in **AnTT**, a
proof assistant. Neither is Rust, Lean or Agda.

## Read before writing

| To write | Read |
|---|---|
| Rattle code, contracts or proofs (`aoc/d01/src/main.rt`, `specs/`, `proofs/`) | [`skills/rattle/SKILL.md`](https://github.com/openrattleorg/rattle/blob/main/skills/rattle/SKILL.md) — the proof-loop conventions |
| AnTT definitions or proofs (any `.antt`) | [`skills/antt/SKILL.md`](https://github.com/openrattleorg/rattle/blob/main/skills/antt/SKILL.md) |

Both skills live in the repo's own tree (`skills/` beside `rattle/`), so read
them from the checkout this folder pairs with — they'll be current however
fast the fork moves.

## Working here

* `aoc/d01/prove.sh` drives the whole proving pipeline:
  `logic → interfaces → std-contracts → app → trial → theorem →
  std-theorems → verdict`. The trial exits 0 exactly when every goal is
  answered; the verdict writes the executable its theorem covers.
  `README.md` has the two layouts, the stage costs, and the env overrides
  (`RATTLE_SRC`, `RATTLE`, `WORK`, `X86_MODEL`).
* The proof answers live in `aoc/d01/proofs/Lib.antt` — one `pub` answer per
  goal the trial mints (**`pub`, or it is not an answer**: `TUTORIAL.md` §7) —
  beside the Σ-formed loop invariants in `proofs/Invariants.antt` and the
  lemma toolbox in `specs/Lemmas.antt`. `TUTORIAL.md` walks all of it from
  scratch, and its §9 collects the landmines that cost us time.
* The answers must survive every change: **186276** (`sample.txt`) and
  **57062816** (`input.txt`) — five independent paths agreed, and the
  verdict's executable is the path that *must*.

## Local deltas on a fast-moving fork (TODO)

The paired checkout's `rattle/library/std/specs/Allows.antt` carries six
locally added entries (`net::dns::settings::index_of_name` and its callers
up the chain): upstream's table omitted them, so the DNS read chain's
effects goal was *false as speced* and std's theorem could not pass. We
completed the table to match the code's real calls — the table's own
convention, compare `net::lookup::read_hosts` — which is completing a
spec, not weakening a check. **Re-diff that file against upstream before
reusing this tree or opening a PR**; the fork moves fast and will likely
fix it within days.

Context for the re-diff: the six entries were added against the fork at
`main@5b563d074` (the PR #483 merge, 2026-12-20), with the release binary
at `d674e0c42`. If upstream has since completed the `net::dns::settings`
chain, drop our entries in favor of theirs; if not, they are
`calls_named [ "close", "fstat", "openat", "read" ]` for
`index_of_name`, `interface_index`, `server`, and
`impl-Resolver::add_server/read_line/parse`, listed beside
`impl-Resolver::of_system`'s. `README.md`'s pipeline stages re-verify
end-to-end (`std-theorems` is resumable — delete `std.theorem` to redo
that crate alone — then `verdict`, then the answer check).

## Contributing there

The fork's own `AGENTS.md` and `CONTRIBUTING.md`, in the repo root, govern:
mistakes are fine, nobody is banned for an honest one, PRs get a decision
within 24 hours — and **never weaken a check to make it pass**. If a goal is
false, fix the code or the spec honestly, as above. Say which model helped
in the PR template.