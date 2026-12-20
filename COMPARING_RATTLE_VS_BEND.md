# COMPARING_RATTLE_VS_BEND.md — Rattle vs bend, one day in each

The same puzzle exists twice: [the bend original](https://github.com/JosePedroDias/aoc-bend-2026/tree/main/d01)
solves it in **bend** (both parts), `aoc/d01/` here ports part 1 to
**Rattle**. Both are small, finished, and *checked* — but what "checked"
means is different animals, and this file is the honest ledger of both
sides of that. It assumes knowledge of neither language.

The puzzle ([AoC 2026 day 1][aoc], "Dusty Shed"): container IDs, one per
line; part 1's answer is the product of the three most common *IDs* —
the IDs themselves, never their counts. Sample answers 186276; the real
input 57062816.

[aoc]: https://adventofcode.com/2026/day/1

## The two programs

| | bend ([`run.bend`][bend-run]) | Rattle (`aoc/d01/src/main.rt`) |
|---|---|---|
| coverage | both parts, 157 lines | part 1, 112 lines |
| shape | functional recursion, pattern matching | Rust-like: types, borrows, iterators |
| data | immutable `List<&2, U32>`, `Array<U32>` rebuilt per step | `Vec<u32>`, `[u64; 1024]` updated in place |
| control flow | `match` is the only branch | `if`, `for`, ranges |
| iteration | recursion, with explicit `fuel: Nat` where it walks an array | plain loops; the compiler tracks the bounds |
| the top-3 | `List.sort` by count, take ends | three argmax passes, no sort |
| types | inferred; annotations are rare and light | the backbone of everything else |

## Writing the code

**bend** is faster to a running program of this shape. Its whole vocabulary
is recursion plus `match` plus a small library (`List.filter`, `List.sort`,
`List.take`), and the interpreter answers in ~0.1 s. The frictions are its
own: every branch is a `match` (even negation is a written-out function),
accumulators collect back-to-front (and want `List.reverse`), and one
definition takes an explicit `fuel: Nat` (`1024n`) that fails *silently* if
you guess low — the caller keeps counting into nothing.

**Rattle** is writing Rust: types, `&` vs `&mut`, iterator vs index, integer
widths. Slower to a running binary, but two things it buys back along the
way: the compiler *checks* the code while you write it (borrowing, bounds,
ownership), and the types become the substrate that the contracts later
stand on (`types.IDS`, `ids.now`, the `usize` of an index). The one type
decision that bit later: **`u64` counters, not `u32`** — a bucket counts at
most the input's length, which the slice's own range bounds below 2^63, so
every `+= 1` is provable; with `u32` counters the same goal is unprovable
for unbounded input, and the code had to change mid-proof.

## Verifying

The two languages are not on the same axis here.

**bend: concrete laws, proved by normalization.** [`LAWS.bend`][bend-laws] states five
falsifiable claims, each a closed equation on named inputs — the trailing
newline is not an id; the histogram counts every id; tallies keep only what
appears; the sort puts least-common first; the sample answers are
`(186276, 193050)`. [`PROOF.bend`][bend-proof] proves each with `{==}`: both sides are
computations with no free variables, they normalize to the same term, and
reflexivity closes it. `bend d01/PROOF.bend` is the day's gate; run it when
the day changes.

This is verification of great **simplicity**: a law is one line, a proof is
one token, and there is no tactic language because normalization *is* the
tactic. Its power is exactly what it looks like: it proves statements about
**the inputs it names** and nothing else. It will catch a regression (change
the sort, the law fails) but it cannot say *anything* about inputs it doesn't
name — no "for every input", no range claims, no memory claims.

**Rattle: universal contracts, machine-checked, down to the executable.**
`requires`/`ensures` clauses speak AnTT predicates with quantifiers —
`(id : ℕ) → get_or result id 0 ≡ occurrences id ids.now` — over arbitrary
callers. `rattle theorem --trial` names every goal the default tactics
leave; the answers fill them (inductive lemmas, loop invariants, tactics);
`rattle theorem` checks the whole crate; `rattle verdict` links the
theorems, type-checks its slices, compiles, and writes the executable that
the theorem covers. The end state is not "the tests pass" but: **this
binary is memory-safe and meets its contract on every input that meets its
`requires`.**

The cost is real, and we paid it: part 1 in bend is 157 lines of program and
92 lines of law+proof, answered in under a second. Part 1 in Rattle is 112
lines of program plus **~615 lines** of spec, lemmas, invariants and answers
(`specs/` 310, `proofs/` 305), and the proof loop ran ~46 trial iterations
across two evenings. Most of that cost was one function: the three-pass
argmax over an in-place array, whose invariant (`best`/`best_id` tracking
the running maximum) is exactly the shape bend avoids by sorting a list
instead.

## The honest scoreboard

| | bend d01 | Rattle d01/p1 |
|---|---|---|
| program | 157 lines, both parts | 112 lines, part 1 |
| verification artifacts | 92 lines (5 laws + 5 reflexivities) | 615 lines (4 files) |
| what's established | 5 concrete equalities | every clause, for all callers |
| memory safety | not a claim it can make | proved, in the verdict |
| gate cost | `bend PROOF.bend`, < 1 s | ~46 trial runs, then theorem + verdict (hours) |
| payoff | regressions in the laws are caught | **the executable itself is the theorem's subject** |

## When to reach for which

The trade in one line: **bend's proofs are free but about examples;
Rattle's proofs are expensive but about every caller** — and they end in
the executable itself.

For exploration, one-off pipelines, and puzzles whose inputs you control:
bend's loop (write recursion, state laws, run the gate) is hard to beat,
and the laws are worth writing even alone — they caught the classic
trailing-newline phantom id on day 1 exactly as advertised.

For a program whose *users* supply the inputs, or whose failure costs more
than the proving: Rattle's pipeline is the one that scales in meaning. The
`requires`/`ensures` dialect is learned in an afternoon; the proof loop is
deep (SKILL.md, the trial's own error messages, and
[TUTORIAL.md](TUTORIAL.md) for this day) — but nothing else here lets you
say "for every caller, and here is the binary that backs it".

Both matter to us for the same reason: day 1 in bend took an evening;
day 1 in Rattle took two — and taught us a proof assistant on the way.
The from-scratch walkthrough of the Rattle side is `TUTORIAL.md`.
[bend-run]: https://github.com/JosePedroDias/aoc-bend-2026/blob/main/d01/run.bend
[bend-laws]: https://github.com/JosePedroDias/aoc-bend-2026/blob/main/d01/LAWS.bend
[bend-proof]: https://github.com/JosePedroDias/aoc-bend-2026/blob/main/d01/PROOF.bend
