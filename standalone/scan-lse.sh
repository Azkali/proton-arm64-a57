#!/bin/bash
# scan-lse.sh <dir> — scan every native-arm64 binary (ELF aarch64 + PE arm64)
# under <dir> for ARMv8.1+ LSE / RCpc instructions that would SIGILL on an
# ARMv8.0-A CPU (Cortex-A57 / Tegra X1).
#
# Hits inside GCC/LLVM outline-atomics helpers (__aarch64_{cas,swp,ldadd,ldclr,
# ldeor,ldset}N_MODEL) are counted separately: those are runtime-dispatched on
# hwcap and are safe on ARMv8.0.
#
# Needs llvm-objdump (PE arm64 support); run inside the proton SDK container if
# the host lacks it. Exit 0 = clean, 1 = ARMv8.1+ code outside outline helpers.
set -u
DIR="${1:?usage: scan-lse.sh <dir>}"
OBJDUMP="${OBJDUMP:-llvm-objdump}"

total_bad=0 total_outline=0 nfiles=0

while IFS= read -r -d '' f; do
    t="$(file -b "$f")"
    case "$t" in
        *"ELF 64-bit"*aarch64*) ;;
        *PE32+*[Aa]arch64*|*PE32+*"ARM64"*) ;;
        *) continue ;;
    esac
    nfiles=$((nfiles+1))
    out="$("$OBJDUMP" -d --no-show-raw-insn "$f" 2>/dev/null | awk '
        /^[0-9a-f]+ <.*>:$/ { sym=$2; gsub(/[<>:]/,"",sym); next }
        {
            m=""
            for (i=1; i<=NF; i++) if ($i ~ /^[0-9a-f]+:$/) { m=$(i+1); break }
            if (m == "") next
            if (m ~ /^(swp|ldadd|ldclr|ldeor|ldset|ldsmax|ldsmin|ldumax|ldumin|stadd|stclr|steor|stset|stsmax|stsmin|stumax|stumin|cas|casp)(a|al|l)?(b|h)?$/ ||
                m ~ /^(ldapr|ldaprb|ldaprh|ldapur|ldapurb|ldapurh|ldapursb|ldapursh|ldapursw|stlur|stlurb|stlurh)$/) {
                if (sym ~ /^__aarch64_(cas|swp|ldadd|ldclr|ldeor|ldset)[0-9]+_(relax|acq|rel|acq_rel|sync)$/) outline++
                else { bad++; if (shown < 5) { print "HIT " sym ": " $0; shown++ } }
            }
        }
        END { printf "COUNTS %d %d\n", bad+0, outline+0 }
    ')"
    bad="$(awk '/^COUNTS/{print $2}' <<<"$out")"
    outline="$(awk '/^COUNTS/{print $3}' <<<"$out")"
    if [ "${bad:-0}" -gt 0 ] || [ "${outline:-0}" -gt 0 ]; then
        echo "  $f: bad=${bad:-0} outline=${outline:-0}"
        grep '^HIT' <<<"$out" | sed 's/^HIT/   /'
    fi
    total_bad=$((total_bad + ${bad:-0}))
    total_outline=$((total_outline + ${outline:-0}))
done < <(find "$DIR" -type f \( -name '*.so*' -o -name '*.dll' -o -name '*.exe' -o -perm -111 \) -print0)

echo "scanned $nfiles arm64 binaries: $total_bad LSE/RCpc outside outline helpers, $total_outline inside outline helpers"
[ "$total_bad" -eq 0 ]
