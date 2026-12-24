#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
PAYLOAD="${ROOT}/payload/GStreamer.framework.tar.xz"
HASH_FILE="${PAYLOAD}.sha256"
TMP="$(/usr/bin/mktemp -d -t hsr-media-static.XXXXXX)"
trap '/bin/rm -rf -- "${TMP}"' EXIT
export HSR_MEDIA_USER_HOME="${TMP}"

for script in \
  "${ROOT}/一键安装补丁.command" \
  "${ROOT}/一键恢复.command" \
  "${ROOT}/scripts/hsr-media-patch" \
  "${ROOT}/scripts/"*.sh; do
  echo "zsh -n ${script:t}"
  zsh -n "${script}"
done

PYTHONPYCACHEPREFIX="${TMP}/pycache" python3 -m py_compile "${ROOT}/scripts/patch-rank.py"

[[ -f "${ROOT}/LICENSE" ]]
[[ -f "${ROOT}/THIRD_PARTY_NOTICES.md" ]]
[[ -f "${ROOT}/SOURCE_OFFER.md" ]]
[[ -s "${ROOT}/licenses/LGPL-2.1.txt" ]]
[[ -s "${ROOT}/licenses/GPL-2.0.txt" ]]

xcrun clang -arch x86_64 -std=c11 -Wall -Wextra -Werror \
  -c "${ROOT}/tools/dlopen-probe.c" -o "${TMP}/dlopen-probe.o"
xcrun clang -arch x86_64 -std=c11 -Wall -Wextra -Werror \
  -c "${ROOT}/tools/gst-probe.c" -o "${TMP}/gst-probe.o"

if [[ -f "${PAYLOAD}" && -f "${HASH_FILE}" ]]; then
  EXPECTED="$(tr -d '[:space:]' < "${HASH_FILE}")"
  ACTUAL="$(shasum -a 256 "${PAYLOAD}" | awk '{print $1}')"
  [[ "${EXPECTED}" == "${ACTUAL}" ]]
  echo "Payload SHA-256: ${ACTUAL}"
else
  echo "Generated payload is absent; source checkout checks will continue."
fi

generated_tools=0
for tool in "${ROOT}/tools/dlopen-probe" "${ROOT}/tools/gst-probe"; do
  if [[ -e "${tool}" ]]; then
    [[ -x "${tool}" ]]
    [[ "$(lipo -archs "${tool}")" == *x86_64* ]]
    codesign --verify --strict "${tool}"
    generated_tools=1
  fi
done
if (( generated_tools == 0 )); then
  echo "Generated probe tools are absent; source compilation checks passed."
fi

# Exercise the installer's version gate without writing to any installed app.
(
  source "${ROOT}/scripts/hsr-media-patch" detect
  assert_known_or_experimental stable 26.3.0.39832 0 0
  for version in 27.0.0.41073 27.0.0.41303 27.0.0.41428 27.0.0.41531; do
    assert_known_or_experimental preview "${version}" 0 0
  done
  if (assert_known_or_experimental preview 27.0.0.41532 0 1) 2>/dev/null; then
    print -u2 "Unexpected Preview build accepted without --experimental"
    exit 1
  fi
)

echo "Static tests passed."

