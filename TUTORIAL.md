# TUTORIAL.md — day 1 of AoC 2026 in Rattle, from scratch

The path from an empty crate to a **verified executable** — the basic code,
then the `requires`/`ensures` contracts, the specs, the loop invariants, the
lemmas, the goal answers, and finally the verdict. This is the route we actually walked, reordered into the
sequence that minimizes pain.

Prerequisites: [SETUP.md](SETUP.md) — a Colima VM with Rosetta and the
prebuilt release beside the checkout. Every container command below
assumes that setup, and the **`prove.sh`** stage names refer to
`rattle/aoc/d01/prove.sh`.

The puzzle ([AoC 2026 day 1][aoc], "Dusty Shed"): container IDs, one per
line. Part 1's answer is the product of the three most common *IDs* — the
IDs themselves, never their counts. The sample (`sample.txt`, 21 lines)
answers **186276**; the real input (`input.txt`) answers **57062816**.

[aoc]: https://adventofcode.com/2026/day/1

## 0. The shape of the crate

Rattle splits a program's *meaning* from its *code*, and the crate layout
is that split:

```
rattle/aoc/d01/
  src/main.rt             the program: Rust-like code + contract clauses
  specs/Lib.antt          the spec vocabulary: AnTT definitions the clauses speak
  specs/Lemmas.antt       lemmas about that vocabulary (the proof toolbox)
  proofs/Invariants.antt  the loops' invariants (what every iteration keeps)
  proofs/Lib.antt         one answer per proof goal
  check/                  an AnTT project that *evaluates* the spec on real data
  prove.sh                the pipeline driver
```

The compiler mounts `specs/` as a module, so a clause names its vocabulary
`specs.occurrences` and so on; `theorem` reads `proofs/`. Both folders are
plain AnTT and check on their own — which is the trick of the whole method:
the *meaning* is executable and checkable before, beside, and after the
program. In Rattle you write three things and check five.

## 1. The code, plain (get it running first)

Write `src/main.rt` as you would any Rust-flavored program, in three
functions along the puzzle's pipeline:

* `parse_ids(text: &str) -> Vec<u32>` — each real line as a number;
* `histogram(ids: &[u32]) -> [u64; IDS]` — one counter per ID that appears;
* `answer(counts: [u64; IDS]) -> u64` — three passes over the counters,
  each picking the ID with the highest count and zeroing it out (the top of
  a sort, without a sort), multiplying the three winners.

```rt
fn parse_ids(text: &str) -> Vec<u32> {
    let mut ids = Vec::new();
    for line in text.lines() {
        if let Ok(id) = line.trim().parse::<u32>() {
            if id < IDS as u32 { ids.push(id); }
        }
    }
    ids
}

fn histogram(ids: &[u32]) -> [u64; IDS] {
    let mut counts = [0; IDS];
    for &id in ids { counts[id as usize] += 1; }
    counts
}
```

No contracts yet. Build it with the release (`build.sh` compiles one file
against the prebuilt standard library) and check the answers before any
mathematics:

```sh
docker run --rm --platform linux/amd64 -v "$PWD:/repo" debian:stable-slim sh -c '
  /repo/.prebuilt-d674e0c42/build.sh /repo/rattle/aoc/d01/src/main.rt \
    /repo/rattle/aoc/d01/d01-run &&
  /repo/rattle/aoc/d01/d01-run /repo/rattle/aoc/d01/sample.txt &&   # 186276
  /repo/rattle/aoc/d01/d01-run /repo/rattle/aoc/d01/input.txt'       # 57062816
```

Three decisions live here that bite *later* if you get them wrong *now*:

* **The trailing newline's empty line is not an ID.** The classic day-1
  trap: a naive line split yields a final empty line, which parses as a
  phantom id 0 and pollutes the histogram. `text.lines()` already refuses
  it; keep it that way, on purpose.
* **`u64` counters, not `u32`.** A bucket counts at most the input's
  length, which a slice's own range bounds below 2^63 — so `counts[i] +
  1` is provably in range. With `u32` counters the same fact is unprovable
  for unbounded input, and the code has to change mid-proof. (We paid this
  one.)
* **Ties go to the lowest ID.** `answer`'s scan takes the *first* position
  of the maximum it meets, which is the lowest. Make the spec say the same
  (step 2) or the answers will disagree for tied inputs.

## 2. The spec (`specs/Lib.antt`) — and *evaluate* it (the `check/` trick)

Now write the mathematics your clauses will speak, in AnTT, as small
recursive definitions — this is what `specs/` is: the *meaning* of each
clause, stated once, in a language both you and the compiler can run:

```antt
-- Every element of a list is below a limit.
all_below : ℕ → List ℕ → Type 0
all_below _ [] = Unit
all_below limit (x ∷ rest) = (x < limit) × all_below limit rest

-- How often a number appears in a list.
occurrences : ℕ → List ℕ → ℕ
occurrences _ [] = zero
occurrences id (x ∷ rest) = cond (eqb x id) 1 0 + occurrences id rest

-- The first position of a list's maximum, ties to the least.
best : List ℕ → ℕ
best [] = zero
best (c ∷ rest) = cond (ltb c (get_or rest (best rest) zero)) (suc (best rest)) zero

-- One position of a list, zeroed out; then walk: pick the best
-- position, zero it, and again, as long as there are passes left.
zero_at : ℕ → List ℕ → List ℕ
zero_at zero (c ∷ rest) = 0 ∷ rest
zero_at (suc i) (c ∷ rest) = c ∷ zero_at i rest

walk : ℕ → List ℕ → ℕ
walk zero _ = 1
walk (suc n) cs = best cs * walk n (zero_at (best cs) cs)

-- The answer: the product of the three best IDs' product.
part1 cs = walk 3 cs
```

Every clause you write in step 3 will speak *this* vocabulary — so before
any contract exists, **check that the vocabulary itself answers the
puzzle**. AnTT is executable (`antt nf` normalizes a term), so the spec is
testable on the real data. That is the `check/` folder's job: the sample's
counters as one chain of `set`s, the input's 500 (id, count) pairs folded
one `set` per pair:

```sh
cd rattle/aoc/d01
antt check specs                    # the vocabulary alone: 7 admitted, 0 rejected
cd check
antt check .                        # the evaluation harness checks
antt nf Antt.antt part1_sample     # → 186276
antt nf Antt.antt part1_input       # → 57062816
```

When the *specification* answers 186276 / 57062816 under its own evaluator,
every later error is guaranteed to be about the *program*, not the math.
This single check saved us a night: our first `best` broke ties the wrong
way, and it was `antt nf` — not the compiler, not the proofs — that caught
it.

## 3. The contracts (`requires` / `ensures`)

Now attach the meaning to the functions. Contracts are clauses on function
signatures, in the AnTT vocabulary:

```rt
fn parse_ids(text: &str) -> Vec<u32>
    ensures { specs.all_below types.IDS result }
{
    ...keep only ids < IDS...
}

fn histogram(ids: &[u32]) -> [u64; IDS]
    requires { specs.all_below types.IDS ids.now }
    ensures { (id : ℕ) → get_or result id 0 ≡ specs.occurrences id ids.now }
{
    ...counts[id as usize] += 1...
}

fn answer(mut counts: [u64; IDS]) -> u64
    ensures { result ≡ specs.part1 counts }
{
    ...three argmax passes...
}
```

The dialect, in one breath:

* `types.IDS` is a constant as *specs* see it (`const IDS: usize = 1024;`
  in the code, `types.IDS` in a clause);
* `ids.now` is the *mathematical value* of a parameter at that point — a
  `&[u32]` **is** a `List ℕ` to a clause, `ids.now` its current value;
* `get_or result id 0` is indexing-with-a-default — how an out-of-range
  read is even *sayable* (the `0` is the default);
* `#[total]` marks a function that always returns; `#[unconfined]` frees
  `main` from the memory-confinement the rest of the program proves;
* `ghost { from native.List use get_or }` imports a math name into a `.rt`
  file without affecting codegen;
* quantifiers are AnTT's: `(id : ℕ) → …` is "for every ID…".

The design lesson, the hard way: **a contract is a claim, not a wish.**
Our first draft *required* `3 ≤ positives ids` of `answer`'s callers (the
puzzle's fine print) and *ensured* nothing of `parse_ids` — the first was
unprovable of arbitrary input, the second threw away the one fact that
discharges everything downstream. The honest shape: `parse_ids` filters to
IDs below `IDS`, so it can *promise* `all_below`; `histogram` needs exactly
that, so it *requires* it; and `answer` needs no fine print at all, because
its no-positive-counter path and the spec's agree (both give 0). Dropping
a false `requires` is a *strengthening*: fewer obligations, same program.

The compiler now checks your program against your meaning — `prove.sh`
**`app`**:

```sh
docker run --rm --platform linux/amd64 -v "$PWD:/repo" debian:stable-slim \
  bash /repo/rattle/aoc/d01/prove.sh app
```

## 4. The trial: what is still unproved

```sh
... prove.sh trial
```

`rattle theorem --trial` prints, per function, every goal the default
tactics leave open — the `given` records (what the goal may use: the
iterator's contract, the `get_elem?` read, range facts, loop state), the
goal predicates, and a paste-able skeleton:

```
error: `histogram` has goals that its tactic doesn't prove
    goal loop-id-preserved, line 66 : histogram.loop-id { ... }
    goal returns, line 69 : ⟦(id : ℕ) → get_or result id 0 ≡ specs.occurrences id ids.now⟧
  ...
  otherwise answer each goal in proofs/, like this:
    pub histogram-returns {𝓁} : histogram-returns-goal {𝓁}
    histogram-returns known = grind_qf
```

Read the listing closely: it *is* the work list. **Count the goals from the
listing, not from your summary of it** — ours said "9" in the notes for two
days while the listing said 10 (the tenth, `answer-loop-counts-init`, is
answered by a one-line witness; it's easy to overlook because its goal text
is long). `trial` exits 0 exactly when every goal is answered.

## 5. The loop invariants (`proofs/Invariants.antt`)

The loop-shaped goals are closed by saying what every iteration *keeps* —
one invariant per loop, a predicate on the loop's record, written where the
theorem reads it:

* `parse_ids` — every ID kept so far is below `IDS` (and `push`'s own
  contract gives `new ≡ old ++ [value]`).
* `histogram` — a **Σ over what is not yet consumed**: `ids` is the
  consumed ones appended to what the iterator still holds, and each counter
  is `occurrences` of its ID among the consumed. Σ-shaped because what
  remains is itself data.
* `answer`'s inner scan (the hard one) — an **ArgMax** invariant: `best` is
  the largest count among the positions walked so far, at its *first*
  position `best_id`, stated as a disjunction ("nothing positive seen yet:
  both are 0 and every count walked is 0" ⊎ "something positive: bounds
  below, at, and above it").
* `answer`'s outer passes — a Σ over `rest`, the passes still to come:
  `walk 3 input ≡ product * walk rest counts`, plus the bound that keeps
  every multiply in range (`product * IDS^rest < 2^64`).

The rule we extracted: **an invariant is something you can check of two
adjacent iterations** — write it before you write its answers, and make it
Σ-formed wherever the loop *consumes* something, because that is the shape
the goal records give you handles for.

## 6. The lemmas (`specs/Lemmas.antt`)

Tactics (`auto`, `grind`, `omega`) know arithmetic and your spec's
*definitions* (through `unfolding` lines) — but everything structural you
state yourself, as small lemmas beside the vocabulary. The families that
paid:

* list plumbing: `append-assoc`, `append-nil`, `length-append`,
  `get_or-appended`, `get_or-replicate`;
* counting: `occurrences-push`, `occurrences-append`,
  `occurrences-le-length`;
* indexing: `get_or-at` (a `get_elem?` read *is* that value), `get_or-set`
  (a set changes its own cell and no other), `zero_at-set` (`zero_at` is a
  set to 0), `get_elem?-bound`;
* the one hard one: `best-is-argmax` — `best` *picks the argmax* — the
  bridge from the scan's invariant to `specs.best` at the scan's exit.

Most are 2–6 lines with an `unfolding` line and `grind`/`omega` in the
clauses; all of them check standalone (`antt check specs`).

## 7. The answers (`proofs/Lib.antt`)

One answer per goal, named `FUNCTION-GOAL`:

```antt
pub histogram-returns {𝓁} : histogram-returns-goal {𝓁}
histogram-returns known = ...
```

**The rule that cost us ~40 runs: the signature line must say `pub`.** Only
`pub` definitions of `proofs/` register as answers (`Answers::new` reads
`file.public_functions()` in
`compiler/proving/prover/src/generated/answers.rt`). Without it, the
answer still typechecks as a library definition — its own errors print,
with real line numbers — but it is never *cited*, and the goal falls back
to a generated tactic call whose failure is swallowed into the same listing
you're already reading. The listing's skeleton shows the `pub`; take it
literally.

The whole toolbox, as used:

* `grind (h, lemma inst args, …)` — closes the goal from the facts listed.
  **Spell out lemma instances at their λ-bound arguments**
  (`way.3 j h`), it does not synthesize them from bare names. On failure it
  prints the counterexample's model — read it, it names the missing fact.
* `unfolding NAME…` — one line under the signature, letting tactics see
  *inside* spec definitions (without it, `specs.best` is an atom).
* `elim scrutinee [ inl x ↦ … | inr y ↦ … ]` — case analysis on a ⊎,
  including nested inside Σ records.
* explicit Σ answers: where the goal is an ∃ (`(rest : ℕ) × …`), the answer
  *is the witness* — `answer-loop-counts-init known = (3, (…))`.
* `grind_qf` / `omega` for the arithmetic leaves.

Then it's the loop: edit answers → `prove.sh trial` → read the errors (they
name file:line and the counterexample) → repeat. We took ~46 runs from
all-holes to exit 0; the failure messages were the manual.

## 8. Theorem, verdict, run

```sh
... prove.sh trial      # exit 0: every goal answered
... prove.sh theorem    # the real check: writes .proofs-work/app.theorem
... prove.sh std-theorems   # the 7 std crates' theorems (resumable; slow)
... prove.sh verdict        # links all 8 theorems → the verified ELF
```

`theorem --trial` and `theorem` are the same check; exit 0 on the trial
means the full theorem passes. No `typing` steps are needed — a verdict
type-checks its own slices of the sliced std crates (`rattle --help`,
`typing`). The verdict is the only step that writes an executable, and the
executable it writes is what the theorem covers:

```sh
docker run --rm --platform linux/amd64 -v "$PWD:/repo" debian:stable-slim sh -c '
  cd /repo/rattle/aoc/d01 &&
  /repo/.proofs-work/app.verdict sample.txt &&   # part 1 answer: 186276
  /repo/.proofs-work/app.verdict input.txt'      # part 1 answer: 57062816
```

Two answers, from a binary that is *the theorem's subject* — memory-safe
and contract-meeting for every input that meets its `requires`, not for
the inputs we happened to try.

## 9. What we would tell past-us

1. **`pub` on every answer.** (Step 7; its own bullet, it cost 40 runs.)
2. **`×` is flat n-ary** — `A × B × C` projects `.0/.1/.2`; parenthesized
   `A × (B × C)` nests. Read the type's parentheses before writing `.1.1`.
3. **`grind` needs instances spelled out** — a listed ∀-hypothesis is
   used at the goal's bound variables, but a *lemma* needs its arguments
   given: `grind (get_or-set j x v cs hx)`, not `grind (get_or-set)`.
4. **`unfolding` lines** are how tactics see inside spec definitions; put
   them under signatures.
5. **Evaluate the spec first** (`antt nf`, step 2). A spec bug found there
   costs minutes; found in step 7, a night.
6. **Types are part of the proof**: `u64` counters, `[u64; IDS]`. `u32`
   made `+ 1` unprovable.
7. **A false `requires` is not caution, it's a debt** — drop it, or
   discharge it upstream with an `ensures` (the `parse_ids` filter →
   `all_below` move).
8. **Count your goals from the listing**, not from memory.
9. **Unused imports are harmless; missing ones are the commonest error** —
   paste the whole import block into every new file.
10. **The failure messages are the manual.** The trial prints the goal, the
    counterexample's model, and often the exact line to paste. We never
    needed documentation beyond `rattle --help` and the errors themselves —
    what we needed was the patience to read them.

## Where the pieces live

| file | role |
|---|---|
| `rattle/aoc/d01/src/main.rt` | the program + contracts (112 lines) |
| `rattle/aoc/d01/specs/Lib.antt` | the spec vocabulary (79) |
| `rattle/aoc/d01/specs/Lemmas.antt` | the lemma toolbox (231) |
| `rattle/aoc/d01/proofs/Invariants.antt` | the three loops' invariants (74) |
| `rattle/aoc/d01/proofs/Lib.antt` | the 10 answers (231) |
| `rattle/aoc/d01/check/` | the `antt nf` evaluation harness |
| `rattle/aoc/d01/prove.sh` | the pipeline driver (`logic` … `verdict`) |
| `.proofs-work/` | caches, interfaces, contracts, theorems, trial logs |

(How this same day went in another language, and what each side of that
cost and bought, is `COMPARING_RATTLE_VS_BEND.md`.)