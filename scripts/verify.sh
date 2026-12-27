#!/usr/bin/env bash
# Inluce v0.1.0 anti-regression verification.
# Usage: scripts/verify.sh [path/to/inluce]   (default: ./inluce, built if missing)
set -u
cd "$(dirname "$0")/.." || exit 2

LUCE="${LUCE:-/tmp/luce_v020_clean/bin/luce}"
BIN="${1:-./inluce}"
MODEL="models/SmolLM2-135M-Instruct-Q8_0.gguf"
fails=0

pass() { echo "PASS  $*"; }
fail() { echo "FAIL  $*"; fails=$((fails + 1)); }

if [ ! -x "$BIN" ]; then
  "$LUCE" build inluce.main --release --opt 3 -o "$BIN" >/dev/null 2>&1 || { fail "build $BIN"; exit 1; }
fi

# 1. Help exits 0
for a in --help -h help; do
  "$BIN" "$a" >/dev/null 2>&1
  rc=$?
  if [ "$rc" -eq 0 ]; then pass "inluce $a exits 0"; else fail "inluce $a exits $rc"; fi
done
"$BIN" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 0 ]; then pass "inluce (no args) exits 0"; else fail "inluce (no args) exits $rc"; fi
"$BIN" no-such-command >/dev/null 2>&1; rc=$?
if [ "$rc" -ne 0 ]; then pass "unknown command exits non-zero ($rc)"; else fail "unknown command exits 0"; fi

# 2. Help documents LUCE_THREADS and no longer lists --threads
help_out="$("$BIN" --help 2>&1)"
if printf '%s\n' "$help_out" | grep -q "LUCE_THREADS=N"; then pass "--help documents LUCE_THREADS=N"; else fail "--help does not document LUCE_THREADS=N"; fi
if printf '%s\n' "$help_out" | grep -q -- "--threads"; then fail "--help still lists --threads"; else pass "--help does not list --threads"; fi
if grep -q "LUCE_THREADS=N" README.md; then pass "README.md documents LUCE_THREADS=N"; else fail "README.md does not document LUCE_THREADS=N"; fi

# 3. Luce audit
if "$LUCE" audit "$BIN" 2>&1 | grep -qx "Verdict: PASS"; then pass "luce audit $BIN: Verdict: PASS"; else fail "luce audit $BIN"; fi
if "$LUCE" audit --source src 2>&1 | grep -qx "Verdict: PASS"; then pass "luce audit --source src: Verdict: PASS"; else fail "luce audit --source src"; fi

# 4. Dynamic linking
dyn="$(readelf -d "$BIN")"
if printf '%s\n' "$dyn" | grep -q "TEXTREL"; then fail "DT_TEXTREL present"; else pass "no DT_TEXTREL"; fi
needed="$(printf '%s\n' "$dyn" | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p' | sort | tr '\n' ' ' | sed 's/ $//')"
if [ "$needed" = "libc.so.6 libm.so.6" ]; then pass "NEEDED: $needed"; else fail "NEEDED: $needed (expected libc.so.6 libm.so.6)"; fi

# 5. No network symbols
net="$(nm -D --undefined-only "$BIN" 2>/dev/null | awk '{print $NF}' | sed 's/@.*//' | grep -E '^(socket|socketpair|connect|bind|listen|accept|accept4|send|sendto|sendmsg|recv|recvfrom|recvmsg|getaddrinfo|gethostbyname|setsockopt|getsockopt|shutdown)$' || true)"
if [ -z "$net" ]; then pass "zero network symbols"; else fail "network symbols: $(echo $net)"; fi

# 6. No legacy-name traces, no em dashes, no emojis in sources and docs
legacy="$(grep -rIl -i "b""lood" src README.md install.sh package.luce LICENSE scripts 2>/dev/null || true)"
if [ -z "$legacy" ]; then pass "zero legacy-name traces in src/, README.md, install.sh, package.luce, LICENSE, scripts"; else fail "legacy-name traces in: $legacy"; fi
if strings "$BIN" | grep -qi "b""lood"; then fail "legacy-name trace in binary"; else pass "zero legacy-name traces in binary"; fi
dash="$(grep -rIl $'\xe2\x80\x94' src README.md install.sh 2>/dev/null || true)"
if [ -z "$dash" ]; then pass "zero em dashes in src/, README.md, install.sh"; else fail "em dash in: $dash"; fi
if grep -q -- "--strict-zero-llvm" README.md; then fail "README.md mentions --strict-zero-llvm"; else pass "README.md has no --strict-zero-llvm"; fi

# 7. Dead code removed
if grep -n "kind: BackendKind\|BackendKind" src/backend.luce >/dev/null; then fail "BackendKind still in src/backend.luce"; else pass "unused BackendKind removed"; fi
if grep -n "fn_" src/gpu_cuda.luce src/gpu_vulkan.luce >/dev/null; then fail "unused GPU function pointers still present"; else pass "unused GPU probe function pointers removed"; fi

# 8. GPU device messages are clear
for d in cuda vulkan; do
  msg="$("$BIN" info "$MODEL" --device "$d" 2>&1 || true)"
  if [ ! -f "$MODEL" ]; then msg="$("$BIN" run missing.gguf --device "$d" 2>&1 || true)"; fi
  if printf '%s\n' "$msg" | grep -q "GPU inference is not implemented in Inluce v0.1.0" && ! printf '%s\n' "$msg" | grep -qi "unavailable"; then
    pass "--device $d: $msg"
  else
    fail "--device $d message: $msg"
  fi
done

# 9. Real inference and --cache-dir bit-identical output
if [ -f "$MODEL" ]; then
  tmp="$(mktemp -d)"
  "$BIN" run "$MODEL" --chat --prompt "What is a compiler?" --max-tokens 30 >"$tmp/nocache.txt" 2>"$tmp/nocache.err"; rc1=$?
  "$BIN" run "$MODEL" --chat --prompt "What is a compiler?" --max-tokens 30 --cache-dir "$tmp/cache" >"$tmp/miss.txt" 2>/dev/null; rc2=$?
  "$BIN" run "$MODEL" --chat --prompt "What is a compiler?" --max-tokens 30 --cache-dir "$tmp/cache" >"$tmp/hit.txt" 2>/dev/null; rc3=$?
  text_of() { sed '/^--- Inluce Stats ---$/,$d' "$1"; }
  if [ "$rc1" -eq 0 ] && [ "$rc2" -eq 0 ] && [ "$rc3" -eq 0 ] && [ -n "$(text_of "$tmp/nocache.txt" | tr -d '[:space:]')" ]; then
    pass "inference runs (exit 0, non-empty output)"
  else
    fail "inference failed (exit $rc1/$rc2/$rc3)"
  fi
  if grep -q "cache: MISS" "$tmp/miss.txt"; then pass "first --cache-dir run: cache MISS (saved)"; else fail "first --cache-dir run did not report MISS"; fi
  if grep -q "cache: HIT" "$tmp/hit.txt"; then pass "second --cache-dir run: cache HIT (disk)"; else fail "second --cache-dir run did not report HIT"; fi
  if cmp -s <(text_of "$tmp/nocache.txt") <(text_of "$tmp/miss.txt") && cmp -s <(text_of "$tmp/nocache.txt") <(text_of "$tmp/hit.txt"); then
    pass "--cache-dir output bit-identical to run without cache: $(text_of "$tmp/hit.txt" | head -1)"
  else
    fail "--cache-dir output differs from run without cache"
  fi
  rm -rf "$tmp"
else
  echo "SKIP  inference check: $MODEL not present"
fi

echo
if [ "$fails" -eq 0 ]; then echo "VERIFY: PASS"; exit 0; fi
echo "VERIFY: FAIL ($fails)"
exit 1
