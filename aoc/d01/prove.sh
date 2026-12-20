#!/usr/bin/env bash
# prove.sh — drives the *proved* pipeline for rattle/aoc/d01 with the prebuilt release binary.
#
# This replicates what the project's Bazel rules do (rattle/bazel/{proofs,rules,logic,limits}.bzl),
# step by step, so we can prove our little crate without Bazel or a from-source bootstrap:
#
#   1. RattleCallTable  — regenerated from the x86 model (bootstrap/steps.sh write_call_table)
#   2. logic.hashes     — one "NAME sha256 path..." line per logic library, bases first
#                          (bazel/hash_library.sh, the 42 libraries of //bazel:linux_logic)
#   3. rattle logic     — checks the 42 antt libraries into a cache folder
#   4. rattle interface / codegen-interface  — per std crate, bottom-up
#   5. rattle contracts — per std crate, bottom-up (specs/ checked; writes NAME.contracts{,.below,.records,.layouts})
#   6. rattle contracts — our app crate (specs/Lib.antt checked against the contracts of the 7)
#   7. rattle theorem   — our app crate (proofs/Lib.antt; --trial lists the open goals)
#
# Run inside the Rosetta container, mounting whatever holds the checkout
# (`README.md` has the two layouts); drop-in, from the checkout's root:
#   docker run --rm --platform linux/amd64 \
#     -v "$PWD:/repo" \
#     debian:stable-slim bash /repo/aoc/d01/prove.sh [stage]
# `RATTLE`, `WORK` and `X86_MODEL` override the binary, the cache folder and the
# model; by default the first `rattle` binary of a sibling `.prebuilt-*/` wins, or
# the one that a from-source bootstrap left at `rattle/build/rattle`.
#
# Stages: logic | interfaces | std-contracts | app | trial | theorem | std-theorems | verdict | all
#         (default: all)
set -euo pipefail
export LC_ALL=C
export GLIBC_TUNABLES='glibc.malloc.top_pad=67108864:glibc.malloc.hugetlb=1:glibc.malloc.tcache_count=1000'

here=$(cd "$(dirname "$0")" && pwd)
app=$here

# The rattle/ checkout this proves against: this crate dropped into one
# (`.../rattle/aoc/d01`), a checkout beside this folder (`.../rattle`), or
# $RATTLE_SRC. `README.md` describes both layouts.
src=""
for candidate in ${RATTLE_SRC:-} "$here/../.." "$here/../../../rattle"; do
  [ -n "$candidate" ] && [ -f "$candidate/bazel/hash_library.sh" ] && src=$(cd "$candidate" && pwd) && break
done
[ -n "$src" ] || {
  echo "prove.sh: no rattle checkout (drop this aoc/ into one, leave one beside this folder as rattle/, or set RATTLE_SRC)" >&2
  exit 2
}

work=${WORK:-$src/../.proofs-work}
rattle=${RATTLE:-}
if [ -z "$rattle" ]; then
  for candidate in "$src"/build/rattle "$src"/../.prebuilt-*/rattle "$here"/../.prebuilt-*/rattle; do
    [ -x "$candidate" ] && rattle=$candidate && break
  done
fi
[ -z "$rattle" ] && rattle=$(command -v rattle 2>/dev/null || true)
[ -n "$rattle" ] && [ -x "$rattle" ] || {
  echo "prove.sh: no compiler found (set RATTLE, or leave one at rattle/build/rattle or .prebuilt-*/rattle)" >&2
  exit 2
}
mkdir -p "$work"
cd "$src"
export X86_MODEL="${X86_MODEL:-$src/../x86-model}"

stage=${1:-all}
say() { printf '\n=== %s (%s) ===\n' "$*" "$(date +%H:%M:%S)" >&2; }

# The 42 libraries of //bazel:linux_logic, in order: compiler_logic (16), stated_logic (21),
# logic (4), then RattleLinuxHost. Folders are relative to rattle/; each has its sources in src/.
libraries() { cat <<'END'
std antt/lib
native antt/lib/native
collections antt/port/collections
seplogic antt/port/seplogic
RattleIntegers logic/semantics/integers
RattleTrees logic/semantics/trees
RattleIeee logic/semantics/ieee
RattleLanguage logic/semantics/language
RattleTypeCheck logic/guarantees/typecheck
RattleMemory logic/semantics/memory
RattleDenotation logic/semantics/denotation
RattleMachine logic/semantics/machine
RattleGuarantees logic/guarantees
RattleLinuxInputs logic/linux/inputs
RattleAssembly logic/assembly
RattleRoutines logic/routines
RattleCallTable build/call-table
RattleLinux logic/linux/calls
RattleAssertions logic/assertions
RattleTriples logic/triples
RattleOwnership logic/ownership
RattleSpecs logic/specs
RattleLinuxSignatures logic/linux/signatures
RattleDescriptions logic/descriptions
RattleGenerated logic/generated
RattleSep logic/sep
RattleTypes logic/types
RattleContracts logic/contracts
RattleStatements logic/statements
RattleCoroutines logic/coroutines
RattleTyping logic/typing
RattleFutures logic/futures
RattleGlue logic/glue
reals antt/lib/reals
RattleFloats logic/floats
RattleForeign logic/foreign
RattleSwapping logic/swapping
text antt/lib/native-text
RattleChecker logic/checker
RattleLinuxDescriptors logic/linux/descriptors
RattleReordering logic/reordering
RattleLinuxHost logic/linux/host
END
}

logic_cache() {
  say "1-2. RattleCallTable + logic.hashes"
  # The call table is generated from the model of x86 (write_call_table from bootstrap/steps.sh).
  if [ ! -f build/call-table/src/Lib.antt ]; then
    source bootstrap/steps.sh
    write_call_table build/call-table/src
  fi
  local name folder files
  : > "$work/logic.hashes"
  while read -r name folder; do
    [ "$name" ] || continue
    files=$(find -L "$folder/src" -name '*.antt' -printf '%P\n' | sort)
    bash bazel/hash_library.sh "$name" "$folder/src" $files >> "$work/logic.hashes"
    logic_args+=(--logic "$name=$folder/src")
  done < <(libraries)
  echo "logic.hashes: $(wc -l < "$work/logic.hashes") libraries" >&2

  say "3. rattle logic — check the 42 libraries into $work/logic-cache"
  if [ -d "$work/logic-cache" ] && [ -f "$work/.logic-cache.stamp" ] &&
     cmp -s "$work/logic.hashes" "$work/.logic-cache.stamp"; then
    echo "logic cache is current — skipping" >&2
  else
    rm -rf "$work/logic-cache"
    "$rattle" logic --crate-name checked_linux_logic --output "$work/logic-cache" \
      --threads 6 --logic-hashes "$work/logic.hashes" "${logic_args[@]}"
    cp "$work/logic.hashes" "$work/.logic-cache.stamp"
  fi
}

# The standard library's crates, in dependency (bottom-up) order, with their build facts.
# name | --library-crates below | needs_type_depth | unproved modules...
std_facts() { cat <<'END'
core | core | 2 | any-outline-unproved mem-unproved object-unproved slice-disjoint-unproved
os | core,os | 1 |
access | core,os,access | 0 |
heap | core,os,access,heap | 4 |
global | core,global | |
alloc | core,global,alloc | 6 | alloc-unproved object-unproved vec-unproved
std | core,os,access,global,alloc,heap,std | 9 | error-unproved object-unproved rc-object-counts-unproved string-unproved sync-arc-object-counts-unproved
END
}
# A crate's dependencies, core first (steps.sh dependencies(): every crate but core uses core).
dep_of() { case $1 in
  core) ;;
  os) echo core ;;
  access) echo "core os" ;;
  heap) echo "core access os" ;;
  global) echo core ;;
  alloc) echo "core global" ;;
  std) echo "core access alloc global heap os" ;;
  app) echo "core std" ;;
esac; }

interfaces() {
  say "4. rattle interface + codegen-interface, per std crate"
  local crate below depth unproved dep ifaces=()
  while IFS='|' read -r crate below depth unproved; do
    crate=$(echo "$crate" | xargs)
    ifaces=()
    for dep in $(dep_of "$crate"); do
      ifaces+=(--interface "$work/$dep.rti" --codegen-interface "$work/$dep.rtc")
    done
    echo "--- $crate" >&2
    "$rattle" interface --library-crates core,os,access,heap,global,alloc,std \
      --crate-name "$crate" --output "$work/$crate.rti" "${ifaces[@]}" "library/$crate/src/lib.rt"
    "$rattle" codegen-interface --library-crates core,os,access,heap,global,alloc,std \
      --crate-name "$crate" --output "$work/$crate.rtc" "${ifaces[@]}" "library/$crate/src/lib.rt"
  done < <(std_facts)
}

# --antt/--spec words for a crate package: its specs/** and lemmas/** (read by contracts and --spec),
# plus proofs/Impls.antt and proofs/Impls/*.antt (read by contracts as ../proofs/...).
spec_words() { # OPTION ROOTDIR
  local option=$1 pkg=$2 f name
  while IFS= read -r f; do
    name=${f#specs/}; name=${name/#lemmas\//Lemmas/}
    printf '%s\t%s=%s\n' "$option" "$name" "$pkg/$f"
  done < <(cd "$pkg" && find specs lemmas -name '*.antt' 2>/dev/null | sort)
  while IFS= read -r f; do
    printf '%s\t../%s=%s\n' "$option" "$f" "$pkg/$f"
  done < <(cd "$pkg" && find proofs -name '*.antt' 2>/dev/null | grep -E '^proofs/Impls(/|\.antt$)' | sort)
}
proof_words() { # OPTION ROOTDIR — proofs/** for theorem
  local option=$1 pkg=$2 f
  while IFS= read -r f; do
    printf '%s\t%s=%s\n' "$option" "${f#proofs/}" "$pkg/$f"
  done < <(cd "$pkg" && find proofs -name '*.antt' 2>/dev/null | sort)
}
run_words() { # consume TAB-separated OPTION\tNAME=FILE lines into the array named by $1
  local -n out=$1
  local option rest line
  while IFS= read -r line; do
    IFS=$'\t' read -r option rest <<< "$line"
    [ "$option" ] || continue
    out+=("$option" "$rest")
  done
}

std_contracts() {
  say "5. rattle contracts, per std crate (bottom-up)"
  local crate below depth unproved dep ifaces=() contracts=() antt=() depth_args=()
  while IFS='|' read -r crate below depth unproved; do
    crate=$(echo "$crate" | xargs); below=$(echo "$below" | xargs); depth=$(echo "$depth" | xargs)
    ifaces=(); contracts=()
    for dep in $(dep_of "$crate"); do
      ifaces+=(--interface "$work/$dep.rti" --codegen-interface "$work/$dep.rtc")
      contracts+=(--contracts "$work/$dep.contracts")
    done
    antt=(); run_words antt < <(spec_words --antt "library/$crate")
    depth_args=(); [ "$depth" ] && depth_args=(--max-type-depth "$depth")
    echo "--- $crate" >&2
    "$rattle" contracts --checked-logic "$work/logic-cache" \
      --crate-name "$crate" --library-crates "$below" \
      --output "$work/$crate.contracts" --threads 6 \
      --logic-hashes "$work/logic.hashes" "${logic_args[@]}" \
      "${depth_args[@]}" "${ifaces[@]}" "${contracts[@]}" "${antt[@]}" \
      --untracked "library/$crate/src/lib.rt"
  done < <(std_facts)
}

app_contracts() {
  say "6. rattle contracts — our crate (specs/Lib.antt)"
  local dep contracts=() antt=()
  for dep in core os access heap global alloc std; do
    contracts+=(--contracts "$work/$dep.contracts")
  done
  antt=(); run_words antt < <(spec_words --antt "$app")
  "$rattle" contracts --checked-logic "$work/logic-cache" \
    --crate-name app --library-crates core,os,access,global,alloc,heap,std \
    --output "$work/app.contracts" --threads 6 \
    --logic-hashes "$work/logic.hashes" "${logic_args[@]}" \
    --interface "$work/core.rti" --codegen-interface "$work/core.rtc" \
    --interface "$work/std.rti" --codegen-interface "$work/std.rtc" \
    "${contracts[@]}" "${antt[@]}" \
    --untracked "$app/src/main.rt"
}

app_theorem() {
  say "7. rattle theorem — our crate (proofs/Lib.antt)"
  local dep contracts=() antt=() specs=()
  for dep in core os access heap global alloc std; do
    contracts+=(--contracts "$work/$dep.contracts")
  done
  antt=(); run_words antt < <(proof_words --antt "$app")
  specs=(); run_words specs < <(spec_words --spec "$app")
  "$rattle" theorem --checked-logic "$work/logic-cache" \
    --crate-name app --output "$work/app.theorem" --threads 6 \
    --logic-hashes "$work/logic.hashes" "${logic_args[@]}" \
    --interface "$work/core.rti" --codegen-interface "$work/core.rtc" \
    --interface "$work/std.rti" --codegen-interface "$work/std.rtc" \
    "${contracts[@]}" "${antt[@]}" "${specs[@]}" \
    --untracked "$app/src/main.rt"
}

app_trial() {
  say "7t. rattle theorem --trial — list the open proof goals"
  local dep contracts=() antt=() specs=()
  for dep in core os access heap global alloc std; do
    contracts+=(--contracts "$work/$dep.contracts")
  done
  antt=(); run_words antt < <(proof_words --antt "$app")
  specs=(); run_words specs < <(spec_words --spec "$app")
  "$rattle" theorem --trial --checked-logic "$work/logic-cache" \
    --crate-name app --output "$work/app.trial" --threads 6 \
    --logic-hashes "$work/logic.hashes" "${logic_args[@]}" \
    --interface "$work/core.rti" --codegen-interface "$work/core.rtc" \
    --interface "$work/std.rti" --codegen-interface "$work/std.rtc" \
    "${contracts[@]}" "${antt[@]}" "${specs[@]}" \
    --untracked "$app/src/main.rt"
}

# One std crate's theorem, as the sliced branch of bazel/proofs.bzl's prove_crate
# runs it: its direct dependencies' interfaces and contracts beside its own
# contracts, its --unproved-module list, its proofs/ as --antt, --sliced, and
# --max-type-depth from the crate's needs_type_depth. No typing step: a verdict
# type checks its own slice of a sliced crate (rattle --help, `typing`).
std_theorems() {
  say "7s. rattle theorem — per std crate, bottom-up (writes NAME.theorem)"
  local crate below depth unproved dep m ifaces=() contracts=() antt=() depth_args=() unproved_args=()
  while IFS='|' read -r crate below depth unproved; do
    crate=$(echo "$crate" | xargs); below=$(echo "$below" | xargs)
    depth=$(echo "$depth" | xargs); unproved=$(echo "$unproved" | xargs)
    ifaces=(); contracts=()
    for dep in $(dep_of "$crate"); do
      ifaces+=(--interface "$work/$dep.rti" --codegen-interface "$work/$dep.rtc")
      contracts+=(--contracts "$work/$dep.contracts")
    done
    contracts+=(--contracts "$work/$crate.contracts")
    antt=(); run_words antt < <(proof_words --antt "library/$crate")
    depth_args=(); [ "$depth" ] && depth_args=(--max-type-depth "$depth")
    unproved_args=(); for m in $unproved; do unproved_args+=(--unproved-module "$m"); done
    echo "--- $crate ($(date +%H:%M:%S))" >&2
    if [ -f "$work/$crate.theorem" ]; then
      echo "    $crate.theorem exists — skipping (delete it to redo)" >&2
      continue
    fi
    "$rattle" theorem --checked-logic "$work/logic-cache" \
      --crate-name "$crate" --library-crates "$below" --threads 5 \
      --logic-hashes "$work/logic.hashes" "${logic_args[@]}" \
      "${depth_args[@]}" "${unproved_args[@]}" "${ifaces[@]}" "${contracts[@]}" "${antt[@]}" \
      --sliced --untracked "library/$crate/src/lib.rt" \
      --output "$work/$crate.theorem"
  done < <(std_facts)
}

# The verdict: prove_and_compile (rules.bzl _binary_impl) with no level options —
# the theorems of every crate below, dependencies first, then ours.
app_verdict() {
  say "8. rattle verdict — link the theorems, compile the verified executable"
  "$rattle" verdict --checked-logic "$work/logic-cache" \
    --crate-name app --library-crates core,os,access,global,alloc,heap,std --threads 5 \
    --logic-hashes "$work/logic.hashes" "${logic_args[@]}" \
    --output "$work/app.verdict" \
    "$work"/core.theorem "$work"/os.theorem "$work"/access.theorem \
    "$work"/heap.theorem "$work"/global.theorem "$work"/alloc.theorem \
    "$work"/std.theorem "$work/app.theorem"
}

declare -a logic_args=()
logic_cache   # every stage needs the --logic list; it is cached when unchanged

case "$stage" in
  interfaces)     interfaces ;;
  std-contracts)  std_contracts ;;
  app)            app_contracts ;;
  trial)          app_trial ;;
  theorem)        app_theorem ;;
  std-theorems)   std_theorems ;;
  verdict)        app_verdict ;;
  all)
    interfaces
    std_contracts
    app_contracts
    app_trial
    app_theorem
    std_theorems
    app_verdict
    ;;
  *) echo "usage: prove.sh [logic|interfaces|std-contracts|app|trial|theorem|std-theorems|verdict|all]" >&2; exit 2 ;;
esac
say "done"