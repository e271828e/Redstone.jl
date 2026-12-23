# The measurements' environment: precompile caches go to the harness's own depot.
BENCH="${BENCH:-$(cd "$(dirname "$0")" && pwd)}"
export JULIA_DEPOT_PATH="$BENCH/depot:$HOME/.julia:" JULIA_LOAD_PATH="@:@stdlib" JULIA_MAX_NUM_PRECOMPILE_FILES=200
export JULIA_NUM_THREADS=1 JULIA_PKG_OFFLINE=true
