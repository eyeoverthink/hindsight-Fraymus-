# shellcheck shell=bash
# Source from Fraymus scripts: load docker/docker-compose/ollama/.env if present.
# Does not override variables already exported in the environment.
#
# Usage (near the top of a script, after SCRIPT_DIR is set):
#   # shellcheck source=fraymus-env.sh
#   source "${SCRIPT_DIR}/lib/fraymus-env.sh"

_fraymus_env_file="${SCRIPT_DIR}/.env"
if [[ -f "${_fraymus_env_file}" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "${_fraymus_env_file}"
  set +a
fi
unset _fraymus_env_file
