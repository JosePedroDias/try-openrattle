# SETUP.md — Rattle on an Apple Silicon Mac, from a clean slate

The short path to what we ended up using on the M2 Pro, with the AoC day 1
example as the vehicle. Written 2026-12-20 after getting everything working.
The teaching walkthrough of the day-1 module — code, contracts, specs,
invariants, lemmas, answers, verdict — is `TUTORIAL.md`; how the same day
went in bend (and what each language's checking is worth) is
`COMPARING_RATTLE_VS_BEND.md`.

## What you end up with

| piece | what it's for | where it comes from |
|---|---|---|
| **antt** (native binary) | checks the spec/proof language (`specs/`, `check/`), and *evaluates* it (`antt nf`) | **the repo** — Cargo build |
| **rattle** (x86-64 ELF, 112 MB) | compiles and runs `.rt` programs (`--unproved`), sub-second builds | **the release** — no build needed |
| a Colima VM with **Rosetta** | anywhere the x86-64 ELF has to run | 5-minute setup |
| `rattle/aoc/d01/` | the example: `src/main.rt` (contracts), `specs/` (spec), `check/` (data), `proofs/` (skeleton) | **the repo, branch `aoc`** |

## Do you clone the repo or just download the release?

**Both — but for different halves.**

- The **release alone** compiles and runs Rattle programs. If all you want is
  write → compile → run, you never need the repo.
- The **repo** is where everything else lives: AnTT (`antt/`), the AnTT
  library your specs import (`antt/lib`), the language skills and docs
  (`skills/`, `rattle/docs/GUIDE.md`), the from-source fallback (`stage0`),
  and — for us — the day 1 example itself (on local branch **`aoc`**; carry
  the repo folder with you to a new machine, or push that branch first).

## 0. One-time prerequisites (homebrew)

```sh
brew install colima docker
# and a rustup if you don't have one: https://rustup.rs
# (Xcode command line tools for git: xcode-select --install)
```

## 1. The repo and the release

```sh
git clone --depth 1 https://github.com/openrattleorg/rattle.git try-openrattle
cd try-openrattle
git checkout aoc                       # the example (if you carried it over)

# the prebuilt compiler (kept untracked inside the repo):
curl -L -o rattle-d674e0c42-x86_64-linux.tar.gz \
  https://github.com/AlxcBTW/rattle/releases/download/compiler-d674e0c42/rattle-d674e0c42-x86_64-linux.tar.gz
echo "63875f22c372e3ee314300d35623800f20e9d7a3e5f56a4b7c4fbab28474e769  rattle-d674e0c42-x86_64-linux.tar.gz" | shasum -a 256 --check
tar xzf rattle-d674e0c42-x86_64-linux.tar.gz
mv rattle-d674e0c42-x86_64-linux .prebuilt-d674e0c42
```

The release is an **unofficial** build (see its README for the trust chain —
good enough for a disposable playground container, not for trusting a
verdict). It is one day behind the repo's `main`.

## 2. AnTT, natively (the spec/proof half)

```sh
cd antt
cargo build --release -p antt -p antt-core        # ~10 min; rustup fetches the pinned nightly
target/release/antt check lib                      # sanity: "85 module(s), 2178 declaration(s) admitted, 0 not"
cd ..
```

Nothing about this needs Linux or containers: the checker that the
compiler would use to check your proofs runs at full speed on the Mac.

## 3. The VM: Colima with Rosetta (the x86-64 half)

The compiler ELF needs x86-64 **with AVX2**. The one trap on a Mac: a
default Colima VM does **not** enable Rosetta, and amd64 containers then run
under QEMU, which has no AVX2 — you get garbled output and segfaults
(tonight's debugging, in one line). So:

```sh
colima start --vz-rosetta          # aarch64 + vz are the defaults; this adds Rosetta
# (existing VM: colima stop && colima start --vz-rosetta)

# the check that saves you an hour — must be nonzero:
docker run --rm --platform linux/amd64 debian:stable-slim grep -c avx2 /proc/cpuinfo
```

Image: `debian:stable-slim` — nothing else needed, nothing is fetched
from the network during a build, the compiler is a static binary.

## 4. Compile and run the example (the prebuilt loop)

From the repo root:

```sh
docker run --rm --platform linux/amd64 \
  -v "$PWD/.prebuilt-d674e0c42:/prebuilt" \
  -v "$PWD/rattle/aoc/d01:/d01" \
  debian:stable-slim bash -c '
    cd /prebuilt && ./build.sh /d01/src/main.rt /d01/d01 &&
    cd /d01 &&
    ./d01 sample.txt &&
    ./d01 input.txt'
```

Expected — the answers the puzzle worked example and our shell pipeline
predict:

```
note: this build checks no proof, so no theorem covers it
part 1 answer: 186276
part 1 answer: 57062816
```

`build.sh` compiles **one file** against the release's precompiled std and
runs `rattle build --unproved`: the real compiler's front end and backends,
**no proofs checked** (nothing here verifies the contracts). Edit
`src/main.rt`, run it again: sub-second builds, so this is the loop.

## 5. Verify the spec natively (the AnTT half)

The contracts in `src/main.rt` name definitions from `specs/Lib.antt` —
plain AnTT against the repo's `antt/lib`, no compiler involved:

```sh
ANTT=$PWD/antt/target/release/antt

(cd rattle/aoc/d01/specs && "$ANTT" check .)          # → 7 declaration(s) admitted, 0 not
(cd rattle/aoc/d01/check  && "$ANTT" check .)        # → 5 declaration(s) admitted, 0 not
(cd rattle/aoc/d01/check  && "$ANTT" check --no-cache .)   # same, rechecking everything afresh

# the checker evaluates the spec on the puzzle data:
(cd rattle/aoc/d01/check && "$ANTT" nf Antt.antt part1_sample)   # → 186276
(cd rattle/aoc/d01/check && "$ANTT" nf Antt.antt part1_input)    # → 57062816
```

So the *specification* is machine-checked and machine-evaluated on the real
input before the compiled program ever runs — and all four paths agree. Checking that the *program* implements the
spec — `contracts` + `theorem` — is §6, the release's own proving pipeline.

## The one-page cheat sheet

```sh
# compile + run (container):
docker run --rm --platform linux/amd64 -v "$PWD/.prebuilt-d674e0c42:/prebuilt" \
  -v "$PWD/rattle/aoc/d01:/d01" debian:stable-slim \
  bash -c 'cd /prebuilt && ./build.sh /d01/src/main.rt /d01/d01 && cd /d01 && ./d01 sample.txt'
# spec check + evaluate (native):
(cd rattle/aoc/d01/specs && ../../../antt/target/release/antt check .)
(cd rattle/aoc/d01/check  && ../../../antt/target/release/antt nf Antt.antt part1_input)
```

## Optional: the from-source fallback (stage0)

Only if you want a binary built from the exact sources you have (no
release, or no trust in one). Slow (~25 min per program on the M2 Pro —
AnTT interprets the reference compiler) and still `--unproved`:

```sh
brew install coreutils findutils gawk gnu-sed grep          # GNU tools; why each, in §"gotchas" below
mkdir -p .gnu-shim && ln -sf /opt/homebrew/bin/gawk .gnu-shim/awk
cd rattle
cat > crates-aoc-d01 <<'END'
core library/core/src/lib.rt
os library/os/src/lib.rt
access library/access/src/lib.rt os
heap library/heap/src/lib.rt os
global library/global/src/lib.rt
alloc library/alloc/src/lib.rt global
std library/std/src/lib.rt os access heap global alloc
app aoc/d01/src/main.rt std
END
export PATH="$PWD/../.gnu-shim:/opt/homebrew/opt/gawk/bin:/opt/homebrew/opt/grep/libexec/gnubin:/opt/homebrew/opt/coreutils/libexec/gnubin:/opt/homebrew/opt/findutils/libexec/gnubin:/opt/homebrew/opt/gnu-sed/libexec/gnubin:$PATH"
export ANTT=$PWD/../antt/target/release/antt JOBS=4 WORK=$PWD/../.stage0-work
sed -i '1s|^#!/bin/bash$|#!/usr/bin/env bash|' $(grep -rl '^#!/bin/bash' bootstrap reference)   # macOS bash is 3.2
bash reference/stage0/stage0.sh --unproved crates-aoc-d01 ./d01
```

Gotchas that cost us time tonight, all §7 of the learnings file: macOS
`/bin/bash` is 3.2 (the shebang fix above), BSD `grep -R` skips symlinks
(quietly breaks `bootstrap/mounts/generate.sh` — use GNU grep first in PATH),
and `WORK` must be wiped whenever the source changes.

## 6. Prove the program: the release's own pipeline (no Bazel)

The surprise of the night: **the release binary has the entire proving pipeline
built in** — `rattle --help` lists the steps `logic`, `contracts ROOT`,
`theorem ROOT`, `typing THEOREM`, `verdict THEOREM...`. Bazel was only ever
orchestration around them. `rattle/aoc/d01/prove.sh` (committed beside the
crate; the caches still land in `.proofs-work/`) drives them for the example:

```sh
# container mounts: the workspace at /repo (the release is found beside it)
docker run --rm --platform linux/amd64 \
  -v "$PWD:/repo" \
  debian:stable-slim bash /repo/rattle/aoc/d01/prove.sh [STAGE]
```

What it does, and what each stage costs under Rosetta on the M2 Pro:

| stage | what | result |
|---|---|---|
| `logic` | regenerate `RattleCallTable` from `x86-model/`, hash the 42 logic libraries with the repo's own `bazel/hash_library.sh`, `rattle logic` → cache | ~25 s, cached across runs |
| `interfaces` | `rattle interface` + `codegen-interface` for the 7 std crates, bottom-up (each gets its deps' `.rti`/`.rtc` — every crate implicitly uses `core`) | ~10 s |
| `std-contracts` | `rattle contracts` for core→std, bottom-up (`--max-type-depth` and `--library-crates` per crate from the BUILD facts) | ~2 min |
| `app` | `rattle contracts aoc/d01/src/main.rt` — **our specs/Lib.antt checked by the real compiler** | seconds |
| `trial` | `rattle theorem --trial` — **names every open proof goal, with the facts each may use and the text to paste** | seconds |
| `theorem` | `rattle theorem` full — checks `proofs/` and writes `app.theorem` | ~1 min |

`trial` on our day 1 (2026-12-20, `trial-*.txt` in the same folder) mints **10**
goals (count them from the listing, not from the summary you keep in your
head): 7 that need loop invariants (`proofs/Invariants.antt`) and lemmas —
`histogram`: index bound + the occurrences-per-bucket invariant;
`answer`: the argmax invariant, the u64 overflow bound, the
three-passes-≡-`walk` induction, **and `loop-counts-init`, whose answer is
just the Σ-witness `(3, …)`** — plus `parse_ids`'s one. Two in `main` were
false as written (its calls' `requires` about the *input's shape* can't be
proved of arbitrary input); the compiler's own advice is "fix the code, its
contract or an invariant".

**The one rule that cost us ~40 trial runs: every answer's signature line
must say `pub`** (`pub NAME {𝓁} : NAME-goal {𝓁}`). Only `pub` definitions of
`proofs/` register as answers (`Answers::new` reads `file.public_functions()`
in `compiler/proving/prover/src/generated/answers.rt`); without `pub` the
goal falls back to a generated tactic call whose failure is swallowed into
the `` `NAME` has goals that its tactic doesn't prove `` listing — with its
reason text hidden unless it contains "does not follow". The listing's own
skeleton shows the `pub`; read it literally. `trial` exits 0 exactly when
every goal is answered.

## The verdict (the last mile, no typing steps needed)

`typing THEOREM` is folded into the verdict itself (`` rattle --help ``:
"a library isn't proved without this, though a verdict does it if it is
missing"), so after `theorem` the pipeline is just:

1. `prove.sh std-theorems` — the 7 std theorems, bottom-up, each `--sliced`
   with its `BUILD.bazel` facts (`--max-type-depth` from `needs_type_depth`,
   `--unproved-module` per its `unproved` list), direct deps'
   `--interface`/`--codegen-interface`, `--contracts` of direct deps *plus
   its own*, and its `proofs/` as `--antt`. Resumable: a crate with an
   existing `NAME.theorem` is skipped.
2. `prove.sh verdict` — `rattle verdict` over
   `{core,os,access,heap,global,alloc,std,app}.theorem` (dependencies first):
   links the theorems, type-checks its own slices, compiles, and writes the
   **verified executable** `NAME.verdict`.

## Not covered here (yet)

- The trust caveat stands: this pipeline is the *release* binary, whose own
  chain is bootstrapped from a prebuilt (the release's README tells how).