# try-openrattle-v2 — the day 1 Rattle experiment, distilled

This folder is the finished artifact of the AoC 2026 day 1 / part 1 experiment
in [Rattle](https://github.com/openrattleorg/rattle): the program with its
contracts, the spec it answers to, the proofs, the pipeline driver, and the
documents that explain all of it. **It is deliberately not a repo clone** —
no compiler sources, no caches, no work directories. Everything here is
ours; everything else is fetched, and the instructions below say from where.

The experiment took day 1 from a plain program to a **machine-verified
executable** — a `rattle verdict` whose binary the theorem covers:
memory-safe, and meeting its contract on every input that meets its
`requires`. The five independent paths to the answers (spec evaluation,
shell pipeline, stage0 ELF, unproved release ELF, verified ELF) all agree:
**186276 / 57062816**.

## What's in here

```
aoc/d01/             the crate — drop it into any rattle checkout, or run it
                     from here beside one (see "Two layouts" below)
  src/main.rt        the program + requires/ensures clauses (112 lines)
  specs/Lib.antt     the spec vocabulary the clauses speak (79)
  specs/Lemmas.antt  the lemma toolbox (~30 small lemmas, 231)
  proofs/Invariants.antt   the loops' Σ-formed invariants (74)
  proofs/Lib.antt    one pub answer per proof goal (10 answers, 231)
  check/             an antt project that *evaluates* the spec on real data
  sample.txt input.txt   the puzzle inputs
  prove.sh           the pipeline driver (stage names below)
AGENTS.md             for agents working here — which skill to read first,
                     and the local-deltas TODO
SETUP.md             the clean-slate recipe — start here
TUTORIAL.md          the module rebuilt from scratch, step by step
COMPARING_RATTLE_VS_BEND.md   the same day in bend, twice-checked, compared
```

## What you fetch (SETUP.md has the details)

| piece | for | from |
|---|---|---|
| the release tarball | the compiler binary (built for x86-64 Linux) | the unofficial release its own `README.md` describes; `sha256sum --check` it |
| a `rattle/` checkout | the 42 logic libraries, the std crates' sources, `bazel/hash_library.sh` | `git clone --depth 1 https://github.com/openrattleorg/rattle.git` — the crate pairs with it |
| an `x86-model/` beside it | generating `RattleCallTable` (the first stage) | the same repo's tree; override with `X86_MODEL=` |
| a Colima VM with Rosetta | anywhere the x86-64 ELF runs | `colima start --vz-rosetta`; **check `grep -c avx2 /proc/cpuinfo` inside the container first** — see SETUP.md §3 |
| native `antt` | checking/evaluating `specs/` and `check/` on the Mac | Cargo build; SETUP.md §2 |

## Two layouts

The pipeline needs the rattle sources (it proves the standard library's
theorems too, not just ours), and `prove.sh` finds them either way:

1. **Drop-in (recommended)** — copy the crate into a checkout:
   `cp -R aoc /path/to/rattle/aoc/` — then run `rattle/aoc/d01/prove.sh`.
   This is also the layout the native `antt` checks expect (the
   `antt-project.json` mounts walk up three levels).
2. **Beside** — keep this folder next to a checkout named `rattle/`
   (and `x86-model/`, the release, the caches at the same level), and run
   `aoc/d01/prove.sh` from here. `RATTLE_SRC`, `RATTLE`, `WORK` and
   `X86_MODEL` override every guess.

## The pipeline (what each stage costs on an M2 Pro under Rosetta)

```sh
# from whichever folder holds the checkout (mount it at /repo):
docker run --rm --platform linux/amd64 -v "$PWD:/repo" \
  debian:stable-slim bash /repo/rattle/aoc/d01/prove.sh STAGE
```

| stage | what | cost |
|---|---|---|
| `logic` | regenerate `RattleCallTable`, hash + check the 42 logic libraries | ~25 s, cached |
| `interfaces` | `interface` + `codegen-interface` for the 7 std crates | ~10 s |
| `std-contracts` | `contracts` bottom-up, with each crate's real BUILD facts | ~2 min |
| `app` | `contracts` for the crate — our specs, checked | seconds |
| `trial` | `theorem --trial` — lists every open goal, with the answer skeleton | seconds |
| `theorem` | the crate's full theorem | ~1 min |
| `std-theorems` | the 7 std theorems (`--sliced`, resumable per crate) | ~30 min (core is the beast) |
| `verdict` | link all 8 theorems, compile → the **verified executable** | ~10 min |

Run it end-to-end and then the answer check:

```sh
docker run --rm --platform linux/amd64 -v "$PWD:/repo" debian:stable-slim \
  sh -c 'cd /repo/rattle/aoc/d01 && /repo/.proofs-work/app.verdict sample.txt && \
         /repo/.proofs-work/app.verdict input.txt'
# part 1 answer: 186276
# part 1 answer: 57062816
```

`prove.sh` writes its caches and outputs to `.proofs-work/` beside the
checkout (`WORK=` to move it): contracts, interfaces, theorems (core's is
881 MB), the trial logs, and `app.verdict` itself.

## Status (as exported)

- the theorem: **all 10 goals proved** — the one rule that cost us ~40 trial
  runs: answers in `proofs/` must be `pub` (`TUTORIAL.md` §7).
- the std theorems: **proved** — after completing six
  `net::dns::settings` entries in `library/std/specs/Allows.antt` locally;
  the DNS read chain was *unprovable as speced* upstream. **TODO: re-diff
  that file against upstream before this tree gets reused or PRed** — see
  `AGENTS.md` for the details; the fork is moving fast and will likely fix
  it within days.
- the verdict: **exit 0**, verified executable answers 186276 / 57062816.

## Reading order

1. `SETUP.md` — machine setup, start to finish.
2. `TUTORIAL.md` — the module from scratch: code, spec, contracts, trial,
   invariants, lemmas, answers, verdict. Assumes no bend knowledge.
3. `COMPARING_RATTLE_VS_BEND.md` — what the same day looks like in bend,
   and what each language's checking is worth.
4. `AGENTS.md` — if you're an agent picking this up: which skill to read
   first, and the local-deltas TODO.